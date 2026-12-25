import CoreGraphics
import FinanceCore
import Foundation
import Metal
import simd

/// 畫看魚：一缸近看。照草稿 look.js，著色器在 MuseumLook.metal，鏡頭在 MuseumLookMotion.swift。
/// 一格三步：上面那盞燈拍影子 → 從地板下面拍一張小的倒影 → 主畫面。

// MARK: - 跟 MuseumLook.metal 共用的排列，要一起改

struct MuseumShow {
    var mirror: simd_float4x4
    var camera = SIMD4<Float>.zero
    var forward = SIMD4<Float>.zero
    var spot = SIMD4<Float>.zero
    var aim = SIMD4<Float>.zero
    var key = SIMD4<Float>.zero
    var front = SIMD4<Float>.zero
    var frontColor = SIMD4<Float>.zero
    var rim = SIMD4<Float>.zero
    var rimColor = SIMD4<Float>.zero
    var sky = SIMD4<Float>.zero
    var ground = SIMD4<Float>.zero
    var fog = SIMD4<Float>.zero
    var box = SIMD4<Float>.zero
    var lit = SIMD4<Float>.zero
    var glow = SIMD4<Float>.zero
    var floorDark = SIMD4<Float>.zero
    var low = SIMD4<Float>.zero
    var top = SIMD4<Float>.zero
}

// MARK: - 缸和倒影

/// 正在看的那一缸。
struct MuseumLookScene {
    let site: Int
    let tank: Museum3DTank
    let kind: MuseumKind
    let level: Int
    let hasShip: Bool
    /// 沉船以外的造景。
    let decor: [String]
    /// 寬、高、深。
    let size: SIMD3<Float>
    /// 背後有岩壁，不能繞到後面看。
    let isBack: Bool
}

/// 倒影那張小圖，每個畫布自己一份。
final class MuseumLookMirror {
    private static let width: CGFloat = 300

    private(set) var picture: MTLTexture?
    private var paint: MTLTexture?
    private var depth: MTLTexture?

    /// 大小變了才重開。開不出來是 nil，那一格就沒有新的倒影。
    func pass(device: MTLDevice, size: CGSize) -> MTLRenderPassDescriptor? {
        let k = min(1, Self.width / max(1, size.width))
        let wide = max(8, Int((size.width * k).rounded())), tall = max(8, Int((size.height * k).rounded()))
        if picture?.width != wide || picture?.height != tall { make(device, wide, tall) }
        guard let picture, let paint, let depth else { return nil }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = paint
        pass.colorAttachments[0].resolveTexture = picture
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .multisampleResolve
        pass.depthAttachment.texture = depth
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.storeAction = .dontCare
        pass.depthAttachment.clearDepth = 1
        return pass
    }

    private func make(_ device: MTLDevice, _ wide: Int, _ tall: Int) {
        let plan = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: MuseumPixels.color, width: wide, height: tall, mipmapped: true
        )
        plan.usage = [.renderTarget, .shaderRead]
        plan.storageMode = .private
        picture = device.makeTexture(descriptor: plan)
        paint = many(device, MuseumPixels.color, wide, tall)
        depth = many(device, MuseumPixels.depth, wide, tall)
    }

    private func many(_ device: MTLDevice, _ format: MTLPixelFormat, _ wide: Int, _ tall: Int) -> MTLTexture? {
        let plan = MTLTextureDescriptor()
        plan.textureType = .type2DMultisample
        plan.pixelFormat = format
        plan.width = wide
        plan.height = tall
        plan.sampleCount = MuseumPixels.samples
        plan.usage = .renderTarget
        plan.storageMode = .private
        return device.makeTexture(descriptor: plan)
    }
}

// MARK: - 畫

extension MuseumRenderer {
    /// 一格裡主畫面和倒影都要的東西。
    private struct LookSet {
        let scene: MuseumLookScene
        let shot: MuseumLookShot
        let solids: [Run]
        let clears: [Museum3DItem]
        let skin: MuseumSkin?
        let time: Float
    }

    /// 缸不見了：整片暗的。
    func drawNothing(isNight: Bool, pass: MTLRenderPassDescriptor, buffer: MTLCommandBuffer) {
        pass.colorAttachments[0].clearColor = Self.clear((isNight ? model.nightShow : model.dayShow).top)
        buffer.makeRenderCommandEncoder(descriptor: pass)?.endEncoding()
    }

    func drawLook(
        _ scene: MuseumLookScene, shot: MuseumLookShot, size: CGSize, isNight: Bool, time: Float,
        skin: MuseumSkin? = nil, mirror: MuseumLookMirror, pass: MTLRenderPassDescriptor, buffer: MTLCommandBuffer
    ) {
        let look = isNight ? model.nightShow : model.dayShow
        guard let water = model.water[scene.kind], model.stages.indices.contains(scene.level) else {
            drawNothing(isNight: isNight, pass: pass, buffer: buffer)
            return
        }
        let light = Self.lamp(scene.size)
        var show = Self.show(look, water, scene.size, shot)
        skin?.light(&show, isNight: isNight)
        let items = scene.tank.lookItems()
        let solids = items.filter { !$0.part.isClear }
        let stage = model.stages[scene.level]

        let frame = MuseumFrame(
            view: shot.view, sunView: light, eye: SIMD4(simd_normalize(shot.eye - shot.target), time)
        )
        let casts = shadowRuns(solids) + [stage.stand, stage.trim].map {
            prop($0, color: .one, rough: 1, vertex: "museumShadowVertex", fragment: nil)
        }
        castShadows(casts, frame: frame, bones: nil, buffer: buffer)

        let props = [
            prop(stage.stand, color: skin?.stand ?? look.stand, rough: 1, vertex: "museumVertex", fragment: "lookLit"),
            prop(stage.trim, color: skin?.trim ?? look.trim, rough: 0.8, vertex: "museumVertex", fragment: "lookLit"),
        ]
        let set = LookSet(
            scene: scene, shot: shot, solids: lookRuns(solids, scene.kind, look, skin) + props,
            clears: items.filter(\.part.isClear), skin: skin, time: time
        )
        drawMirror(set, frame: frame, show: show, top: look.top, size: size, mirror: mirror, buffer: buffer)

        pass.colorAttachments[0].clearColor = Self.clear(look.top)
        guard let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        begin(encoder, frame: frame, bones: nil)
        encoder.setFragmentBytes(&show, length: MemoryLayout<MuseumShow>.stride, index: MuseumSlot.show)
        if let hall = self.room(isNight: isNight) {
            useClear(encoder)
            encoder.setFragmentTexture(hall, index: MuseumSlot.picture)
            encode(Pipe(vertex: "lookRoomVertex", fragment: "lookRoom"), points: 288, items: [Self.blank], encoder)
        }
        useSolid(encoder)
        let strip = prop(
            stage.strip, color: skin?.strip ?? water.strip, rough: 1, vertex: "museumVertex", fragment: "lookFlat"
        )
        encode(set.solids + [strip], encoder)
        if let picture = mirror.picture {
            encoder.setFragmentTexture(picture, index: MuseumSlot.picture)
            encode(Pipe(vertex: "lookPlaneVertex", fragment: "lookFloor"), points: 6, items: [Self.ground], encoder)
        }
        useClear(encoder)
        let back = scene.size.z * 0.75
        let behind = SIMD3<Float>(-back * sin(shot.az), scene.size.y / 2, -back * cos(shot.az))
        let halo = Museum3DMatrix.move(behind)
            .then(.turn(y: shot.az)).then(.grow(SIMD3(scene.size.x * 2.3, scene.size.y * 3, 1)))
        plane("lookHalo", [halo], encoder)
        drawClears(set, frame: frame, isMirror: false, encoder)
        encode(Pipe(vertex: "lookVeilVertex", fragment: "lookVeil", isClear: true), points: 3, items: [Self.blank], encoder)
        encoder.endEncoding()
    }

    /// 只有缸、檯子、框、水面和光束，其他的不映。
    private func drawMirror(
        _ set: LookSet, frame: MuseumFrame, show: MuseumShow, top: SIMD4<Float>, size: CGSize,
        mirror: MuseumLookMirror, buffer: MTLCommandBuffer
    ) {
        guard let pass = mirror.pass(device: device, size: size) else { return }
        var frame = frame
        var show = show
        let eye = set.shot.mirrorEye
        let forward = simd_normalize(set.shot.mirrorTarget - eye)
        frame.view = set.shot.mirrorView
        frame.eye = SIMD4(-forward, set.time)
        show.camera = SIMD4(eye, 0)
        show.forward = SIMD4(forward, show.forward.w)
        pass.colorAttachments[0].clearColor = Self.clear(top)
        guard let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        begin(encoder, frame: frame, bones: nil)
        encoder.setFragmentBytes(&show, length: MemoryLayout<MuseumShow>.stride, index: MuseumSlot.show)
        useSolid(encoder)
        encode(set.solids, encoder)
        useClear(encoder)
        drawClears(set, frame: frame, isMirror: true, encoder)
        encoder.endEncoding()
        guard let picture = mirror.picture, let blit = buffer.makeBlitCommandEncoder() else { return }
        blit.generateMipmaps(for: picture)
        blit.endEncoding()
    }

    /// 透明的照草稿的先後：水 2、光束和氣泡 3、水面 4、玻璃 5、反光 6。
    private func drawClears(_ set: LookSet, frame: MuseumFrame, isMirror: Bool, _ encoder: MTLRenderCommandEncoder) {
        let toward = SIMD3(frame.eye.x, frame.eye.y, frame.eye.z)
        let sorted = set.clears.map { item in
            (item: item, near: simd_dot(SIMD3(item.place.w.x, item.place.w.y, item.place.w.z), toward))
        }.sorted { one, two in
            let a = one.item.part.order, b = two.item.part.order
            return a != b ? a < b : one.near < two.near
        }
        func draw(_ orders: ClosedRange<Int>) {
            let list = sorted.filter { orders.contains($0.item.part.order) }.map(\.item)
            encode(
                clearRuns(list, pipe: { lookPipe($0) }, make: { dressed(fill($0, color: $0.part.day), $0, set.skin) }),
                encoder
            )
        }
        let size = set.scene.size
        draw(0...2)
        let long = (size.x * size.x + size.z * size.z).squareRoot()
        plane("lookBeam", [Float(-0.32), 0, 0.3].map { z in
            Museum3DMatrix.turn(y: set.shot.az).then(.move(SIMD3(0, size.y / 2 + 0.04, z * size.z)))
                .then(.grow(SIMD3(long, size.y - 0.22, 1)))
        }, encoder)
        if !isMirror { drawBubbles(set, frame: frame, encoder) }
        draw(3...4)
        let flat = Museum3DMatrix.move(SIMD3(0, size.y - 0.085, 0)).then(.turn(x: -Float.pi / 2))
            .then(.grow(SIMD3(size.x - 0.06, size.z - 0.06, 1)))
        plane("lookTop", [flat], encoder)
        draw(5...9)
        if !isMirror { plane("lookPane", Self.panes(size), encoder) }
    }

    /// 圓氣泡三串，永遠朝著鏡頭。
    private func drawBubbles(_ set: LookSet, frame: MuseumFrame, _ encoder: MTLRenderCommandEncoder) {
        let back = SIMD3(frame.eye.x, frame.eye.y, frame.eye.z)
        let right = simd_normalize(simd_cross(SIMD3<Float>(0, 1, 0), back))
        let up = simd_cross(back, right)
        let homes = [SIMD2<Float>(-0.36, 0.05), SIMD2<Float>(0.3, -0.05), SIMD2<Float>(0.4, 0.3)]
        let size = set.scene.size
        let items = (0..<21).map { index -> MuseumItem in
            func roll(_ k: Int) -> Float {
                let v = sin(Float(index * 5 + k + 1) * 12.9898) * 437.585
                return v - v.rounded(.down)
            }
            let home = homes[index % 3], shift = roll(3), wide = 0.045 + roll(4) * 0.05
            let far = set.time * (0.12 + roll(2) * 0.05) + shift
            let y = far - far.rounded(.down)
            let wobble: Float = sin(set.time * 2 + shift * 40) * 0.03
            let x: Float = home.x * size.x + (roll(0) - 0.5) * 0.1
            let z: Float = home.y * size.z + (roll(1) - 0.5) * 0.1
            let at = SIMD3<Float>(x + wobble, 0.17 + y * (size.y - 0.28), z)
            var item = MuseumItem(model: simd_float4x4(columns: (
                SIMD4<Float>(right * wide, 0), SIMD4<Float>(up * wide, 0), SIMD4<Float>(back, 0), SIMD4<Float>(at, 1)
            )))
            item.color.w = Self.smooth(0, 0.06, y) * (1 - Self.smooth(0.96, 1, y))
            return item
        }
        encode(Pipe(vertex: "lookPlaneVertex", fragment: "lookBubble", isClear: true), points: 6, items: items, encoder)
    }

    // MARK: 一樣一樣

    private func plane(_ fragment: String, _ places: [Museum3DMatrix], _ encoder: MTLRenderCommandEncoder) {
        encode(
            Pipe(vertex: "lookPlaneVertex", fragment: fragment, isClear: true), points: 6,
            items: places.map { MuseumItem(model: simd_float4x4($0)) }, encoder
        )
    }

    private func lookPipe(_ item: Museum3DItem) -> Pipe {
        let fragment: String
        switch item.part.kind {
        case .bed: fragment = "lookBed"
        case .flat: fragment = "lookFlat"
        case .water: fragment = "museumWater"
        default: fragment = "lookLit"
        }
        return Pipe(vertex: vertexName(item, isShadow: false), fragment: fragment, isClear: item.part.isClear)
    }

    /// 缸裡不透明的。岩壁換成看魚用的顏色，跟水拉開。
    private func lookRuns(
        _ items: [Museum3DItem], _ kind: MuseumKind, _ look: Museum3DModel.Show, _ skin: MuseumSkin?
    ) -> [Run] {
        solidRuns(items, pipe: { lookPipe($0) }, make: { item in
            var made = fill(item, color: item.part.day)
            if item.part.role == .cliff, let stone = look.cliff[kind] {
                made.color = stone
                made.a.w = 1
                made.fin.w = 1
            }
            return dressed(made, item, skin)
        })
    }

    /// 檯子、框、光條：素色、不起霧，位置已經在模型裡。
    private func prop(_ mesh: Int, color: SIMD4<Float>, rough: Float, vertex: String, fragment: String?) -> Run {
        var item = MuseumItem(model: matrix_identity_float4x4)
        item.color = color
        item.a.w = rough
        item.b.w = 1
        item.fit = model.meshes[mesh].fit
        item.fin.w = 1
        item.tip.w = 1
        return Run(pipe: Pipe(vertex: vertex, fragment: fragment), mesh: mesh, isTwoSided: false, items: [item])
    }

    private static let blank = MuseumItem(model: matrix_identity_float4x4)
    private static let ground = MuseumItem(model: simd_float4x4(
        Museum3DMatrix.move(SIMD3(0, MuseumLookShot.floor, 0)).then(.turn(x: -Float.pi / 2))
            .then(.grow(SIMD3(30, 30, 1)))
    ))

    /// 四面玻璃，正面朝外。
    private static func panes(_ size: SIMD3<Float>) -> [Museum3DMatrix] {
        (0..<4).map { side in
            let isFront = side % 2 == 0
            let wide = (isFront ? size.x : size.z) + 0.02, out = (isFront ? size.z : size.x) / 2 + 0.01
            return Museum3DMatrix.move(SIMD3(0, size.y / 2 + 0.05, 0)).then(.turn(y: Float(side) * Float.pi / 2))
                .then(.move(SIMD3(0, 0, out))).then(.grow(SIMD3(wide, size.y - 0.12, 1)))
        }
    }

    // MARK: 燈和顏色

    private static func lampPlace(_ size: SIMD3<Float>) -> SIMD3<Float> { SIMD3(size.x * 0.1, size.y + 7, size.z * 0.45) }
    private static let lampTarget = SIMD3<Float>(0, 0.2, 0)
    /// 光圈的一半多大，剛好罩住缸。
    private static func lampAngle(_ size: SIMD3<Float>) -> Float { atan(size.x * 0.72 / 7.6) }

    /// 從上面那盞燈看過來，拍影子和投波光用。
    private static func lamp(_ size: SIMD3<Float>) -> simd_float4x4 {
        MuseumLookShot.matrix(
            from: lampPlace(size), to: lampTarget, spread: tan(lampAngle(size)), aspect: 1, lift: 0, near: 2, far: 14
        )
    }

    private static func show(
        _ look: Museum3DModel.Show, _ water: Museum3DModel.Water, _ size: SIMD3<Float>, _ shot: MuseumLookShot
    ) -> MuseumShow {
        let lamp = lampPlace(size), angle = lampAngle(size), far = simd_length(shot.eye)
        let front = SIMD3<Float>(shot.eye.x, shot.target.y + 1.8, shot.eye.z)
        let rim = SIMD3<Float>(-5 * sin(shot.az), size.y + 2.4, -5 * cos(shot.az))
        var show = MuseumShow(mirror: shot.mirrorView)
        show.camera = SIMD4(shot.eye, 0)
        // 魚清楚，後面的岩壁沉下去。
        show.forward = SIMD4(simd_normalize(shot.target - shot.eye), far - size.z * 0.08)
        show.spot = SIMD4(lamp, far + size.z * 0.72)
        show.aim = SIMD4(simd_normalize(lamp - lampTarget), cos(angle))
        show.key = SIMD4(look.key.x, look.key.y, look.key.z, cos(angle * 0.3))
        show.front = SIMD4(simd_normalize(front), 0)
        show.frontColor = look.front
        show.rim = SIMD4(simd_normalize(rim), 0)
        show.rimColor = look.rim
        show.sky = look.sky
        show.ground = look.ground
        show.fog = water.fog
        show.box = SIMD4(size, 0)
        show.lit = water.lit
        show.glow = water.floor
        show.floorDark = look.floor
        show.low = look.low
        show.top = look.top
        return show
    }

    private static func smooth(_ low: Float, _ high: Float, _ v: Float) -> Float {
        let k = min(1, max(0, (v - low) / (high - low)))
        return k * k * (3 - 2 * k)
    }

    /// 清畫面的顏色不會自己轉，要先換成 sRGB。
    private static func clear(_ color: SIMD4<Float>) -> MTLClearColor {
        func srgb(_ v: Float) -> Double {
            let v = Double(v)
            return v <= 0.0031308 ? v * 12.92 : 1.055 * pow(v, 1 / 2.4) - 0.055
        }
        return MTLClearColor(red: srgb(color.x), green: srgb(color.y), blue: srgb(color.z), alpha: 1)
    }
}
