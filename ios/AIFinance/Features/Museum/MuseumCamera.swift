import CoreGraphics
import FinanceCore
import simd

/// 斜俯視的鏡頭，沒有遠近。數字照草稿 world.js 的 place、home、fit。
struct MuseumCamera: Equatable {
    /// 看哪裡、一單位幾點、畫面往下讓多少。
    var x: Float = 0
    var z: Float = 0
    var zoom: Float = 24
    var lift: Float = 0

    static let toward = simd_normalize(SIMD3<Float>(1, 1.12, 1))
    static let right = simd_normalize(SIMD3<Float>(1, 0, -1))
    static let up = simd_normalize(simd_cross(toward, right))
    /// 一個館有多深。
    static let hallDepth = Museum3DPlan.hallDepth
    /// 最多幾館。
    private static let mostHalls = 5

    private var target: SIMD3<Float> { SIMD3(x, 0.9, z) - Self.up * lift }

    /// 整個館剛好放進標題和下面卡片中間。
    static func home(hall: Int, size: CGSize, top: CGFloat, bottom: CGFloat) -> MuseumCamera {
        let zoom = Float(max(1, min(size.width / 16.4, (size.height - top - bottom) / 12.5)))
        return MuseumCamera(
            x: -0.65, z: -Float(hall) * hallDepth - 0.1, zoom: zoom, lift: Float(bottom - top) / 2 / zoom
        )
    }

    /// 主畫面的卡片：館占滿整張，標籤在別的地方。
    static func card(hall: Int, size: CGSize) -> MuseumCamera {
        MuseumCamera(x: -2.1, z: -Float(hall) * hallDepth - 2.2, zoom: Float(max(1, size.width / 13.5)), lift: 0)
    }

    /// 手指拖多少點。拖得到下一個還沒開的工地。
    mutating func pan(_ dx: CGFloat, _ dy: CGFloat, halls: Int) {
        let a = Float(dx) / zoom / Float(2).squareRoot()
        let b = Float(dy) / zoom / Self.toward.y / Float(2).squareRoot()
        x = min(11, max(-8, x - a - b))
        let last = Float(min(Self.mostHalls - 1, max(1, halls)))
        z = min(6, max(-last * Self.hallDepth - 5, z - b + a))
    }

    /// 場景裡的一點在畫面上哪裡。
    func place(_ point: SIMD3<Float>, in size: CGSize) -> CGPoint {
        let from = point - target
        return CGPoint(
            x: size.width / 2 + CGFloat(simd_dot(from, Self.right) * zoom),
            y: size.height / 2 - CGFloat(simd_dot(from, Self.up) * zoom)
        )
    }

    /// 手指碰到的地方，從鏡頭往場景裡看的那條線從哪裡開始。方向是 -toward。
    func start(of point: CGPoint, in size: CGSize) -> SIMD3<Float> {
        let right = Float(point.x - size.width / 2) / zoom
        let up = Float(size.height / 2 - point.y) / zoom
        return target + Self.right * right + Self.up * up + Self.toward * 60
    }

    func matrix(size: CGSize) -> simd_float4x4 {
        let half = SIMD2<Float>(Float(size.width), Float(size.height)) / 2 / zoom
        return Self.flat(
            eye: target + Self.toward * 60, back: Self.toward, right: Self.right, up: Self.up, half: half,
            near: 0.1, far: 140
        )
    }

    static let sun = simd_normalize(SIMD3<Float>(-7, 19, 6))

    /// 太陽那邊看過來，拍影子用。跟著看的地方走。
    var sunMatrix: simd_float4x4 {
        let right = simd_normalize(simd_cross(SIMD3<Float>(0, 1, 0), Self.sun))
        return Self.flat(
            eye: SIMD3(x - 7, 19, z + 6), back: Self.sun, right: right, up: simd_cross(Self.sun, right),
            half: SIMD2(15, 13), near: 1, far: 60
        )
    }

    /// 平行的鏡頭。Metal 的深度是 0…1。
    private static func flat(
        eye: SIMD3<Float>, back: SIMD3<Float>, right: SIMD3<Float>, up: SIMD3<Float>,
        half: SIMD2<Float>, near: Float, far: Float
    ) -> simd_float4x4 {
        let r = right / half.x
        let u = up / half.y
        let b = back / (near - far)
        let deep = -simd_dot(b, eye) + near / (near - far)
        return simd_float4x4(columns: (
            SIMD4<Float>(r.x, u.x, b.x, 0),
            SIMD4<Float>(r.y, u.y, b.y, 0),
            SIMD4<Float>(r.z, u.z, b.z, 0),
            SIMD4<Float>(-simd_dot(r, eye), -simd_dot(u, eye), deep, 1)
        ))
    }
}
