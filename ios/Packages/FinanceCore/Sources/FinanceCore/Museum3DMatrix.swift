import Foundation

/// 4×4 的位置矩陣，四直行。simd 只有蘋果的機器有，這裡要在 Linux 也能測，所以自己寫。
public struct Museum3DMatrix: Equatable, Sendable {
    public var x: SIMD4<Float>
    public var y: SIMD4<Float>
    public var z: SIMD4<Float>
    public var w: SIMD4<Float>

    public init(x: SIMD4<Float>, y: SIMD4<Float>, z: SIMD4<Float>, w: SIMD4<Float>) {
        self.x = x
        self.y = y
        self.z = z
        self.w = w
    }

    /// 16 個數，一直行一直行放。
    init?(_ list: [Float]) {
        guard list.count == 16 else { return nil }
        x = SIMD4(list[0], list[1], list[2], list[3])
        y = SIMD4(list[4], list[5], list[6], list[7])
        z = SIMD4(list[8], list[9], list[10], list[11])
        w = SIMD4(list[12], list[13], list[14], list[15])
    }

    public static let identity = grow(SIMD3(1, 1, 1))

    public static func grow(_ s: SIMD3<Float>) -> Museum3DMatrix {
        Museum3DMatrix(
            x: SIMD4(s.x, 0, 0, 0), y: SIMD4(0, s.y, 0, 0), z: SIMD4(0, 0, s.z, 0), w: SIMD4(0, 0, 0, 1)
        )
    }

    public static func move(_ p: SIMD3<Float>) -> Museum3DMatrix {
        var made = identity
        made.w = SIMD4(p.x, p.y, p.z, 1)
        return made
    }

    public static func turn(x angle: Float) -> Museum3DMatrix {
        let c = cos(angle), s = sin(angle)
        return Museum3DMatrix(
            x: SIMD4(1, 0, 0, 0), y: SIMD4(0, c, s, 0), z: SIMD4(0, -s, c, 0), w: SIMD4(0, 0, 0, 1)
        )
    }

    public static func turn(y angle: Float) -> Museum3DMatrix {
        let c = cos(angle), s = sin(angle)
        return Museum3DMatrix(
            x: SIMD4(c, 0, -s, 0), y: SIMD4(0, 1, 0, 0), z: SIMD4(s, 0, c, 0), w: SIMD4(0, 0, 0, 1)
        )
    }

    public static func turn(z angle: Float) -> Museum3DMatrix {
        let c = cos(angle), s = sin(angle)
        return Museum3DMatrix(
            x: SIMD4(c, s, 0, 0), y: SIMD4(-s, c, 0, 0), z: SIMD4(0, 0, 1, 0), w: SIMD4(0, 0, 0, 1)
        )
    }

    public static func * (a: Museum3DMatrix, v: SIMD4<Float>) -> SIMD4<Float> {
        let one: SIMD4<Float> = a.x * v.x + a.y * v.y
        let two: SIMD4<Float> = a.z * v.z + a.w * v.w
        return one + two
    }

    public static func * (a: Museum3DMatrix, b: Museum3DMatrix) -> Museum3DMatrix {
        Museum3DMatrix(x: a * b.x, y: a * b.y, z: a * b.z, w: a * b.w)
    }

    /// 先做 next 再做自己。一串接下去寫，編譯器才不用在一堆乘號裡面挑。
    public func then(_ next: Museum3DMatrix) -> Museum3DMatrix { self * next }

    /// 最多放大幾倍。
    public var most: Float {
        func long(_ v: SIMD4<Float>) -> Float { (v.x * v.x + v.y * v.y + v.z * v.z).squareRoot() }
        return max(long(x), long(y), long(z))
    }
}

/// 要畫的一樣東西，位置都算好了。
public struct Museum3DItem: Sendable {
    public var part: Museum3DModel.Part
    public var place: Museum3DMatrix
    /// 左右翻過來的，正反面也跟著反。
    public var isFlipped = false
    /// 魚四組位移各用多少。
    public var wave = SIMD4<Float>(0, 0, 0, 0)
    /// 換色的魚：鰭、鰭尖。背和肚子放在 part 的 a、b。
    public var fin = SIMD4<Float>(0, 0, 0, 0)
    public var tip = SIMD4<Float>(0, 0, 0, 0)
    /// 人的六塊骨頭從第幾個開始。不是人是 -1。
    public var bones = -1
    /// 缸和缸裡的東西（造景、魚）。魚缸主題只換這些，館的其他地方不動。
    public var inTank = false
    /// 高過這裡（世界座標）的先不畫：注水時造景跟著水面露出來。nil 是整個都畫。
    public var cut: Float?
    /// 多破舊，0…1。壞掉的缸是 1，修到一半的在中間，其他都是 0。框和缸底照這個變灰，玻璃照這個畫裂痕。
    public var worn: Float = 0

    init(_ part: Museum3DModel.Part, at place: Museum3DMatrix) {
        self.part = part
        self.place = place * part.place
    }
}

/// 自己的骰子：同一個起點丟出來永遠一樣，停住的畫面才會每次一樣。
struct Museum3DDice {
    private var seed: UInt64

    init(_ seed: Int) {
        self.seed = UInt64(truncatingIfNeeded: seed) &* 0x9e37_79b9_7f4a_7c15 | 1
    }

    /// 0…1
    mutating func roll() -> Float {
        seed ^= seed >> 12
        seed ^= seed << 25
        seed ^= seed >> 27
        return Float((seed &* 0x2545_f491_4f6c_dd1d) >> 40) / Float(1 << 24)
    }

    /// low 比 high 大就只給 low。
    mutating func roll(_ low: Float, _ high: Float) -> Float { low + roll() * max(0, high - low) }
}

/// 轉角差多少，-π…π。
func museum3DTurn(from now: Float, to want: Float) -> Float {
    (want - now).remainder(dividingBy: 2 * Float.pi)
}

/// 0 到 1，頭尾都慢。超出去的當 0 或 1。
func museum3DSmooth(_ k: Float) -> Float {
    let k = min(1, max(0, k))
    return k * k * (3 - 2 * k)
}

/// 一個缸位的位置和大小（世界座標）。還沒修的是一個壞掉的小缸，一樣點得到。
public struct Museum3DSpot: Equatable, Sendable {
    public let x: Float
    public let z: Float
    public let w: Float
    public let d: Float
    public let h: Float
    public let hasTank: Bool
    /// 靠牆那排。
    public let isBack: Bool
}

/// 館的尺寸和缸位。數字照草稿 world.js 的 HW、HD、STAFF、SX、SZ、SIZE、slot。
public enum Museum3DPlan {
    public static let hallDepth: Float = 11.4
    static let hallWidth: Float = 15.4
    static let staffWidth: Float = 4.2
    static let perHall = 6
    static let mostHalls = 5
    static let sizes = [SIMD3<Float>(3.3, 1.75, 2.3), SIMD3<Float>(3.75, 1.95, 2.6), SIMD3<Float>(4.2, 2.15, 2.9)]

    static func z(ofHall hall: Int) -> Float { -Float(hall) * hallDepth }

    static func level(_ tank: MuseumTank?) -> Int { min(sizes.count - 1, max(0, tank?.level ?? 0)) }

    static func isBack(_ site: Int) -> Bool { site % perHall < 3 }

    public static func spot(_ site: Int, tank: MuseumTank?) -> Museum3DSpot {
        let column = site % perHall
        let size = sizes[level(tank)]
        return Museum3DSpot(
            x: Float((column < 3 ? column : 5 - column) - 1) * 4.75 - 0.75,
            z: z(ofHall: site / perHall) + (column < 3 ? -3.75 : 3.75),
            w: size.x, d: size.z, h: size.y, hasTank: tank != nil, isBack: column < 3
        )
    }

    public static func spots(_ state: MuseumState) -> [Museum3DSpot] {
        state.sites.enumerated().map { spot($0.offset, tank: $0.element) }
    }

    /// 從 start 往 way 看過去，最先碰到哪個缸位。都沒有是 nil。
    public static func hit(from start: SIMD3<Float>, toward way: SIMD3<Float>, spots: [Museum3DSpot]) -> Int? {
        var best: Int?
        var least = Float.infinity
        for (site, spot) in spots.enumerated() {
            let low = SIMD3<Float>(spot.x - spot.w / 2, 0, spot.z - spot.d / 2)
            let high = SIMD3<Float>(spot.x + spot.w / 2, spot.h, spot.z + spot.d / 2)
            var enter: Float = 0
            var leave = Float.infinity
            for axis in 0..<3 {
                if abs(way[axis]) < 1e-6 {
                    if start[axis] < low[axis] || start[axis] > high[axis] { leave = -1 }
                    continue
                }
                let one = (low[axis] - start[axis]) / way[axis]
                let two = (high[axis] - start[axis]) / way[axis]
                enter = max(enter, min(one, two))
                leave = min(leave, max(one, two))
            }
            if enter <= leave, enter < least {
                least = enter
                best = site
            }
        }
        return best
    }
}
