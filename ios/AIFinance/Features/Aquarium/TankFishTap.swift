import FinanceCore
import SwiftUI

// 缸內頁點魚（多米 2026-12-22）：點到哪一條、轉一圈、點得到的範圍、給讀螢幕的清單。
// 只有缸內頁會用；地圖上的缸整座是一顆按鈕，不點魚。

extension Theme.Part {
    /// 資訊卡上放魚的那一格。住下來的魚一格 32 顆像素，畫 2 倍。
    static let tankCardArt: CGFloat = 64
    /// 資訊卡上的記帳小魚。一格 16 顆像素，畫 3 倍。
    static let tankCardSmallFish: CGFloat = 48
    /// 缸下面留給資訊卡的高。還沒點魚時也留著，點了缸才不會跳一下。
    /// 沒有備註的卡：上下留白 32、魚名 22、分類日期 18、多大 18、金額 22、三個間隔 12，共 124。
    static let tankCardMin: CGFloat = 128
}

extension Motion {
    /// 點到的魚轉一圈，多久換一格。
    static let spinTick: TimeInterval = 0.04
    /// 轉完一圈要多久。
    static var spinSeconds: Double { spinTick * Double(Theme.Part.pixelTurns) }
}

/// 點到缸裡的哪一條。
enum TankFishTap: Hashable {
    /// 第幾條記帳小魚（就是清單上的第幾筆）。
    case entry(Int)
    /// 住下來的魚（Fish.id）。
    case resident(String)

    /// 畫面測試找魚用。
    var identifier: String {
        switch self {
        case .entry(let index): return "tankFish_\(index)"
        case .resident(let id): return "tankResident_\(id)"
        }
    }

    /// 給讀螢幕的清單上那一列。
    var rowIdentifier: String {
        switch self {
        case .entry(let index): return "tankFishRow_\(index)"
        case .resident(let id): return "tankResidentRow_\(id)"
        }
    }
}

/// 哪一條魚從什麼時候開始轉。
struct TankSpin: Equatable {
    let fish: TankFishTap
    let start: Date

    /// 這一條魚這一刻朝哪一格。不是在轉的那一條、或轉完了，就是原本那一格。
    func turn(from base: Int, for target: TankFishTap, at clock: Date?) -> Int {
        guard fish == target, let clock else { return base }
        let step: Int = Int(clock.timeIntervalSince(start) / Motion.spinTick)
        guard step >= 0, step < Theme.Part.pixelTurns else { return base }
        return (base + step) % Theme.Part.pixelTurns
    }
}

/// 一條魚點得到的範圍。魚很小，範圍補到 size 見方；放在 offset 和 position 前面，範圍會跟著魚游。
/// action 是 nil（地圖上的缸、調缸）就什麼都不加。
/// 讀螢幕開著時魚不給念，改念 TankFishList 那份不會動的清單。
struct TankFishTouch: ViewModifier {
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    let fish: TankFishTap
    let label: String
    let size: CGFloat
    let action: ((TankFishTap) -> Void)?

    func body(content: Content) -> some View {
        if let action {
            content
                .frame(width: size, height: size)
                .contentShape(Rectangle())
                .onTapGesture { action(fish) }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(label)
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier(fish.identifier)
                .accessibilityHidden(voiceOver)
        } else {
            content
        }
    }
}

/// 整座缸給讀螢幕念什麼。平常整座缸一個元素；缸內頁（isOpen）裡面的魚各自是元素，缸自己不念。
struct TankSpeech: ViewModifier {
    let status: TankStatus
    let isOpen: Bool

    func body(content: Content) -> some View {
        if isOpen {
            content
                .accessibilityElement(children: .contain)
        } else {
            content
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Words.Aquarium.tankSpoken(status))
        }
    }
}

/// 給讀螢幕的清單上的一列。
struct TankFishRow: Identifiable {
    let fish: TankFishTap
    let label: String

    var id: TankFishTap { fish }
}

/// 給讀螢幕的清單：一筆一個元素，由上到下排在缸上面，不會動。看不到、手指也點不到（點的是底下的魚）。
struct TankFishList: View {
    let rows: [TankFishRow]
    let onPick: (TankFishTap) -> Void

    var body: some View {
        VStack(spacing: 0) {
            ForEach(rows) { row in
                Color.clear
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(row.label)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { onPick(row.fish) }
                    .accessibilityIdentifier(row.fish.rowIdentifier)
            }
        }
        .allowsHitTesting(false)
    }
}
