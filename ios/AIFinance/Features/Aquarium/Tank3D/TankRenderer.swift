// swiftlint:disable file_length
// 跟著色器共用的排列、形狀、管線和畫的順序要對著看，放同一個檔。
import FinanceCore
import Foundation
import Metal
import QuartzCore
import simd
import UIKit

/// 把 TankScene 算好的位置畫出來。著色器在 TankShaders.metal，長相照 design/aquarium/home-3d/tank.js。
/// 畫的先後：不透明的（佈景、底座、水草、魚、水花）全部先畫，再從最遠的缸開始，
/// 每缸照 影子 → 水的背面 → 泡泡 → 水的正面 → 玻璃。

// MARK: - 跟著色器共用的排列（TankShaders.metal 開頭有同一份，要一起改）
// 只用 SIMD4<Float> 和 4×4 矩陣，兩邊都是 16 的倍數，不會對不齊。

/// 整個畫面共用，96 位元組。
struct TankFrameUniforms {
    var viewProjection: simd_float4x4
    /// xyz 眼睛的位置，w 時間（秒）。
    var eye: SIMD4<Float>
    /// rgb 背景色，w 深色是 1。
    var background: SIMD4<Float>
}

/// 一個方塊模型，96 位元組。
struct TankVoxelInstance {
    var model: simd_float4x4
    /// xyz 在缸裡的位置（算焦散用），w 水面高度。
    var place: SIMD4<Float>
    /// x 擺尾幅度，y 相位，z 水草擺幅，w 往背景色淡多少。
    var motion: SIMD4<Float>
}

/// 一缸的水、泡泡、玻璃、影子，96 位元組。
struct TankWaterUniforms {
    var model: simd_float4x4
    /// x 水面高度，y 晃動，z 水花的波，w 往背景色淡多少。
    var water: SIMD4<Float>
    /// xy 水花的位置（x、z），z 泡泡一個單位幾個像素，w 泡泡錯開多少。
    var extra: SIMD4<Float>
}

/// 傳給著色器的第幾格。
private enum Slot {
    static let vertices = 0
    static let frame = 1
    static let item = 2
}

// MARK: - 數字

/// 鏡頭：tank.js 的 ring。
private enum CameraLook {
    static let eyeHeight: Float = 9.2
    static let distance: Float = 30
    static let lookHeight: Float = 2.75
    /// 上下看得到幾度。
    static let fieldOfView: Float = 22.5
    /// 橫向至少看得到這麼寬，手機窄就往後退。
    static let leastWidth: Float = 15.2
    static let near: Float = 1
    static let far: Float = 200
}

/// 每樣東西的尺寸和擺動。
private enum PartLook {
    static let fishWag: Float = 0.16
    static let weedSway: Float = 0.022
    static let weedRate: Float = 1.1
    /// 水比玻璃小一圈。
    static let waterInset: Float = 0.12
    /// 水面一個單位切幾格，浪才彎得順。
    static let waterDetail: Float = 3
    /// 底座比缸大一圈、多厚、中心多低、什麼顏色（深梅色）。
    static let baseGrow: Float = 0.5
    static let baseThick: Float = 0.45
    static let baseDrop: Float = -0.23
    static let baseColor = SIMD3<Float>(0.40, 0.29, 0.35)
    /// 底座不泡水，水面給很低就不會有焦散。
    static let dryLevel: Float = -9
    /// 影子比缸大幾倍、多低。
    static let shadowWide: Float = 1.7
    static let shadowDeep: Float = 1.9
    static let shadowDrop: Float = -0.5
    /// 一缸幾顆泡泡、離中間多寬、三串各自散多開、前後多深。
    static let bubbleCount = 18
    static let bubbleWide: Float = 0.3
    static let bubbleSpread: Float = 0.7
    static let bubbleDeep: Float = 0.7
}

/// 畫布的格式。TankMetalView 和管線要用同一組。
enum TankCanvas {
    /// 不用 sRGB 那種：樣品的顏色直接在 sRGB 數值上算和混。
    static let color: MTLPixelFormat = .bgra8Unorm
    static let depth: MTLPixelFormat = .depth32Float
    static let samples = 4
}

// MARK: - GPU 和資料檔（整個 app 一份）

/// 畫得出來才有：手機有 Metal、著色器在、資料檔讀得到。
final class TankGPU {
    /// 第一次用到才開。開不起來就一直是 nil，畫面改用舊的一排小魚缸。
    static let shared: TankGPU? = TankGPU()

    let device: MTLDevice
    let queue: MTLCommandQueue
    let library: MTLLibrary
    let pack: Tank3DPack

    private static let functions: Set<String> = [
        "tankVoxelVertex", "tankVoxelFragment", "tankWaterVertex", "tankWaterBackFragment",
        "tankWaterFrontFragment", "tankGlassVertex", "tankGlassFragment", "tankShadowVertex",
        "tankShadowFragment", "tankBubbleVertex", "tankBubbleFragment", "tankSplashVertex", "tankSplashFragment",
    ]

    private init?() {
        guard let device = MTLCreateSystemDefaultDevice(),
              device.supportsTextureSampleCount(TankCanvas.samples),
              let queue = device.makeCommandQueue(),
              let library = device.makeDefaultLibrary(),
              Self.functions.isSubset(of: Set(library.functionNames)),
              let url = Bundle.main.url(forResource: "Tank3D", withExtension: "bin"),
              let data = try? Data(contentsOf: url),
              let pack = Tank3DPack(data: data)
        else { return nil }
        self.device = device
        self.queue = queue
        self.library = library
        self.pack = pack
    }

    /// 一種魚身高的一半。模型的原點在正中間，格子從 0 開始數。
    func halfHeight(of fish: String) -> Float {
        guard let model = pack.models[fishName(fish)] else { return 0 }
        return (model.mid.y + 0.5) * model.size
    }

    /// 資料檔裡沒有這種魚就用共用的那一種。
    func fishName(_ name: String) -> String { pack.models[name] == nil ? "fish-0" : name }

    /// 沒有這個佈景就用「這個月」那一缸的。
    func sceneCode(_ code: String) -> String { pack.models["scene-" + code] == nil ? "month" : code }
}

// MARK: - 網格

/// 送上 GPU 的一個模型。
final class TankMesh {
    let vertices: MTLBuffer
    let indices: MTLBuffer
    let count: Int

    /// 一個頂點 48 位元組，跟著色器的 TankVertex 一樣。
    init?(device: MTLDevice, vertices list: [Tank3DVertex], indices order: [UInt32]) {
        guard !list.isEmpty, !order.isEmpty,
              let vertices = device.makeBuffer(
                bytes: list, length: list.count * MemoryLayout<Tank3DVertex>.stride, options: .storageModeShared
              ),
              let indices = device.makeBuffer(
                bytes: order, length: order.count * MemoryLayout<UInt32>.stride, options: .storageModeShared
              )
        else { return nil }
        self.vertices = vertices
        self.indices = indices
        count = order.count
    }
}

/// 盒子的一面：u、v、n 是三個方向各在哪一軸（0 x、1 y、2 z）。
private struct BoxSide {
    let u: Int
    let v: Int
    let n: Int
    let uSign: Float
    let vSign: Float
    let nSign: Float

    /// 順序和方向跟 three.js 的 BoxGeometry 一樣：玻璃的反光條才會在同一個位置。從外面看是逆時針。
    static let all: [BoxSide] = [
        BoxSide(u: 2, v: 1, n: 0, uSign: -1, vSign: -1, nSign: 1),
        BoxSide(u: 2, v: 1, n: 0, uSign: 1, vSign: -1, nSign: -1),
        BoxSide(u: 0, v: 2, n: 1, uSign: 1, vSign: 1, nSign: 1),
        BoxSide(u: 0, v: 2, n: 1, uSign: 1, vSign: -1, nSign: -1),
        BoxSide(u: 0, v: 1, n: 2, uSign: 1, vSign: -1, nSign: 1),
        BoxSide(u: 0, v: 1, n: 2, uSign: -1, vSign: -1, nSign: -1),
    ]
}

/// 不在資料檔裡、自己做的形狀。
private struct TankShapes {
    let water: TankMesh
    let glass: TankMesh
    let base: TankMesh
    let shadow: TankMesh
    let splash: TankMesh
    /// 每顆泡泡一個 SIMD4：x、從半路的哪裡開始、z、大小。
    let bubbles: MTLBuffer

    init?(device: MTLDevice) {
        let tank = SIMD3<Float>(TankSize.width, TankSize.height, TankSize.depth)
        let up = SIMD3<Float>(0, 0.5, 0)
        let inset = SIMD3<Float>(PartLook.waterInset, 0, PartLook.waterInset)
        let grow = SIMD3<Float>(PartLook.baseGrow, 0, PartLook.baseGrow)
        let detail = SIMD3<Int>(
            Int((tank.x * PartLook.waterDetail).rounded()), 1, Int((tank.z * PartLook.waterDetail).rounded())
        )
        // 水的高度是 0…1，著色器再拉到水面。
        let waterSize = SIMD3<Float>(tank.x, 1, tank.z) - inset
        let baseSize = SIMD3<Float>(tank.x, PartLook.baseThick, tank.z) + grow
        guard let water = Self.box(device, size: waterSize, center: up, cuts: detail),
              let glass = Self.box(device, size: tank, center: up * tank.y),
              let base = Self.box(
                device, size: baseSize, center: SIMD3(0, PartLook.baseDrop, 0), color: PartLook.baseColor
              ),
              let shadow = Self.floor(device),
              let splash = Self.box(device, size: SIMD3(repeating: 1), center: .zero),
              let bubbles = Self.bubbles(device)
        else { return nil }
        self.water = water
        self.glass = glass
        self.base = base
        self.shadow = shadow
        self.splash = splash
        self.bubbles = bubbles
    }

    /// 盒子。沒給顏色就把每一面的 uv 放進顏色（v 朝上）。
    private static func box(
        _ device: MTLDevice, size: SIMD3<Float>, center: SIMD3<Float>,
        cuts: SIMD3<Int> = SIMD3(1, 1, 1), color: SIMD3<Float>? = nil
    ) -> TankMesh? {
        var vertices: [Tank3DVertex] = []
        var indices: [UInt32] = []
        for side in BoxSide.all {
            let columns: Int = cuts[side.u]
            let rows: Int = cuts[side.v]
            let start: Int = vertices.count
            var normal = SIMD3<Float>(repeating: 0)
            normal[side.n] = side.nSign
            for row in 0...rows {
                for column in 0...columns {
                    let s: Float = Float(column) / Float(columns)
                    let t: Float = Float(row) / Float(rows)
                    var spot = SIMD3<Float>(repeating: 0)
                    spot[side.u] = (s - 0.5) * size[side.u] * side.uSign
                    spot[side.v] = (t - 0.5) * size[side.v] * side.vSign
                    spot[side.n] = size[side.n] / 2 * side.nSign
                    let paint: SIMD3<Float> = color ?? SIMD3<Float>(s, 1 - t, 0)
                    vertices.append(Tank3DVertex(position: spot + center, normal: normal, color: paint))
                }
            }
            for row in 0..<rows {
                for column in 0..<columns {
                    let a = UInt32(start + column + (columns + 1) * row)
                    let b = UInt32(start + column + (columns + 1) * (row + 1))
                    indices += [a, b, a + 1, b, b + 1, a + 1]
                }
            }
        }
        return TankMesh(device: device, vertices: vertices, indices: indices)
    }

    /// 影子那一片，平躺在缸底下。顏色放離中心多遠（±0.5）。
    private static func floor(_ device: MTLDevice) -> TankMesh? {
        let corners: [SIMD2<Float>] = [SIMD2(-0.5, 0.5), SIMD2(0.5, 0.5), SIMD2(0.5, -0.5), SIMD2(-0.5, -0.5)]
        let wide: Float = TankSize.width * PartLook.shadowWide
        let deep: Float = TankSize.depth * PartLook.shadowDeep
        let vertices: [Tank3DVertex] = corners.map { (corner: SIMD2<Float>) -> Tank3DVertex in
            Tank3DVertex(
                position: SIMD3<Float>(corner.x * wide, PartLook.shadowDrop, corner.y * deep),
                normal: SIMD3<Float>(0, 1, 0),
                color: SIMD3<Float>(corner.x, corner.y, 0)
            )
        }
        return TankMesh(device: device, vertices: vertices, indices: [0, 1, 2, 0, 2, 3])
    }

    private static func bubbles(_ device: MTLDevice) -> MTLBuffer? {
        var random = TankRandom(seed: "bubbles")
        var list: [SIMD4<Float>] = []
        for index in 0..<PartLook.bubbleCount {
            let line: Float = Float(index % 3 - 1) * TankSize.width * PartLook.bubbleWide
            let x: Float = line + (random.next() - 0.5) * PartLook.bubbleSpread
            let start: Float = random.next()
            let z: Float = (random.next() - 0.5) * TankSize.depth * PartLook.bubbleDeep
            list.append(SIMD4<Float>(x, start, z, 0.5 + random.next()))
        }
        return device.makeBuffer(
            bytes: list, length: list.count * MemoryLayout<SIMD4<Float>>.stride, options: .storageModeShared
        )
    }
}

// MARK: - 管線

/// 每種東西怎麼畫。
private struct TankPipelines {
    let voxel: MTLRenderPipelineState
    let splash: MTLRenderPipelineState
    let shadow: MTLRenderPipelineState
    let waterBack: MTLRenderPipelineState
    let waterFront: MTLRenderPipelineState
    let bubble: MTLRenderPipelineState
    let glass: MTLRenderPipelineState
    /// 不透明的會擋住後面的。
    let solidDepth: MTLDepthStencilState
    /// 透明的只看有沒有被擋住，自己不擋別人。
    let clearDepth: MTLDepthStencilState

    init?(gpu: TankGPU) {
        guard let voxel = Self.make(gpu, "tankVoxelVertex", "tankVoxelFragment", isClear: false),
              let splash = Self.make(gpu, "tankSplashVertex", "tankSplashFragment", isClear: false),
              let shadow = Self.make(gpu, "tankShadowVertex", "tankShadowFragment", isClear: true),
              let waterBack = Self.make(gpu, "tankWaterVertex", "tankWaterBackFragment", isClear: true),
              let waterFront = Self.make(gpu, "tankWaterVertex", "tankWaterFrontFragment", isClear: true),
              let bubble = Self.make(gpu, "tankBubbleVertex", "tankBubbleFragment", isClear: true),
              let glass = Self.make(gpu, "tankGlassVertex", "tankGlassFragment", isClear: true),
              let solidDepth = Self.depth(gpu.device, writes: true),
              let clearDepth = Self.depth(gpu.device, writes: false)
        else { return nil }
        self.voxel = voxel
        self.splash = splash
        self.shadow = shadow
        self.waterBack = waterBack
        self.waterFront = waterFront
        self.bubble = bubble
        self.glass = glass
        self.solidDepth = solidDepth
        self.clearDepth = clearDepth
    }

    private static func make(
        _ gpu: TankGPU, _ vertex: String, _ fragment: String, isClear: Bool
    ) -> MTLRenderPipelineState? {
        let plan = MTLRenderPipelineDescriptor()
        plan.vertexFunction = gpu.library.makeFunction(name: vertex)
        plan.fragmentFunction = gpu.library.makeFunction(name: fragment)
        plan.rasterSampleCount = TankCanvas.samples
        plan.depthAttachmentPixelFormat = TankCanvas.depth
        guard let target = plan.colorAttachments[0] else { return nil }
        target.pixelFormat = TankCanvas.color
        if isClear {
            // 著色器給的顏色已經乘過 alpha。
            target.isBlendingEnabled = true
            target.sourceRGBBlendFactor = .one
            target.sourceAlphaBlendFactor = .one
            target.destinationRGBBlendFactor = .oneMinusSourceAlpha
            target.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        }
        return try? gpu.device.makeRenderPipelineState(descriptor: plan)
    }

    private static func depth(_ device: MTLDevice, writes: Bool) -> MTLDepthStencilState? {
        let plan = MTLDepthStencilDescriptor()
        plan.depthCompareFunction = .lessEqual
        plan.isDepthWriteEnabled = writes
        return device.makeDepthStencilState(descriptor: plan)
    }
}

// MARK: - 背景準備

/// 管線、形狀和模型都在背景做好，做好一樣就通知一次。每種模型只做一次，全部的魚缸共用。
/// 只在主執行緒上用。
private final class TankStore {
    static let shared = TankStore()

    private(set) var pipelines: TankPipelines?
    private(set) var shapes: TankShapes?
    private var meshes: [String: TankMesh] = [:]
    /// 已經叫過的，不重複做。
    private var asked = Set<String>()
    private let worker = DispatchQueue(label: "org.domyweb.baicai.tank3d", qos: .userInitiated)

    /// 開始準備大家共用的東西。
    func start(_ gpu: TankGPU) {
        guard asked.insert("").inserted else { return }
        worker.async {
            let pipelines = TankPipelines(gpu: gpu)
            let shapes = TankShapes(device: gpu.device)
            DispatchQueue.main.async {
                self.pipelines = pipelines
                self.shapes = shapes
                NotificationCenter.default.post(name: TankRenderer.didLoad, object: nil)
            }
        }
    }

    /// 還沒做好先回 nil，同時排進去做。
    func mesh(_ name: String, gpu: TankGPU) -> TankMesh? {
        if let mesh = meshes[name] { return mesh }
        guard asked.insert(name).inserted else { return nil }
        worker.async {
            guard let raw = gpu.pack.mesh(name) else { return }
            let mesh = TankMesh(device: gpu.device, vertices: raw.vertices, indices: raw.indices)
            DispatchQueue.main.async {
                self.meshes[name] = mesh
                NotificationCenter.default.post(name: TankRenderer.didLoad, object: nil)
            }
        }
        return nil
    }
}

// MARK: - 鏡頭

private struct TankCamera {
    let viewProjection: simd_float4x4
    let eye: SIMD3<Float>
    /// 離鏡頭一個單位的東西，一個單位高是幾個像素。
    let pixelsPerUnit: Float

    init(pixels: CGSize) {
        let aspect = Float(pixels.width / pixels.height)
        let half: Float = tan(CameraLook.fieldOfView * .pi / 360)
        let away: Float = max(CameraLook.distance, CameraLook.leastWidth / (2 * half * aspect))
        eye = SIMD3(0, CameraLook.eyeHeight * away / CameraLook.distance, away)
        pixelsPerUnit = Float(pixels.height) / (2 * half)

        // 從眼睛看過去：鏡頭往 -z 看。
        let back: SIMD3<Float> = simd_normalize(eye - SIMD3<Float>(0, CameraLook.lookHeight, 0))
        let right: SIMD3<Float> = simd_normalize(simd_cross(SIMD3<Float>(0, 1, 0), back))
        let up: SIMD3<Float> = simd_cross(back, right)
        let view = simd_float4x4(columns: (
            SIMD4<Float>(right.x, up.x, back.x, 0),
            SIMD4<Float>(right.y, up.y, back.y, 0),
            SIMD4<Float>(right.z, up.z, back.z, 0),
            SIMD4<Float>(-simd_dot(right, eye), -simd_dot(up, eye), -simd_dot(back, eye), 1)
        ))
        // Metal 的深度是 0…1，跟 OpenGL 的 -1…1 不一樣。
        let deep: Float = CameraLook.far / (CameraLook.near - CameraLook.far)
        let projection = simd_float4x4(columns: (
            SIMD4<Float>(1 / (half * aspect), 0, 0, 0),
            SIMD4<Float>(0, 1 / half, 0, 0),
            SIMD4<Float>(0, 0, deep, -1),
            SIMD4<Float>(0, 0, deep * CameraLook.near, 0)
        ))
        viewProjection = projection * view
    }
}

/// 位置、左右轉、前後傾、縮放。順序跟 three.js 一樣：先縮放、再傾、再轉、最後移。
private func placed(_ position: SIMD3<Float>, turn: Float, tilt: Float = 0, size: Float = 1) -> simd_float4x4 {
    let ct: Float = cos(turn), st: Float = sin(turn)
    let cr: Float = cos(tilt) * size, sr: Float = sin(tilt) * size
    let a = SIMD4<Float>(ct * cr, sr, -(st * cr), 0)
    let b = SIMD4<Float>(-(ct * sr), cr, st * sr, 0)
    let c = SIMD4<Float>(st * size, 0, ct * size, 0)
    let d = SIMD4<Float>(position, 1)
    return simd_float4x4(columns: (a, b, c, d))
}

// MARK: - 畫一格

final class TankRenderer {
    /// 背景又做好一樣東西，停住的畫面要補畫。在主執行緒發。
    static let didLoad = Notification.Name("org.domyweb.baicai.tank3d.didLoad")

    /// 畫面的顏色。
    struct Look: Equatable {
        var background: SIMD3<Float>
        var isDark: Bool
    }

    /// 這一格看得到的一缸。
    private struct Shown {
        let tank: TankModel
        let place: TankScene.Placement
        let model: simd_float4x4
        let distance: Float
    }

    /// setVertexBytes 一次最多 4096 位元組，96 位元組的一次最多放 40 個。
    private static let batchMost = 40

    private let gpu: TankGPU
    private let store = TankStore.shared
    /// 已經亮過相的缸。第一次要佈景和魚都好了才出現，之後缺一條魚就只缺那一條。
    private var revealed = Set<String>()

    init(gpu: TankGPU) {
        self.gpu = gpu
        store.start(gpu)
    }

    /// 畫一格。東西還沒準備好就只清成透明。
    func draw(_ scene: TankScene, look: Look, pixels: CGSize, pass: MTLRenderPassDescriptor, to drawable: MTLDrawable) {
        guard pixels.width > 0, pixels.height > 0,
              let buffer = gpu.queue.makeCommandBuffer(),
              let encoder = buffer.makeRenderCommandEncoder(descriptor: pass)
        else { return }
        let camera = TankCamera(pixels: pixels)
        let tanks: [Shown] = shownTanks(scene, eye: camera.eye)
        if let pipelines = store.pipelines, let shapes = store.shapes {
            var frame = TankFrameUniforms(
                viewProjection: camera.viewProjection,
                eye: SIMD4<Float>(camera.eye, Float(scene.time)),
                background: SIMD4<Float>(look.background, look.isDark ? 1 : 0)
            )
            let size: Int = MemoryLayout<TankFrameUniforms>.stride
            encoder.setVertexBytes(&frame, length: size, index: Slot.frame)
            encoder.setFragmentBytes(&frame, length: size, index: Slot.frame)
            // 從外面看逆時針是正面，跟 three.js 一樣。
            encoder.setFrontFacing(.counterClockwise)
            drawSolids(scene, tanks: tanks, encoder: encoder, pipelines: pipelines, shapes: shapes)
            encoder.setDepthStencilState(pipelines.clearDepth)
            for shown in tanks {
                drawClear(shown, camera: camera, encoder: encoder, pipelines: pipelines, shapes: shapes)
            }
        }
        encoder.endEncoding()
        buffer.present(drawable)
        buffer.commit()
    }

    // MARK: 哪些缸要畫

    /// 看得到、也準備好的缸，遠的在前面。
    private func shownTanks(_ scene: TankScene, eye: SIMD3<Float>) -> [Shown] {
        var list: [Shown] = []
        var hidden: [TankModel] = []
        for (index, tank) in scene.tanks.enumerated() {
            guard let place = scene.placement(of: index) else {
                hidden.append(tank)
                continue
            }
            list.append(Shown(
                tank: tank, place: place, model: placed(place.position, turn: place.turn),
                distance: simd_distance(eye, place.position)
            ))
        }
        // 先叫最前面那缸的模型，再叫兩旁的，最後是轉到後面的，轉過來時就已經好了。
        list.sort { $0.distance < $1.distance }
        let ready: [Shown] = list.filter { isReady($0.tank) }
        for tank in hidden { _ = isReady(tank) }
        return ready.reversed()
    }

    private func isReady(_ tank: TankModel) -> Bool {
        let code: String = gpu.sceneCode(tank.scene)
        var names: [String] = ["scene-" + code]
        names += (gpu.pack.weeds[code] ?? []).map(\.model)
        names += tank.fish.map { gpu.fishName($0.kind) }
        var isComplete = true
        for name in names where store.mesh(name, gpu: gpu) == nil { isComplete = false }
        if isComplete { revealed.insert(tank.id) }
        return revealed.contains(tank.id)
    }

    // MARK: 不透明的

    /// 同一種模型一次畫完，不管在哪一缸。
    private struct Batches {
        private(set) var names: [String] = []
        private(set) var items: [String: [TankVoxelInstance]] = [:]

        mutating func add(_ name: String, _ item: TankVoxelInstance) {
            if items[name] == nil { names.append(name) }
            items[name, default: []].append(item)
        }
    }

    private func drawSolids(
        _ scene: TankScene, tanks: [Shown], encoder: MTLRenderCommandEncoder,
        pipelines: TankPipelines, shapes: TankShapes
    ) {
        encoder.setRenderPipelineState(pipelines.voxel)
        encoder.setDepthStencilState(pipelines.solidDepth)
        encoder.setCullMode(.none)
        var batches = Batches()
        var bases: [TankVoxelInstance] = []
        // 近的先放，後面被擋住的就不用上色。
        for shown in tanks.reversed() {
            bases.append(TankVoxelInstance(
                model: shown.model,
                place: SIMD4<Float>(0, 0, 0, PartLook.dryLevel),
                motion: SIMD4<Float>(0, 0, 0, shown.place.dim)
            ))
            collect(shown, time: Float(scene.time), into: &batches)
        }
        for name in batches.names {
            guard let mesh = store.mesh(name, gpu: gpu), let items = batches.items[name] else { continue }
            draw(mesh, items: items, encoder: encoder)
        }
        draw(shapes.base, items: bases, encoder: encoder)
        drawSplash(scene, encoder: encoder, pipelines: pipelines, shapes: shapes)
    }

    /// 一缸裡的佈景、水草和魚。
    private func collect(_ shown: Shown, time: Float, into batches: inout Batches) {
        let level: Float = shown.tank.waterLevel
        let dim: Float = shown.place.dim
        let code: String = gpu.sceneCode(shown.tank.scene)
        batches.add("scene-" + code, TankVoxelInstance(
            model: shown.model, place: SIMD4<Float>(0, 0, 0, level), motion: SIMD4<Float>(0, 0, 0, dim)
        ))
        for weed in gpu.pack.weeds[code] ?? [] {
            batches.add(weed.model, TankVoxelInstance(
                model: shown.model * placed(weed.position, turn: 0),
                place: SIMD4<Float>(weed.position, level),
                motion: SIMD4<Float>(0, time * PartLook.weedRate + weed.position.x, PartLook.weedSway, dim)
            ))
        }
        for fish in shown.tank.fish where fish.phase != .waiting {
            // 游走的那條往背景色淡掉。
            let faded: Float = dim + (1 - dim) * fish.gone * 0.8
            batches.add(gpu.fishName(fish.kind), TankVoxelInstance(
                model: shown.model * placed(fish.position, turn: fish.yaw, tilt: fish.roll, size: fish.drawnSize),
                place: SIMD4<Float>(fish.position, level),
                motion: SIMD4<Float>(PartLook.fishWag, fish.tail, 0, faded)
            ))
        }
    }

    private func draw(_ mesh: TankMesh, items: [TankVoxelInstance], encoder: MTLRenderCommandEncoder) {
        encoder.setVertexBuffer(mesh.vertices, offset: 0, index: Slot.vertices)
        for start in stride(from: 0, to: items.count, by: Self.batchMost) {
            let part = Array(items[start..<min(start + Self.batchMost, items.count)])
            encoder.setVertexBytes(part, length: part.count * MemoryLayout<TankVoxelInstance>.stride, index: Slot.item)
            encoder.drawIndexedPrimitives(
                type: .triangle, indexCount: mesh.count, indexType: .uint32,
                indexBuffer: mesh.indices, indexBufferOffset: 0, instanceCount: part.count
            )
        }
    }

    private func drawSplash(
        _ scene: TankScene, encoder: MTLRenderCommandEncoder, pipelines: TankPipelines, shapes: TankShapes
    ) {
        guard !scene.drops.isEmpty else { return }
        // 最多 60 塊，一塊 16 位元組。
        let list: [SIMD4<Float>] = scene.drops.map { SIMD4<Float>($0.position, $0.size) }
        encoder.setRenderPipelineState(pipelines.splash)
        encoder.setVertexBuffer(shapes.splash.vertices, offset: 0, index: Slot.vertices)
        encoder.setVertexBytes(list, length: list.count * MemoryLayout<SIMD4<Float>>.stride, index: Slot.item)
        encoder.drawIndexedPrimitives(
            type: .triangle, indexCount: shapes.splash.count, indexType: .uint32,
            indexBuffer: shapes.splash.indices, indexBufferOffset: 0, instanceCount: list.count
        )
    }

    // MARK: 透明的

    private func drawClear(
        _ shown: Shown, camera: TankCamera, encoder: MTLRenderCommandEncoder,
        pipelines: TankPipelines, shapes: TankShapes
    ) {
        let tank: TankModel = shown.tank
        var water = TankWaterUniforms(
            model: shown.model,
            water: SIMD4<Float>(tank.waterLevel, tank.waterSlosh, tank.hit, shown.place.dim),
            extra: SIMD4<Float>(tank.hitSpot.x, tank.hitSpot.y, camera.pixelsPerUnit, tank.bubbleShift)
        )
        let size: Int = MemoryLayout<TankWaterUniforms>.stride
        encoder.setVertexBytes(&water, length: size, index: Slot.item)
        encoder.setFragmentBytes(&water, length: size, index: Slot.item)

        encoder.setCullMode(.none)
        draw(shapes.shadow, with: pipelines.shadow, encoder: encoder)
        encoder.setCullMode(.front)
        draw(shapes.water, with: pipelines.waterBack, encoder: encoder)

        encoder.setCullMode(.none)
        encoder.setRenderPipelineState(pipelines.bubble)
        encoder.setVertexBuffer(shapes.bubbles, offset: 0, index: Slot.vertices)
        encoder.drawPrimitives(type: .point, vertexStart: 0, vertexCount: PartLook.bubbleCount)

        encoder.setCullMode(.back)
        draw(shapes.water, with: pipelines.waterFront, encoder: encoder)
        draw(shapes.glass, with: pipelines.glass, encoder: encoder)
    }

    private func draw(_ mesh: TankMesh, with pipeline: MTLRenderPipelineState, encoder: MTLRenderCommandEncoder) {
        encoder.setRenderPipelineState(pipeline)
        encoder.setVertexBuffer(mesh.vertices, offset: 0, index: Slot.vertices)
        encoder.drawIndexedPrimitives(
            type: .triangle, indexCount: mesh.count, indexType: .uint32,
            indexBuffer: mesh.indices, indexBufferOffset: 0
        )
    }
}
