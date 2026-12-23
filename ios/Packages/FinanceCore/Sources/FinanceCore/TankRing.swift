import Foundation

// 主畫面 3D 魚缸的算法：轉盤、彈簧、水位。數字照 design/aquarium/home-3d/tank.js。

/// 彈簧一次最多算多久。掉格的時候 dt 會很大，拆成小步才不會炸開，也不會變慢動作。
private enum SpringClock {
    static let longest = 1.0 / 60
    /// 再久也早就停了，不用真的算完。
    static let limit = 12.0

    /// 每小步多長、要走幾步。dt 不合理就是 0 步。
    static func split(_ dt: Double) -> (step: Double, count: Int) {
        guard dt.isFinite, dt > 0 else { return (0, 0) }
        let total = min(dt, limit)
        let count = max(1, Int((total / longest).rounded(.up)))
        return (total / Double(count), count)
    }
}

/// 會自己停的彈簧。水位 14／3.4、晃動 42／2.2。
public struct TankSpring: Sendable {
    public var value: Double
    public var target: Double
    public var velocity: Double
    private let stiffness: Double
    private let damping: Double

    public init(value: Double, stiffness: Double, damping: Double) {
        self.value = value
        target = value
        velocity = 0
        self.stiffness = stiffness
        self.damping = damping
    }

    public mutating func step(_ dt: Double) {
        let clock = SpringClock.split(dt)
        for _ in 0..<clock.count {
            if isSettled { return }
            let push = (target - value) * stiffness - velocity * damping
            velocity += push * clock.step
            value += velocity * clock.step
            if abs(target - value) < 0.001, abs(velocity) < 0.01 {
                value = target
                velocity = 0
            }
        }
    }

    public var isSettled: Bool { value == target && velocity == 0 }
}

/// 轉盤的算法。position 是現在轉到第幾缸（可以是小數）。
/// 四缸以上頭尾相接；一到三缸不繞圈，拖過頭有阻力、放手彈回。
public struct TankRing: Sendable {
    /// 有幾缸。改了會留在原本那一缸；那一缸不在了就停在最後一缸。
    public var count: Int {
        didSet {
            if count < 0 { count = 0 }
            countChanged(from: oldValue)
        }
    }

    /// 停下來的時候一定在 0..<count。轉動中繞圈的話可以暫時超出去，畫面請用 angle(of:)。
    public private(set) var position: Double = 0

    /// 要停在哪一格。繞圈時不折回 0..<count，才知道往哪邊轉。永遠是整數。
    private var goal: Double = 0
    private var velocity: Double = 0
    /// 正在拖：開始拖的時候在哪一格、手拖到哪裡（還沒算阻力）。
    private var grab: (start: Double, raw: Double)?

    private static let stiffness = 70.0
    private static let damping = 13.0
    /// 放手的速度往前看多久，決定要不要換缸（秒）。
    private static let glance = 0.1
    /// 拖過頭最多露出多少缸。
    private static let slack = 0.4

    public init(count: Int) {
        self.count = max(0, count)
    }

    private var loops: Bool { count >= 4 }
    private var last: Double { Double(max(0, count - 1)) }

    /// 停下來會是第幾缸，0..<count。拖動中還是拖之前的那一缸，放手才換。
    public var target: Int { Self.index(of: goal, count: count) }

    public var isSettled: Bool { grab == nil && position == goal && velocity == 0 }

    /// 拖動，1 是一缸。正的往後面那一缸轉（手指往左）。
    public mutating func drag(by cards: Double) {
        guard cards.isFinite, count > 0 else { return }
        var now = grab ?? (start: nearestStop(position), raw: unstretched(position))
        now.raw += cards
        grab = now
        velocity = 0
        position = stretched(now.raw)
    }

    /// 放手，每秒幾缸，方向跟 drag 一樣。從開始拖的那一缸算，一次最多換一缸。
    public mutating func release(velocity speed: Double) {
        guard let from = grab?.start else { return }
        grab = nil
        velocity = 0
        let ahead = position + (speed.isFinite ? speed * Self.glance : 0)
        let stop = nearestStop(ahead)
        goal = nearestStop(min(from + 1, max(from - 1, stop)))
        if position == goal { settle() }
    }

    /// 走近的那一邊；兩邊一樣遠就往後轉。
    public mutating func go(to index: Int) {
        guard index >= 0, index < count else { return }
        grab = nil
        goal = Double(index)
        if loops {
            let turns = ((position - goal) / Double(count) + 0.5).rounded(.down)
            goal += turns * Double(count)
        }
    }

    public mutating func step(_ dt: Double) {
        let clock = SpringClock.split(dt)
        for _ in 0..<clock.count {
            if grab != nil || isSettled { return }
            let push = (goal - position) * Self.stiffness - velocity * Self.damping
            velocity += push * clock.step
            position += velocity * clock.step
            if abs(goal - position) < 0.001, abs(velocity) < 0.01 {
                settle()
            }
        }
    }

    /// 弧度，0 在正前面，一缸 90 度，後面的缸在右手邊（正的）。
    /// 隔兩缸以上的都停在正後面（±180 度），不會繞回前面疊在一起。
    public func angle(of index: Int) -> Double {
        guard count > 0 else { return 0 }
        var away = Double(index) - position
        if loops { away = away.remainder(dividingBy: Double(count)) }
        return min(2, max(-2, away)) * Double.pi / 2
    }

    // MARK: - 小算式

    /// 停好，順便折回 0..<count，轉再多圈數字也不會越來越大。
    private mutating func settle() {
        goal = Double(target)
        position = goal
        velocity = 0
    }

    private static func index(of stop: Double, count: Int) -> Int {
        guard count > 0 else { return 0 }
        let rest = stop.truncatingRemainder(dividingBy: Double(count))
        return Int(rest < 0 ? rest + Double(count) : rest)
    }

    /// 最近的一格。不繞圈的不超出頭尾。
    private func nearestStop(_ place: Double) -> Double {
        let stop = place.rounded()
        return loops ? stop : min(last, max(0, stop))
    }

    /// 手拖到的地方 → 畫面上的位置。超出頭尾的部分越拖越重，最多 slack。
    private func stretched(_ raw: Double) -> Double {
        if loops { return raw }
        let edge = min(last, max(0, raw))
        let over = abs(raw - edge)
        let shown = Self.slack * over / (over + Self.slack * 2)
        return raw < edge ? edge - shown : edge + shown
    }

    /// stretched 倒過來算。彈回到一半又抓住時，畫面才不會跳。
    private func unstretched(_ place: Double) -> Double {
        if loops { return place }
        let edge = min(last, max(0, place))
        let shown = min(abs(place - edge), Self.slack * 0.99)
        let over = Self.slack * 2 * shown / (Self.slack - shown)
        return place < edge ? edge - over : edge + over
    }

    private mutating func countChanged(from old: Int) {
        guard count != old else { return }
        let before = Self.index(of: goal, count: old)
        let kept = min(before, max(0, count - 1))
        // 還是同一缸就把轉到一半的那一段接著轉完
        let rest = kept == before && grab == nil ? position - goal : 0
        if rest == 0 { velocity = 0 }
        grab = nil
        goal = Double(kept)
        position = goal + rest
    }
}

public enum TankWater {
    /// 水面在缸高的幾成：0.29 + 0.60 × 剩下的比例，夾在 0…100。
    public static func level(percent: Int) -> Double {
        0.29 + 0.60 * Double(min(100, max(0, percent))) / 100
    }
}
