import Foundation

/// 館有多亮：欠款還了幾期，對到畫面的明暗和顏色。剛接手最暗，每還一期亮一階，還完就是原本的樣子。
/// 只是算數字，怎麼乘上去在 MuseumShaders.metal 的 aged。
public struct Museum3DGlow: Equatable, Sendable {
    /// 剛接手時畫面剩幾成亮（在 sRGB 上乘，跟試玩版一樣）。晚上本來就暗，不能壓那麼多。
    public static let dimmest: Float = 0.55
    public static let nightDimmest: Float = 0.74
    /// 剛接手時顏色剩幾成，其他的退成灰。
    public static let palest: Float = 0.5
    /// 壞掉的缸自己再乘多少（線性的顏色）。晚上少壓一點，才看得到那裡有個缸。
    public static let dull: Float = 0.45
    public static let nightDull: Float = 0.7
    /// 還一期，幾秒亮到下一階。
    public static let taking: Float = 0.8

    /// 還了幾成：0 是一期都沒還，1 是還完。補間的時候在兩階中間。
    public var share: Float

    public init(share: Float) {
        self.share = min(1, max(0, share))
    }

    /// 還了 paid 期（一共 count 期）的樣子。沒有欠款（count 是 0）就是全亮。
    public init(paid: Int, count: Int) {
        self.init(share: count > 0 ? Float(min(count, max(0, paid))) / Float(count) : 1)
    }

    /// 還完的樣子，畫出來跟沒有這回事一樣。
    public static let bright = Museum3DGlow(share: 1)

    /// 畫面乘多少亮度，1 是原本。
    public func light(isNight: Bool) -> Float {
        let low = isNight ? Self.nightDimmest : Self.dimmest
        return low + (1 - low) * share
    }

    /// 顏色剩幾成，1 是原本。
    public var color: Float { Self.palest + (1 - Self.palest) * share }

    /// 壞掉的缸乘的顏色。破舊多少（0…1）乘多少，修到一半的在中間。
    public static func tint(worn: Float, isNight: Bool) -> Float {
        let low = isNight ? nightDull : dull
        return 1 - (1 - low) * min(1, max(0, worn))
    }

    /// 從一階亮到另一階。
    public struct Fade: Equatable, Sendable {
        var from: Float = 1
        var to: Float = 1
        var age = Museum3DGlow.taking

        public init() {}

        /// 現在的樣子。
        public var glow: Museum3DGlow {
            // 到了就剛好是那一階，不留小數的誤差。
            guard !isDone else { return Museum3DGlow(share: to) }
            return Museum3DGlow(share: from + (to - from) * museum3DSmooth(age / Museum3DGlow.taking))
        }

        public var isDone: Bool { age >= Museum3DGlow.taking }

        /// 要變成 want。moves 是 false 就直接到；一樣的不重來。
        public mutating func head(to want: Museum3DGlow, moves: Bool) {
            guard want.share != to || !moves else { return }
            from = moves ? glow.share : want.share
            to = want.share
            age = moves ? 0 : Museum3DGlow.taking
        }

        public mutating func step(_ dt: Float) {
            age = min(Museum3DGlow.taking, age + max(0, dt))
        }

        public mutating func settle() {
            age = Museum3DGlow.taking
        }
    }
}
