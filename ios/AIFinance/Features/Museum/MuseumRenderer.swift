import FinanceCore
import Foundation
import Metal
import QuartzCore
import simd

/// 畫水族館的館。著色器在 MuseumShaders.metal，模型是 Museum3D.bin。
/// 一格三步：從太陽拍影子 → 不透明的 → 透明的照先後、從遠到近。

// MARK: - 跟著色器共用的排列（MuseumShaders.metal 有同一份，要一起改）

private struct MuseumFrame {
    var view: simd_float4x4
    var sunView: simd_float4x4
    /// xyz 朝鏡頭的方向，w 時間。
    var eye: SIMD4<Float>
    var sun: SIMD4<Float>
    var sunColor: SIMD4<Float>
    var fill: SIMD4<Float>
    var fillColor: SIMD4<Float>
    var sky: SIMD4<Float>
    var ground: SIMD4<Float>
    var sea: SIMD4<Float>
    var foam: SIMD4<Float>
}

private struct MuseumItem {
    var model: simd_float4x4
    var color: SIMD4<Float>
    var a: SIMD4<Float>
    var b: SIMD4<Float>
    var extra: SIMD4<Float>
    var wave: SIMD4<Float>
}

private enum Slot {
    static let vertices = 0
    static let frame = 1
    static let item = 2
    static let waves = 3
}

enum MuseumPixels {
    /// 不用 sRGB 那種，透明的才會跟草稿一樣在 sRGB 上混。
    static let color: MTLPixelFormat = .bgra8Unorm
    static let depth: MTLPixelFormat = .depth32Float
    static let samples = 4
    static let shadow = 2048
}

// MARK: - 畫

final class MuseumRenderer {
    /// 草稿 world.js 的 sky 燈。
    private static let fill = simd_normalize(SIMD3<Float>(-6, 8, 9))

    /// 要畫的一樣東西，載入時就算好。
    private struct Thing {
        let draw: Museum3DPack.Draw
        let mesh: Museum3DPack.Mesh
        let model: simd_float4x4
        /// 包住它的球，看不到的就不畫。
        let middle: SIMD3<Float>
        let radius: Float
        let phase: Float
    }

    let device: MTLDevice
    let pack: Museum3DPack
    private let queue: MTLCommandQueue
    private let blob: MTLBuffer
    private let shadowMap: MTLTexture
    private let pipelines: [String: MTLRenderPipelineState]
    private let solidDepth: MTLDepthStencilState
    private let clearDepth: MTLDepthStencilState
    private let solids: [Thing]
    private let clears: [Thing]

    init?() {
        guard let device = MTLCreateSystemDefaultDevice(),
              device.supportsTextureSampleCount(MuseumPixels.samples),
              let queue = device.makeCommandQueue(),
              let library = device.makeDefaultLibrary(),
              let url = Bundle.main.url(forResource: "Museum3D", withExtension: "bin"),
              let data = try? Data(contentsOf: url),
              let pack = Museum3DPack(data: data),
              let blob = pack.blob.withUnsafeBytes({ raw in
                  raw.baseAddress.flatMap {
                      device.makeBuffer(bytes: $0, length: raw.count, options: .storageModeShared)
                  }
              }),
              let shadowMap = Self.shadowMap(device),
              let pipelines = Self.pipelines(device, library),
              let solidDepth = Self.depth(device, writes: true),
              let clearDepth = Self.depth(device, writes: false)
        else { return nil }
        self.device = device
        self.queue = queue
        self.pack = pack
        self.blob = blob
        self.shadowMap = shadowMap
        self.pipelines = pipelines
        self.solidDepth = solidDepth
        self.clearDepth = clearDepth
        let things = Self.things(pack)
        solids = things.filter { $0.draw.clear != true }
        clears = things.filter { $0.draw.clear == true }
    }

    // MARK: 準備

    private static func things(_ pack: Museum3DPack) -> [Thing] {
        let balls: [(SIMD3<Float>, Float)] = pack.meshes.map { ball(of: $0, in: pack.blob) }
        return pack.draws.enumerated().map { index, draw in
            let m = draw.m
            let model = simd_float4x4(columns: (
                SIMD4<Float>(m[0], m[1], m[2], m[3]), SIMD4<Float>(m[4], m[5], m[6], m[7]),
                SIMD4<Float>(m[8], m[9], m[10], m[11]), SIMD4<Float>(m[12], m[13], m[14], m[15])
            ))
            let (middle, radius) = balls[draw.mesh]
            let place = model * SIMD4<Float>(middle, 1)
            let size = max(simd_length(model.columns.0), simd_length(model.columns.1), simd_length(model.columns.2))
            return Thing(
                draw: draw, mesh: pack.meshes[draw.mesh], model: model,
                middle: SIMD3(place.x, place.y, place.z), radius: radius * size, phase: Float(index) * 1.7
            )
        }
    }

    private static func ball(of mesh: Museum3DPack.Mesh, in blob: Data) -> (SIMD3<Float>, Float) {
        blob.withUnsafeBytes { raw in
            func point(_ index: Int) -> SIMD3<Float> {
                let at = mesh.v + index * Museum3DPack.vertexStride
                return SIMD3(
                    raw.loadUnaligned(fromByteOffset: at, as: Float.self),
                    raw.loadUnaligned(fromByteOffset: at + 4, as: Float.self),
                    raw.loadUnaligned(fromByteOffset: at + 8, as: Float.self)
                )
            }
            var low = point(0)
            var high = low
            for index in 1..<max(2, mesh.vn) where index < mesh.vn {
                let p = point(index)
                low = simd_min(low, p)
                high = simd_max(high, p)
            }
            return ((low + high) / 2, simd_distance(low, high) / 2)
        }
    }

    private static func shadowMap(_ device: MTLDevice) -> MTLTexture? {
        let plan = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: MuseumPixels.depth, width: MuseumPixels.shadow, height: MuseumPixels.shadow, mipmapped: false
        )
        plan.usage = [.renderTarget, .shaderRead]
        plan.storageMode = .private
        return device.makeTexture(descriptor: plan)
    }

    private static func pipelines(_ device: MTLDevice, _ library: MTLLibrary) -> [String: MTLRenderPipelineState]? {
        let fragments: [Museum3DPack.Kind: String] = [
            .lit: "museumLit", .tile: "museumTile", .bed: "museumBed", .flat: "museumFlat",
            .glare: "museumGlare", .water: "museumWater", .pool: "museumPool", .sea: "museumSea",
        ]
        var made: [String: MTLRenderPipelineState] = [:]
        func make(_ name: String, _ vertex: String, _ fragment: String?, clear: Bool) -> Bool {
            let plan = MTLRenderPipelineDescriptor()
            guard let start = library.makeFunction(name: vertex) else { return false }
            plan.vertexFunction = start
            plan.depthAttachmentPixelFormat = MuseumPixels.depth
            if let fragment {
                guard let finish = library.makeFunction(name: fragment),
                      let target = plan.colorAttachments[0] else { return false }
                plan.fragmentFunction = finish
                plan.rasterSampleCount = MuseumPixels.samples
                target.pixelFormat = MuseumPixels.color
                target.isBlendingEnabled = clear
                target.sourceRGBBlendFactor = .one
                target.sourceAlphaBlendFactor = .one
                target.destinationRGBBlendFactor = clear ? .oneMinusSourceAlpha : .zero
                target.destinationAlphaBlendFactor = clear ? .oneMinusSourceAlpha : .zero
            }
            made[name] = try? device.makeRenderPipelineState(descriptor: plan)
            return made[name] != nil
        }
        for (kind, fragment) in fragments {
            guard make(kind.rawValue, "museumVertex", fragment, clear: false),
                  make(kind.rawValue + "-clear", "museumVertex", fragment, clear: true) else { return nil }
        }
        guard make("fish", "museumFishVertex", "museumLit", clear: false),
              make("shadow", "museumShadowVertex", nil, clear: false),
              make("fish-shadow", "museumFishShadowVertex", nil, clear: false) else { return nil }
        return made
    }

    private static func depth(_ device: MTLDevice, writes: Bool) -> MTLDepthStencilState? {
        let plan = MTLDepthStencilDescriptor()
        plan.depthCompareFunction = .lessEqual
        plan.isDepthWriteEnabled = writes
        return device.makeDepthStencilState(descriptor: plan)
    }

    // MARK: 畫一格

    /// time 是 nil 就停在匯出時的樣子。
    func draw(
        _ camera: MuseumCamera, size: CGSize, isNight: Bool, time: Float?,
        pass: MTLRenderPassDescriptor, to drawable: MTLDrawable
    ) {
        guard size.width > 0, size.height > 0, let buffer = queue.makeCommandBuffer() else { return }
        let look = isNight ? pack.look.night : pack.look.day
        var frame = Self.frame(camera, size: size, look: look, time: time ?? 0)

        let shade = MTLRenderPassDescriptor()
        shade.depthAttachment.texture = shadowMap
        shade.depthAttachment.loadAction = .clear
        shade.depthAttachment.storeAction = .store
        shade.depthAttachment.clearDepth = 1
        if let encoder = buffer.makeRenderCommandEncoder(descriptor: shade) {
            begin(encoder, frame: &frame)
            encoder.setCullMode(.none)
            encoder.setDepthStencilState(solidDepth)
            for thing in solids where thing.draw.cast && Self.sees(frame.sunView, thing) {
                encoder.setRenderPipelineState(pipelines[thing.mesh.morph < 0 ? "shadow" : "fish-shadow"]!)
                draw(thing, isNight: isNight, time: time, encoder: encoder, paints: false)
            }
            encoder.endEncoding()
        }

        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        if let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) {
            begin(encoder, frame: &frame)
            encoder.setFragmentTexture(shadowMap, index: 0)
            encoder.setDepthStencilState(solidDepth)
            for thing in solids where Self.sees(frame.view, thing) {
                let name = thing.mesh.morph < 0 ? thing.draw.kind.rawValue : "fish"
                encoder.setRenderPipelineState(pipelines[name]!)
                draw(thing, isNight: isNight, time: time, encoder: encoder, paints: true)
            }
            encoder.setDepthStencilState(clearDepth)
            // 地上的光只有晚上才有。
            let shown = clears.filter { ($0.draw.kind != .pool || isNight) && Self.sees(frame.view, $0) }
            let sorted = shown.sorted { one, two in
                if one.draw.order != two.draw.order { return one.draw.order < two.draw.order }
                return simd_dot(one.middle, MuseumCamera.toward) < simd_dot(two.middle, MuseumCamera.toward)
            }
            for thing in sorted {
                encoder.setRenderPipelineState(pipelines[thing.draw.kind.rawValue + "-clear"]!)
                draw(thing, isNight: isNight, time: time, encoder: encoder, paints: true)
            }
            encoder.endEncoding()
        }
        buffer.present(drawable)
        buffer.commit()
    }

    private static func frame(
        _ camera: MuseumCamera, size: CGSize, look: Museum3DPack.Look, time: Float
    ) -> MuseumFrame {
        func color(_ list: [Float], from start: Int = 0, times strength: Float = 1) -> SIMD4<Float> {
            SIMD4(list[start] * strength, list[start + 1] * strength, list[start + 2] * strength, 1)
        }
        return MuseumFrame(
            view: camera.matrix(size: size),
            sunView: camera.sunMatrix,
            eye: SIMD4(MuseumCamera.toward, time),
            sun: SIMD4(MuseumCamera.sun, 0),
            sunColor: color(look.sun, from: 1, times: look.sun[0]),
            fill: SIMD4(fill, 0),
            fillColor: color(look.fill, from: 1, times: look.fill[0]),
            sky: color(look.hemi, from: 1, times: look.hemi[0]),
            ground: color(look.hemi, from: 4, times: look.hemi[0]),
            sea: color(look.sea),
            foam: color(look.foam)
        )
    }

    private func begin(_ encoder: MTLRenderCommandEncoder, frame: inout MuseumFrame) {
        let size = MemoryLayout<MuseumFrame>.stride
        encoder.setVertexBytes(&frame, length: size, index: Slot.frame)
        encoder.setFragmentBytes(&frame, length: size, index: Slot.frame)
        // 從外面看逆時針是正面，跟 three.js 一樣。
        encoder.setFrontFacing(.counterClockwise)
    }

    /// 球有沒有碰到畫面。鏡頭沒有遠近，一單位在哪裡都一樣大。
    private static func sees(_ view: simd_float4x4, _ thing: Thing) -> Bool {
        let p = view * SIMD4<Float>(thing.middle, 1)
        let wide = simd_length(SIMD3(view.columns.0.x, view.columns.1.x, view.columns.2.x)) * thing.radius
        let tall = simd_length(SIMD3(view.columns.0.y, view.columns.1.y, view.columns.2.y)) * thing.radius
        return abs(p.x) <= 1 + wide && abs(p.y) <= 1 + tall
    }

    private func draw(
        _ thing: Thing, isNight: Bool, time: Float?, encoder: MTLRenderCommandEncoder, paints: Bool
    ) {
        let draw = thing.draw
        let tone = isNight ? draw.night : draw.day
        var item = MuseumItem(
            model: thing.model,
            color: SIMD4(tone[0], tone[1], tone[2], draw.alpha),
            a: SIMD4(draw.a[0], draw.a[1], draw.a[2], draw.rough),
            b: SIMD4(draw.b[0], draw.b[1], draw.b[2], draw.get ? 1 : 0),
            extra: SIMD4(draw.rep[0], draw.rep[1], draw.sway ? 1 : 0, 0),
            wave: .zero
        )
        if let still = draw.wave {
            item.wave = SIMD4(still[0], still[1], still[2], still[3])
            if let time {
                // 草稿 creatures.js 的 swim，慢慢游的速度。
                let swing = time * 6.9 + thing.phase
                item.wave = SIMD4(0.7 * cos(swing), 0.7 * sin(swing), sin(swing * 0.6), cos(swing * 0.6))
                item.model.columns.3.y += sin(time * 0.9 + thing.phase) * 0.03
            }
            encoder.setVertexBuffer(blob, offset: thing.mesh.morph, index: Slot.waves)
        }
        let size = MemoryLayout<MuseumItem>.stride
        encoder.setVertexBytes(&item, length: size, index: Slot.item)
        if paints {
            encoder.setFragmentBytes(&item, length: size, index: Slot.item)
            encoder.setCullMode(draw.two ? .none : .back)
        }
        encoder.setVertexBuffer(blob, offset: thing.mesh.v, index: Slot.vertices)
        encoder.drawIndexedPrimitives(
            type: .triangle, indexCount: thing.mesh.n, indexType: .uint32,
            indexBuffer: blob, indexBufferOffset: thing.mesh.i
        )
    }
}
