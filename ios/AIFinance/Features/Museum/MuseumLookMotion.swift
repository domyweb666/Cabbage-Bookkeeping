import CoreGraphics
import FinanceCore
import Foundation
import simd

// 看魚頁的鏡頭：在哪裡、怎麼動、點到誰。不碰 Metal 和畫面。

/// 有遠近的鏡頭，加一個在地板下面、拍倒影的。
struct MuseumLookShot {
    static let floor: Float = -0.42
    /// 上下看得到多寬的一半：直的 38 度。
    static let spread: Float = tan(38 * Float.pi / 360)
    private static let mirrorSpread: Float = tan(38 * 1.25 * Float.pi / 360)

    let eye: SIMD3<Float>
    let target: SIMD3<Float>
    /// 左右轉到哪裡，光束和背後的光跟著轉。
    let az: Float
    /// 畫面往上讓多少，畫面高的幾分之幾。
    let lift: Float
    let aspect: Float

    var view: simd_float4x4 {
        Self.matrix(from: eye, to: target, spread: Self.spread, aspect: aspect, lift: lift, near: 0.1, far: 60)
    }

    var mirrorEye: SIMD3<Float> { SIMD3(eye.x, 2 * Self.floor - eye.y, eye.z) }
    var mirrorTarget: SIMD3<Float> { SIMD3(target.x, 2 * Self.floor - target.y, target.z) }

    var mirrorView: simd_float4x4 {
        Self.matrix(
            from: mirrorEye, to: mirrorTarget, spread: Self.mirrorSpread, aspect: aspect, lift: 0, near: 0.1, far: 60
        )
    }

    /// Metal 的深度是 0…1。
    static func matrix(
        from eye: SIMD3<Float>, to target: SIMD3<Float>, spread: Float, aspect: Float, lift: Float,
        near: Float, far: Float
    ) -> simd_float4x4 {
        let back = simd_normalize(eye - target)
        let right = simd_normalize(simd_cross(SIMD3<Float>(0, 1, 0), back))
        let up = simd_cross(back, right)
        let r = right / (spread * aspect)
        let u = up / spread - back * (2 * lift)
        let b = back * (far / (near - far))
        let deep = near * far / (near - far) - simd_dot(b, eye)
        return simd_float4x4(columns: (
            SIMD4<Float>(r.x, u.x, b.x, -back.x),
            SIMD4<Float>(r.y, u.y, b.y, -back.y),
            SIMD4<Float>(r.z, u.z, b.z, -back.z),
            SIMD4<Float>(-simd_dot(r, eye), -simd_dot(u, eye), deep, simd_dot(back, eye))
        ))
    }
}

// MARK: - 鏡頭怎麼動

/// look.js 的 at、want、frame、grab、drag、drop。
struct MuseumLookMotion {
    private static let homeTilt: Float = 0.12
    private static let homeTurn: Float = 0.34
    /// 背後有岩壁的缸最多繞到這個角度。
    private static let side: Float = 1.02

    /// 畫面的寬、高（點）。
    var width: Float = 1
    var height: Float = 1
    /// 缸的寬、高、深。
    var size = SIMD3<Float>(3.3, 1.75, 2.3)
    var isBack = false

    private(set) var isHeld = false
    private(set) var speed: Float = 0
    private var az = MuseumLookMotion.homeTurn
    private var tilt = MuseumLookMotion.homeTilt
    private var dist: Float = 7
    private var at = SIMD3<Float>(0, 0.9, 0)
    private var lift: Float = 0
    private var zoom: Float = 1
    private var idle: Float = 0
    private var sway: Float = 0

    private struct Goal {
        let at: SIMD3<Float>
        let dist: Float
        let lift: Float
    }

    private var aspect: Float { width / max(1, height) }
    private var limit: Float { isBack ? Self.side : .infinity }

    /// 走進來：從遠一點、側一點的地方滑到定位。
    mutating func enter(calm: Bool) {
        speed = 0
        sway = 0
        idle = 0
        zoom = 1
        isHeld = false
        az = Self.homeTurn
        tilt = Self.homeTilt
        let goal = want(nil, isPicked: false, calm: calm)
        at = goal.at
        dist = goal.dist
        lift = goal.lift
        guard !calm else { return }
        dist *= 1.3
        az = 0.62
        speed = -0.7
    }

    mutating func select(_ isPicked: Bool) {
        idle = 0
        if isPicked { zoom = 1 }
    }

    /// 過 dt 秒。calm 是停住的時候：直接到定位，不滑。
    mutating func step(_ dt: Float, fish: Museum3DTank.Seen?, isPicked: Bool, calm: Bool) {
        idle += dt
        if !isHeld { coast(dt, calm: calm) }
        // 幾秒沒碰，自己慢慢左右晃一點。
        if !calm, !isHeld, idle >= 3 {
            let drift: Float = sin((idle - 3) * 0.16) * 0.13
            sway += (drift - sway) * Self.ease(dt, 0.8)
        }
        let goal = want(fish, isPicked: isPicked, calm: calm)
        let k: Float = calm ? 1 : Self.ease(dt, isPicked ? 1.9 : 2.6)
        at += (goal.at - at) * k
        lift += (goal.lift - lift) * k
        dist += (goal.dist - dist) * k
        dist = max(dist, wall(at.x, at.z, az + sway) + 0.45)
    }

    /// 放手之後慢慢停，轉過頭會彈回來。
    private mutating func coast(_ dt: Float, calm: Bool) {
        guard !calm else {
            speed = 0
            az = min(limit, max(-limit, az))
            return
        }
        az += speed * dt
        speed *= exp(-dt * 2.6)
        let over = abs(az) - limit
        guard over > 0 else { return }
        speed *= exp(-dt * 12)
        let back = over * Self.ease(dt, 8)
        az += az < 0 ? back : -back
    }

    /// 過 dt 秒往目標走幾成。
    private static func ease(_ dt: Float, _ rate: Float) -> Float { 1 - exp(-dt * rate) }

    private func want(_ fish: Museum3DTank.Seen?, isPicked: Bool, calm: Bool) -> Goal {
        let fish = calm ? nil : fish
        let x = (fish?.at.x ?? 0) * 0.9, z = (fish?.at.z ?? 0) * 0.9
        let y: Float = fish.map { $0.at.y * 0.86 + size.y * 0.07 } ?? size.y * 0.49
        let far: Float = fish.map { seen(max(1.25, $0.reach * 4.4)) } ?? size.z / 2 + seen(size.x * 0.64)
        return Goal(
            at: SIMD3(x, y, z), dist: max(wall(x, z, az + sway) + 0.55, far * zoom), lift: isPicked ? 0.075 : 0.02
        )
    }

    /// 要看到這麼寬，得離多遠。
    private func seen(_ wide: Float) -> Float { wide / 2 / (MuseumLookShot.spread * min(aspect, 1.25)) }

    /// 從 (x, z) 沿著 az 走到玻璃有多遠：鏡頭不能進到水裡。
    private func wall(_ x: Float, _ z: Float, _ az: Float) -> Float {
        func out(_ p: Float, _ k: Float, _ half: Float) -> Float {
            abs(k) < 1e-4 ? 1e9 : (half - (k < 0 ? -p : p)) / abs(k)
        }
        return min(out(x, sin(az), size.x / 2), out(z, cos(az), size.z / 2))
    }

    // MARK: 手勢

    /// 手指一碰就先停下來。
    mutating func touch() {
        speed = 0
        idle = 0
    }

    mutating func grab() {
        touch()
        isHeld = true
        az += sway
        sway = 0
    }

    mutating func drag(_ dx: Float, _ dy: Float, _ dt: Float) {
        idle = 0
        // 已經轉到底還要再轉，就變重。
        let isPast = abs(az) > limit && az * dx < 0
        let pull: Float = isPast ? 0.575 : 2.3
        let turn = -dx / max(1, width) * pull
        az += turn
        tilt = min(0.5, max(0.02, tilt + dy / max(1, height) * 1.4))
        let now = turn / max(dt, 0.008)
        speed += (now - speed) * 0.4
    }

    mutating func drop(stopped: Bool) {
        isHeld = false
        speed = stopped ? 0 : min(4, max(-4, speed))
    }

    mutating func pinch(_ scale: Float) {
        guard scale > 0 else { return }
        idle = 0
        zoom = min(1.7, max(0.5, zoom / scale))
    }

    // MARK: 給人畫、算點到誰

    var shot: MuseumLookShot {
        let turn = az + sway, flat = cos(tilt) * dist
        let away = SIMD3<Float>(sin(turn) * flat, sin(tilt) * dist, cos(turn) * flat)
        return MuseumLookShot(eye: at + away, target: at, az: turn, lift: lift, aspect: aspect)
    }

    /// 點到哪條魚。魚小又會動，手指大，所以抓近一點就算。
    func pick(_ point: CGPoint, among fish: [Museum3DTank.Seen]) -> Int? {
        let shot = self.shot
        let view = shot.view
        var best: Int?
        var least = Float.infinity
        for one in fish {
            let p = view * SIMD4<Float>(one.at, 1)
            guard p.w > 0.1 else { continue }
            let x = (p.x / p.w + 1) * width / 2 - Float(point.x)
            let y = (1 - p.y / p.w) * height / 2 - Float(point.y)
            let far = simd_length(one.at - shot.eye)
            let points = height / 2 / (MuseumLookShot.spread * far)
            let reach = max(30, one.reach * points)
            let away = (x * x + y * y).squareRoot()
            let score = away / reach + far * 0.05
            if away < reach, score < least {
                least = score
                best = one.index
            }
        }
        return best
    }
}
