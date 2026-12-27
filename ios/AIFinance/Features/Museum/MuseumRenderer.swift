import FinanceCore
import Foundation
import Metal
import MetalKit
import simd

/// 畫水族館。著色器在 MuseumShaders.metal，模型是 Museum3D.bin，拼成什麼樣子是 FinanceCore 的 Museum3DWorld 算的。
/// 一格三步：從太陽拍影子 → 不透明的 → 透明的照先後、從遠到近。同一個零件一次畫好幾份。
/// 看魚頁多幾樣東西，在 MuseumLookRenderer.swift。全 app 只有一個，都在主執行緒用。

// MARK: - 跟著色器共用的排列（MuseumShared.h 有同一份，要一起改）

struct MuseumFrame {
    var view: simd_float4x4
    var sunView: simd_float4x4
    /// xyz 朝鏡頭的方向，w 時間。
    var eye: SIMD4<Float>
    var sun = SIMD4<Float>.zero
    var sunColor = SIMD4<Float>.zero
    var fill = SIMD4<Float>.zero
    var fillColor = SIMD4<Float>.zero
    var sky = SIMD4<Float>.zero
    var ground = SIMD4<Float>.zero
    var sea = SIMD4<Float>.zero
    var foam = SIMD4<Float>.zero
    /// 館還舊的時候壓暗：x 亮度乘多少，y 顏色剩幾成。兩個都是 1 就跟原本一樣，看魚頁一直是 1。
    var glow = SIMD4<Float>(1, 1, 0, 0)
}

struct MuseumItem {
    var model: simd_float4x4
    var color = SIMD4<Float>.one
    var a = SIMD4<Float>.zero
    var b = SIMD4<Float>.zero
    var extra = SIMD4<Float>.zero
    var wave = SIMD4<Float>.zero
    var fit = SIMD4<Float>.zero
    var fin = SIMD4<Float>.zero
    var tip = SIMD4<Float>.zero
    /// 魚缸主題才會填，看 MuseumSkin.swift。
    var glow = SIMD4<Float>.zero
    /// x 是高過哪裡就不畫（世界座標）。只有注水中的造景會填，其他的高到碰不到。
    /// y 是多破舊（0…1），壞掉的缸的玻璃照這個畫裂痕，其他都是 0。
    var cut = SIMD4<Float>(MuseumItem.uncut, 0, 0, 0)

    static let uncut: Float = 1_000_000
}

enum MuseumSlot {
    static let vertices = 0
    static let frame = 1
    static let item = 2
    static let waves = 3
    static let bones = 4
    static let show = 5
    static let shadow = 0
    static let picture = 1
}

enum MuseumPixels {
    /// 不用 sRGB 那種，透明的才會跟草稿一樣在 sRGB 上混。
    static let color: MTLPixelFormat = .bgra8Unorm
    static let depth: MTLPixelFormat = .depth32Float
    static let samples = 4
    static let shadow = 2048
}

extension simd_float4x4 {
    init(_ m: Museum3DMatrix) { self.init(columns: (m.x, m.y, m.z, m.w)) }
}

// MARK: - 準備

final class MuseumRenderer {
    /// 開不了立體畫面是 nil。
    static let shared = MuseumRenderer()

    /// 用哪兩支著色器畫。fragment 是 nil 就只拍影子。
    struct Pipe: Hashable {
        let vertex: String
        let fragment: String?
        var isClear = false
    }

    /// 連著的同一個零件。
    struct Run {
        let pipe: Pipe
        let mesh: Int
        let isTwoSided: Bool
        var items: [MuseumItem]
    }

    let device: MTLDevice
    let queue: MTLCommandQueue
    let model: Museum3DModel
    private let library: MTLLibrary
    private let blob: MTLBuffer
    private let shadowMap: MTLTexture
    private let solidDepth: MTLDepthStencilState
    private let clearDepth: MTLDepthStencilState
    private var pipelines: [Pipe: MTLRenderPipelineState] = [:]
    private var rooms: [Bool: MTLTexture] = [:]

    private init?() {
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
              let solidDepth = Self.depth(device, writes: true),
              let clearDepth = Self.depth(device, writes: false)
        else { return nil }
        self.device = device
        self.queue = queue
        self.library = library
        self.blob = blob
        self.shadowMap = shadowMap
        self.solidDepth = solidDepth
        self.clearDepth = clearDepth
        model = pack.model
        // 最基本的兩支做不出來，其他的也不用試了。
        guard pipeline(Pipe(vertex: "museumVertex", fragment: "museumLit")) != nil,
              pipeline(Pipe(vertex: "museumShadowVertex", fragment: nil)) != nil else { return nil }
        // 注水才用到的那一支先做好，蓋缸的時候才不會卡一下。
        _ = pipeline(Pipe(vertex: "museumVertex", fragment: "museumCutLit"))
    }

    private static func shadowMap(_ device: MTLDevice) -> MTLTexture? {
        let plan = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: MuseumPixels.depth, width: MuseumPixels.shadow, height: MuseumPixels.shadow, mipmapped: false
        )
        plan.usage = [.renderTarget, .shaderRead]
        plan.storageMode = .private
        return device.makeTexture(descriptor: plan)
    }

    private static func depth(_ device: MTLDevice, writes: Bool) -> MTLDepthStencilState? {
        let plan = MTLDepthStencilDescriptor()
        plan.depthCompareFunction = .lessEqual
        plan.isDepthWriteEnabled = writes
        return device.makeDepthStencilState(descriptor: plan)
    }

    /// 第一次用到才做。做不出來就不畫那一樣。
    private func pipeline(_ pipe: Pipe) -> MTLRenderPipelineState? {
        if let made = pipelines[pipe] { return made }
        let plan = MTLRenderPipelineDescriptor()
        plan.vertexFunction = library.makeFunction(name: pipe.vertex)
        plan.depthAttachmentPixelFormat = MuseumPixels.depth
        if let name = pipe.fragment {
            guard let finish = library.makeFunction(name: name), let target = plan.colorAttachments[0] else { return nil }
            plan.fragmentFunction = finish
            plan.rasterSampleCount = MuseumPixels.samples
            target.pixelFormat = MuseumPixels.color
            target.isBlendingEnabled = pipe.isClear
            target.sourceRGBBlendFactor = .one
            target.sourceAlphaBlendFactor = .one
            target.destinationRGBBlendFactor = pipe.isClear ? .oneMinusSourceAlpha : .zero
            target.destinationAlphaBlendFactor = pipe.isClear ? .oneMinusSourceAlpha : .zero
        }
        guard plan.vertexFunction != nil, let made = try? device.makeRenderPipelineState(descriptor: plan) else { return nil }
        pipelines[pipe] = made
        return made
    }

    /// 看魚頁遠處的圖，白天晚上各一張。
    func room(isNight: Bool) -> MTLTexture? {
        if let made = rooms[isNight] { return made }
        let range = isNight ? model.nightRoom : model.dayRoom
        let data = Data(bytes: blob.contents() + range.lowerBound, count: range.count)
        // SRGB 給 false：著色器直接拿來用，不轉線性。
        let made = try? MTKTextureLoader(device: device).newTexture(data: data, options: [.SRGB: false])
        rooms[isNight] = made
        return made
    }

    // MARK: - 排成一批一批

    /// 不透明的：同一個零件放一起，先後沒關係。
    func solidRuns(_ items: [Museum3DItem], pipe: (Museum3DItem) -> Pipe, make: (Museum3DItem) -> MuseumItem) -> [Run] {
        var runs: [Run] = []
        var found: [Int: [Int]] = [:]
        for item in items {
            let part = item.part
            let use = pipe(item)
            let same = found[part.mesh]?.first { runs[$0].pipe == use && runs[$0].isTwoSided == part.isTwoSided }
            if let same {
                runs[same].items.append(make(item))
            } else {
                found[part.mesh, default: []].append(runs.count)
                runs.append(Run(pipe: use, mesh: part.mesh, isTwoSided: part.isTwoSided, items: [make(item)]))
            }
        }
        return runs
    }

    /// 透明的：已經照先後排好了，連著的同一個零件才能一起畫。
    func clearRuns(_ items: [Museum3DItem], pipe: (Museum3DItem) -> Pipe, make: (Museum3DItem) -> MuseumItem) -> [Run] {
        var runs: [Run] = []
        for item in items {
            let part = item.part
            let use = pipe(item)
            if let last = runs.last, last.pipe == use, last.mesh == part.mesh, last.isTwoSided == part.isTwoSided {
                runs[runs.count - 1].items.append(make(item))
            } else {
                runs.append(Run(pipe: use, mesh: part.mesh, isTwoSided: part.isTwoSided, items: [make(item)]))
            }
        }
        return runs
    }

    /// 一樣東西給著色器的樣子。
    func fill(_ item: Museum3DItem, color: SIMD4<Float>) -> MuseumItem {
        let part = item.part
        var made = MuseumItem(model: simd_float4x4(item.place))
        made.color = color
        made.a = part.a
        made.b = part.b
        made.extra = SIMD4(part.rep.x, part.rep.y, part.sways ? 1 : 0, item.isFlipped ? 1 : 0)
        made.wave = item.bones < 0 ? item.wave : SIMD4(Float(item.bones), 0, 0, 0)
        made.fit = model.meshes[part.mesh].fit
        // w 是看魚頁的記號，預設都關著。
        made.fin = SIMD4(item.fin.x, item.fin.y, item.fin.z, 0)
        made.tip = SIMD4(item.tip.x, item.tip.y, item.tip.z, 0)
        made.cut.x = item.cut ?? MuseumItem.uncut
        made.cut.y = item.worn
        return made
    }

    /// 這個零件的點用哪一支：會擺的魚、有骨頭的人、其他。
    func vertexName(_ item: Museum3DItem, isShadow: Bool) -> String {
        let shadow = isShadow ? "Shadow" : ""
        if item.bones >= 0 { return "museumPerson\(shadow)Vertex" }
        return model.meshes[item.part.mesh].morph >= 0 ? "museumFish\(shadow)Vertex" : "museum\(shadow)Vertex"
    }

    func shadowRuns(_ items: [Museum3DItem]) -> [Run] {
        solidRuns(
            items.filter { $0.part.casts && !$0.part.isClear },
            pipe: { Pipe(vertex: vertexName($0, isShadow: true), fragment: nil) }, make: { fill($0, color: .one) }
        )
    }

    // MARK: - 送出去

    func bones(_ list: [Museum3DMatrix]) -> MTLBuffer? {
        let matrices = list.isEmpty ? [matrix_identity_float4x4] : list.map { simd_float4x4($0) }
        return device.makeBuffer(
            bytes: matrices, length: matrices.count * MemoryLayout<simd_float4x4>.stride, options: .storageModeShared
        )
    }

    /// 一格共用的先放好。
    func begin(_ encoder: MTLRenderCommandEncoder, frame: MuseumFrame, bones: MTLBuffer?) {
        var frame = frame
        let size = MemoryLayout<MuseumFrame>.stride
        encoder.setVertexBytes(&frame, length: size, index: MuseumSlot.frame)
        encoder.setFragmentBytes(&frame, length: size, index: MuseumSlot.frame)
        encoder.setVertexBuffer(bones, offset: 0, index: MuseumSlot.bones)
        // 從外面看逆時針是正面，跟 three.js 一樣。
        encoder.setFrontFacing(.counterClockwise)
    }

    /// 拍影子。
    func castShadows(_ runs: [Run], frame: MuseumFrame, bones: MTLBuffer?, buffer: MTLCommandBuffer) {
        let shade = MTLRenderPassDescriptor()
        shade.depthAttachment.texture = shadowMap
        shade.depthAttachment.loadAction = .clear
        shade.depthAttachment.storeAction = .store
        shade.depthAttachment.clearDepth = 1
        guard let encoder = buffer.makeRenderCommandEncoder(descriptor: shade) else { return }
        begin(encoder, frame: frame, bones: bones)
        encoder.setDepthStencilState(solidDepth)
        encode(runs, encoder)
        encoder.endEncoding()
    }

    func useSolid(_ encoder: MTLRenderCommandEncoder) {
        encoder.setFragmentTexture(shadowMap, index: MuseumSlot.shadow)
        encoder.setDepthStencilState(solidDepth)
    }

    /// 不寫深度：透明的、遠處的圖。
    func useClear(_ encoder: MTLRenderCommandEncoder) { encoder.setDepthStencilState(clearDepth) }

    /// 有模型的。
    func encode(_ runs: [Run], _ encoder: MTLRenderCommandEncoder) {
        for run in runs {
            guard let state = pipeline(run.pipe), let items = share(run.items) else { continue }
            let mesh = model.meshes[run.mesh]
            encoder.setRenderPipelineState(state)
            encoder.setCullMode(run.isTwoSided || run.pipe.fragment == nil ? .none : .back)
            encoder.setVertexBuffer(blob, offset: mesh.v, index: MuseumSlot.vertices)
            encoder.setVertexBuffer(items, offset: 0, index: MuseumSlot.item)
            if mesh.morph >= 0 { encoder.setVertexBuffer(blob, offset: mesh.morph, index: MuseumSlot.waves) }
            if run.pipe.fragment != nil { encoder.setFragmentBuffer(items, offset: 0, index: MuseumSlot.item) }
            encoder.drawIndexedPrimitives(
                type: .triangle, indexCount: mesh.n, indexType: .uint16, indexBuffer: blob, indexBufferOffset: mesh.i,
                instanceCount: run.items.count
            )
        }
    }

    /// 沒有模型的：點由著色器自己排。
    func encode(_ pipe: Pipe, points: Int, items: [MuseumItem], _ encoder: MTLRenderCommandEncoder) {
        guard let state = pipeline(pipe), !items.isEmpty, let shared = share(items) else { return }
        encoder.setRenderPipelineState(state)
        encoder.setCullMode(.none)
        encoder.setVertexBuffer(shared, offset: 0, index: MuseumSlot.item)
        encoder.setFragmentBuffer(shared, offset: 0, index: MuseumSlot.item)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: points, instanceCount: items.count)
    }

    private func share(_ items: [MuseumItem]) -> MTLBuffer? {
        device.makeBuffer(
            bytes: items, length: items.count * MemoryLayout<MuseumItem>.stride, options: .storageModeShared
        )
    }
}
