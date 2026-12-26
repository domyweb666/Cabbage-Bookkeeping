import CoreGraphics
import FinanceCore
import Foundation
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

    private var target: SIMD3<Float> { SIMD3(x, 0.9, z) - Self.up * lift }

    /// 整個館剛好放進標題和下面卡片中間。
    static func home(hall: Int, size: CGSize, top: CGFloat, bottom: CGFloat) -> MuseumCamera {
        let zoom = Float(max(1, min(size.width / 16.4, (size.height - top - bottom) / 12.5)))
        return MuseumCamera(
            x: -0.65, z: -Float(hall) * hallDepth - 0.1, zoom: zoom, lift: Float(bottom - top) / 2 / zoom
        )
    }

    /// 畫面跟著手指走這麼多點，看的地方（x、z）要移多少。
    func shift(_ dx: CGFloat, _ dy: CGFloat) -> SIMD2<Float> {
        let a = Float(dx) / zoom / Float(2).squareRoot()
        let b = Float(dy) / zoom / Self.toward.y / Float(2).squareRoot()
        return SIMD2<Float>(-a - b, a - b)
    }

    /// 手指拖多少點。拖到範圍外面會變重。
    mutating func pan(_ dx: CGFloat, _ dy: CGFloat, in room: MuseumCameraRoom) {
        pull(by: shift(dx, dy), in: room)
    }

    /// 兩指張開或合起來幾倍，兩指中間那一點不動。放太大、縮太小會變重。
    mutating func pinch(_ scale: Float, around point: CGPoint, size: CGSize, in room: MuseumCameraRoom) {
        guard scale > 0 else { return }
        let next = exp(MuseumCameraRoom.pull(
            log(zoom), by: log(scale), in: log(room.zoom.lowerBound)...log(room.zoom.upperBound),
            give: MuseumCameraRoom.zoomGive
        ))
        let moved = rezoom(to: next, around: point, size: size)
        pull(by: moved, in: room)
    }

    /// 只換倍率。要讓畫面上那一點不動，x、z 還得移多少，回給外面自己加。
    mutating func rezoom(to next: Float, around point: CGPoint, size: CGSize) -> SIMD2<Float> {
        let rest = CGFloat(1 - next / zoom)
        zoom = next
        return shift((point.x - size.width / 2) * rest, (point.y - size.height / 2) * rest)
    }

    private mutating func pull(by moved: SIMD2<Float>, in room: MuseumCameraRoom) {
        x = MuseumCameraRoom.pull(x, by: moved.x, in: room.x, give: MuseumCameraRoom.give)
        z = MuseumCameraRoom.pull(z, by: moved.y, in: room.z, give: MuseumCameraRoom.give)
    }

    /// 直接回到範圍裡，不彈。
    mutating func settle(in room: MuseumCameraRoom, around point: CGPoint, size: CGSize) {
        let moved = rezoom(to: MuseumCameraRoom.clamp(zoom, room.zoom), around: point, size: size)
        x = MuseumCameraRoom.clamp(x + moved.x, room.x)
        z = MuseumCameraRoom.clamp(z + moved.y, room.z)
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

// MARK: - 可以看的範圍

/// 鏡頭最遠到哪、最大最小幾倍。
struct MuseumCameraRoom {
    /// 最多幾館。
    private static let mostHalls = 5
    private static let mostZoom: Float = 150
    /// 最小可以縮到整個館剛好放得下的幾成。
    private static let leastShare: Float = 0.62
    /// 拖到範圍外面，最多再出去多遠（場景的單位）。
    static let give: Float = 5
    /// 縮放過頭最多再過去多少，取 log 之後的值，0.4 大約是一倍半。
    static let zoomGive: Float = 0.4
    /// 剛出範圍時，手指走一點、畫面走這麼多。數字照系統捲動的回彈。
    private static let stiff: Float = 0.55

    let x: ClosedRange<Float>
    let z: ClosedRange<Float>
    let zoom: ClosedRange<Float>

    /// 拖得到下一個還沒開的工地。
    init(fit: Float, halls: Int) {
        let last = Float(min(Self.mostHalls - 1, max(1, halls)))
        let least = fit * Self.leastShare
        x = -8...11
        z = (-last * MuseumCamera.hallDepth - 5)...6
        zoom = least...max(least, Self.mostZoom)
    }

    static func clamp(_ value: Float, _ range: ClosedRange<Float>) -> Float {
        min(range.upperBound, max(range.lowerBound, value))
    }

    /// 手指再推 step：範圍裡一比一，出去越遠越重，拉回來走原路。
    static func pull(_ now: Float, by step: Float, in range: ClosedRange<Float>, give: Float) -> Float {
        let edge = clamp(now, range)
        // 先換回手指真正拖到哪裡，加上這一步，再換成變重之後的位置。
        let out = min(abs(now - edge), give * 0.98)
        let loose = give / stiff * out / (give - out)
        let free = (now < edge ? edge - loose : edge + loose) + step
        let wall = clamp(free, range)
        let over = abs(free - wall) * stiff / give
        let tight = give * over / (over + 1)
        return free < wall ? wall - tight : wall + tight
    }
}

// MARK: - 自己動的那一段

extension Motion {
    /// 館的鏡頭滑到定位有多緊，由 hallGlide 的秒數算：不彈，差不多那麼久到。
    static let cameraGlideRate = Float(2 * Double.pi / hallGlide)
    /// 放手後每秒慢多少，越大越快停。
    static let cameraDrag: Float = 5
    /// 從範圍外面彈回來有多緊。
    static let cameraBackRate: Float = 16
    /// 放手時手指每秒不到這麼多點就不滑；最快當成這麼多。
    static let cameraFlingLeast: CGFloat = 60
    static let cameraFlingMost: CGFloat = 3000
    /// 停了這麼久（秒）才放手，就不滑出去。剛縮放完也是。
    static let cameraFlingWait: Double = 0.09
    static let cameraPinchWait: Double = 0.15
}

/// 要鏡頭自己滑過去的地方。每次都是新的 id，去同一個地方也算新的一趟。
struct MuseumCameraTrip: Equatable {
    let id = UUID()
    let goal: MuseumCamera
}

/// 鏡頭自己動：滑到定位，或放手之後滑一小段、彈回範圍裡。只算數字，由畫布每畫一格叫一次 step。
/// 位置每次從現在的鏡頭接，速度留在這裡，所以半路換地方也接得順。
struct MuseumCameraMotion {
    private enum Way {
        case head(MuseumCamera)
        /// 倍率彈回來時，畫面上哪一點不動。
        case coast(around: CGPoint)
    }

    /// 差這麼少就算到了：x、z、倍率、lift。
    private static let near = SIMD4<Float>(0.004, 0.004, 0.03, 0.004)
    private static let slow = near * 20
    /// 滑到每秒不到幾點就停。
    private static let stillPoints: Float = 6

    private var way: Way?
    /// 每秒走多少，順序跟 MuseumCamera.numbers 一樣。
    private var speed = SIMD4<Float>.zero

    var isRunning: Bool { way != nil }

    var isCoasting: Bool {
        if case .coast = way { return true }
        return false
    }

    mutating func head(to goal: MuseumCamera) { way = .head(goal) }

    /// 放手。speed 是看的地方（x、z）每秒走多少。
    mutating func coast(_ speed: SIMD2<Float>, around point: CGPoint) {
        self.speed = SIMD4<Float>(speed.x, speed.y, 0, 0)
        way = .coast(around: point)
    }

    mutating func stop() {
        way = nil
        speed = .zero
    }

    /// 過 dt 秒，回傳新的鏡頭。
    mutating func step(
        _ camera: MuseumCamera, _ dt: Float, size: CGSize, in room: MuseumCameraRoom
    ) -> MuseumCamera {
        guard let way else { return camera }
        switch way {
        case .head(let goal): return glide(camera, dt, to: goal)
        case .coast(let point): return slide(camera, dt, around: point, size: size, in: room)
        }
    }

    private mutating func glide(_ camera: MuseumCamera, _ dt: Float, to goal: MuseumCamera) -> MuseumCamera {
        var now = camera.numbers
        let end = goal.numbers
        var isThere = true
        for axis in 0..<4 {
            now[axis] = spring(now[axis], to: end[axis], axis, rate: Motion.cameraGlideRate, dt)
            if !isNear(now[axis], end[axis], axis) { isThere = false }
        }
        guard isThere else { return MuseumCamera(numbers: now) }
        stop()
        return goal
    }

    private mutating func slide(
        _ camera: MuseumCamera, _ dt: Float, around point: CGPoint, size: CGSize, in room: MuseumCameraRoom
    ) -> MuseumCamera {
        var now = camera
        let zoom = roll(camera.zoom, 2, in: room.zoom, dt)
        if zoom != camera.zoom {
            let moved = now.rezoom(to: zoom, around: point, size: size)
            now.x += moved.x
            now.z += moved.y
        }
        now.x = roll(now.x, 0, in: room.x, dt)
        now.z = roll(now.z, 1, in: room.z, dt)
        let fastest = max(abs(speed.x), abs(speed.y)) * now.zoom
        if fastest < Self.stillPoints, room.x.contains(now.x), room.z.contains(now.z), room.zoom.contains(now.zoom) {
            stop()
        }
        return now
    }

    /// 範圍裡慢慢停；出了範圍就彈回邊上。
    private mutating func roll(_ value: Float, _ axis: Int, in range: ClosedRange<Float>, _ dt: Float) -> Float {
        let edge = MuseumCameraRoom.clamp(value, range)
        guard value == edge else {
            let next = spring(value, to: edge, axis, rate: Motion.cameraBackRate, dt)
            guard isNear(next, edge, axis) else { return next }
            speed[axis] = 0
            return edge
        }
        let next = value + speed[axis] * dt
        speed[axis] *= exp(-dt * Motion.cameraDrag)
        return next
    }

    /// 不會來回晃的彈簧，速度接著用。
    private mutating func spring(_ value: Float, to goal: Float, _ axis: Int, rate: Float, _ dt: Float) -> Float {
        let away = value - goal
        let push = speed[axis] + rate * away
        let fade = exp(-rate * dt)
        speed[axis] = (speed[axis] - rate * push * dt) * fade
        return goal + (away + push * dt) * fade
    }

    private func isNear(_ value: Float, _ goal: Float, _ axis: Int) -> Bool {
        abs(value - goal) < Self.near[axis] && abs(speed[axis]) < Self.slow[axis]
    }
}

private extension MuseumCamera {
    var numbers: SIMD4<Float> { SIMD4<Float>(x, z, zoom, lift) }

    init(numbers: SIMD4<Float>) { self.init(x: numbers.x, z: numbers.y, zoom: numbers.z, lift: numbers.w) }
}
