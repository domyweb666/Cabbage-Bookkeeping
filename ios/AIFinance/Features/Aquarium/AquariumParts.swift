import FinanceCore
import SwiftUI

// 水族館頁的零件：要用珍珠打開的缸的說明和按鈕、一排孵出來的魚、次要按鈕的樣子。
// 地圖上的缸、礁石、入口在 AquariumMapParts.swift（2026-12-22 從卡片清單改成地圖，舊的三張卡拿掉了）。

/// 要用珍珠打開的缸現在是哪一種樣子。
enum SpecialTankStage: Equatable {
    /// 還沒有東西可以放（沒有固定支出、沒有在存錢）。
    case unavailable
    /// 可以開。short 是珍珠還差幾顆，0 就能按。
    case closed(short: Int)
    case open

    init(_ tank: SpecialTank, state: AquariumState, available: Bool) {
        switch AquariumRules.openProblem(tank, state: state, available: available) {
        case .alreadyOpen: self = .open
        case .unavailable: self = .unavailable
        case .notEnoughPearls(let short): self = .closed(short: short)
        case nil: self = .closed(short: 0)
        }
    }
}

/// 還沒打開時的內容：一句說明，能開的話一顆「用 30 顆珍珠打開」，珍珠不夠就不能按、寫還差幾顆。
struct TankOpener: View {
    let tank: SpecialTank
    let stage: SpecialTankStage
    let noteColor: Color
    let onOpen: () -> Void

    var body: some View {
        switch stage {
        case .unavailable:
            note(Words.Aquarium.unavailable(tank))
        case .closed(let short):
            VStack(alignment: .leading, spacing: Gap.item) {
                note(Words.Aquarium.closedNote(tank))
                Button(action: onOpen) {
                    TankOpenLabel(title: Words.Aquarium.open(AquariumParams.standard.tankCost))
                }
                .buttonStyle(.press)
                .disabled(short > 0)
                .accessibilityIdentifier("aquariumOpen_\(tank.rawValue)")
                if short > 0 {
                    note(Words.Aquarium.pearlsShort(short))
                        .accessibilityIdentifier("aquariumShort_\(tank.rawValue)")
                }
            }
        case .open:
            EmptyView()
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(Typo.subheadline.font.monospacedDigit())
            .foregroundStyle(noteColor)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// 「用 30 顆珍珠打開」的樣子：淡梅紫的一塊，不能按的時候變灰。白卡片和深海卡上都用這個。
private struct TankOpenLabel: View {
    @Environment(\.isEnabled) private var isEnabled

    let title: String

    var body: some View {
        Text(title)
            .font(Typo.subheadline.font.weight(.semibold).monospacedDigit())
            .foregroundStyle(isEnabled ? Theme.accentStrong : Theme.secondaryText)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, Gap.cardPad)
            .padding(.vertical, Gap.item)
            .frame(minHeight: Metric.touch)
            .background(
                isEnabled ? Theme.accentSoft : Theme.disabled,
                in: RoundedRectangle(cornerRadius: Theme.keyRadius, style: .continuous)
            )
            .contentShape(Rectangle())
    }
}

/// 卡片上一排孵出來的魚。一條都沒有就不佔位置。
struct ResidentRow: View {
    let residents: [Fish]

    var body: some View {
        if !residents.isEmpty {
            HStack(spacing: Gap.item) {
                ForEach(residents) { fish in
                    FishArt(fish: fish, size: Theme.Part.tankResident)
                        .accessibilityHidden(true)
                }
            }
        }
    }
}

/// 主要按鈕旁邊那顆次要的（調缸、先不要）：白底、一圈細線，跟主要按鈕一樣高。不能按的時候變灰。
struct AquariumSideLabel: View {
    @Environment(\.isEnabled) private var isEnabled

    let title: String

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: Theme.Part.reconcileButtonRadius, style: .circular)
    }

    var body: some View {
        Text(title)
            .font(Typo.headline.font)
            .foregroundStyle(isEnabled ? Theme.primaryText : Theme.secondaryText)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, Gap.cardPad)
            .padding(.vertical, Gap.item)
            .frame(maxWidth: .infinity, minHeight: Metric.button)
            .background(isEnabled ? Theme.card : Theme.disabled, in: shape)
            .overlay { shape.strokeBorder(Theme.separator, lineWidth: Metric.hairline) }
            .contentShape(Rectangle())
    }
}

/// 第三段的卡片放這裡：上個月的月結、這個月的訪客。地圖頁把它排在海的最下面。
/// 外面不要用條件包住：月結完卡片會不見，包住的話正在看結果的月結視窗會跟著被收掉。
struct AquariumExtras: View {
    var body: some View {
        AquariumMonthCards()
    }
}
