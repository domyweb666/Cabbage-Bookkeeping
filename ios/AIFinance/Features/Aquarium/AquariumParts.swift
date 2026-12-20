import FinanceCore
import SwiftUI

// 水族館頁的零件：一缸一張的卡、固定缸和儲蓄深海的卡、圖鑑和造景的入口、次要按鈕的樣子。

/// 日常缸的一張卡：缸、名字、花了多少和預算，好擠或滿出來時多一個小標、卡片多一圈淡橘。
/// 一個預算都沒訂的那一缸寫「訂了預算，缸裡才有水位」，這時整張能點，打開預算視窗。
struct TankCard: View {
    let status: TankStatus
    let residents: [Fish]
    let decor: [Decor]
    let onBudget: () -> Void

    private var identifier: String { "tank_\(status.category?.name ?? "month")" }

    var body: some View {
        if status.hasBudget {
            content
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Words.Aquarium.tankSpoken(status))
                .accessibilityIdentifier(identifier)
        } else {
            Button(action: onBudget) {
                content
                    .contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Words.Aquarium.tankSpoken(status))
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier(identifier)
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            TankView(status: status, residents: residents, decor: decor, animated: true)
                .frame(height: Theme.Part.tankHeight)
            VStack(alignment: .leading, spacing: Gap.tight) {
                title
                Text(status.hasBudget ? Words.Aquarium.tankFigure(status) : Words.Aquarium.noBudget)
                    .font(Typo.subheadline.font.monospacedDigit())
                    .foregroundStyle(Theme.secondaryText)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Gap.group)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .overlay { ring }
    }

    /// 名字和小標。分類名比較長、字放大時，小標換到下一行。
    private var title: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Gap.item) {
                name
                Spacer(minLength: 0)
                if status.level == .roomy {
                    // 沒有小標也留一樣的高，並排的兩張卡才會一樣高。
                    tagLabel(Words.Aquarium.crowded).hidden()
                } else {
                    tag
                }
            }
            VStack(alignment: .leading, spacing: Gap.tight) {
                name
                tag
            }
        }
    }

    private var name: some View {
        Text(Words.Aquarium.tankName(status))
            .font(Typo.headline.font)
            .foregroundStyle(Theme.primaryText)
    }

    @ViewBuilder private var tag: some View {
        if let text = Words.Aquarium.levelTag(status.level) {
            tagLabel(text)
        }
    }

    private func tagLabel(_ text: String) -> some View {
        Text(text)
            .font(Typo.caption.font)
            .foregroundStyle(Theme.crowdText)
            .lineLimit(1)
            .padding(.horizontal, Gap.item)
            .padding(.vertical, Gap.tight)
            .background(Theme.crowdSoft, in: Capsule())
    }

    @ViewBuilder private var ring: some View {
        if status.level != .roomy {
            RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                .strokeBorder(Theme.overBudget, lineWidth: Theme.Part.tankRing)
        }
    }
}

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
private struct TankOpener: View {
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
private struct ResidentRow: View {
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

/// 固定缸：沒有固定支出、還沒打開、打開了（幾項、叫什麼）。
struct FixedTankCard: View {
    @Environment(LedgerModel.self) private var model

    let onOpen: () -> Void

    var body: some View {
        let stage = SpecialTankStage(.fixed, state: model.aquarium, available: model.isTankAvailable(.fixed))
        VStack(alignment: .leading, spacing: Gap.item) {
            Text(Words.Aquarium.fixedTitle)
                .font(Typo.headline.font)
                .foregroundStyle(Theme.primaryText)
                .accessibilityAddTraits(.isHeader)
            if stage == .open {
                Text(list)
                    .font(Typo.subheadline.font)
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("aquariumFixedList")
                ResidentRow(residents: model.aquarium.swimming(in: .fixed))
            } else {
                TankOpener(tank: .fixed, stage: stage, noteColor: Theme.secondaryText, onOpen: onOpen)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("aquariumFixed")
    }

    private var list: String {
        let names = model.aquariumFixed.map { model.title(of: $0) }
        return names.isEmpty ? Words.Aquarium.fixedEmpty : Words.Aquarium.fixedList(names)
    }
}

/// 儲蓄深海：深色底。沒有在存錢、還沒打開、打開了（深度百分比和進度條）。
/// 深度照最後一次對帳那天為止的紀錄算，數字由 AquariumCenter 算好。
struct DeepTankCard: View {
    @Environment(LedgerModel.self) private var model

    /// 現在的深度，0 到 100。
    let depth: Int
    let onOpen: () -> Void

    private var isSaving: Bool { model.isTankAvailable(.deep) }

    var body: some View {
        let stage = SpecialTankStage(.deep, state: model.aquarium, available: isSaving)
        VStack(alignment: .leading, spacing: Gap.item) {
            Text(stage == .open && isSaving ? Words.Aquarium.depth(depth) : Words.Aquarium.deepTitle)
                .font(Typo.headline.font.monospacedDigit())
                .foregroundStyle(Theme.onDeepSea)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("aquariumDepth")
            if stage == .open {
                opened
            } else {
                TankOpener(tank: .deep, stage: stage, noteColor: Theme.onDeepSeaSoft, onOpen: onOpen)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Gap.cardPad)
        .background(Theme.deepSea, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("aquariumDeep")
    }

    @ViewBuilder private var opened: some View {
        if isSaving { DepthBar(percent: depth) }
        Text(isSaving ? Words.Aquarium.depthNote : Words.Aquarium.depthPaused(model.aquarium.deepest))
            .font(Typo.footnote.font.monospacedDigit())
            .foregroundStyle(Theme.onDeepSeaSoft)
            .fixedSize(horizontal: false, vertical: true)
        ResidentRow(residents: model.aquarium.swimming(in: .deep))
    }
}

/// 深度的進度條。系統的 ProgressView 在深色底上看不到還沒走到的那一段，所以自己畫。
private struct DepthBar: View {
    let percent: Int

    private var fraction: CGFloat { CGFloat(min(100, max(0, percent))) / 100 }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Theme.deepSeaTrack)
                Capsule()
                    .fill(Theme.deepSeaBar)
                    .frame(width: geo.size.width * fraction)
            }
        }
        .frame(height: Theme.Part.deepSeaBarHeight)
        .accessibilityHidden(true)
    }
}

/// 入口的一列：名字和箭頭。
struct AquariumEntryRow: View {
    let title: String
    let icon: String

    var body: some View {
        HStack(spacing: Gap.group) {
            Image(systemName: icon)
                .font(Typo.body.font)
                .foregroundStyle(Theme.accent)
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                .frame(width: Theme.Part.menuIcon)
                .accessibilityHidden(true)
            Text(title)
                .font(Typo.body.font)
                .foregroundStyle(Theme.primaryText)
            Spacer(minLength: Gap.item)
            Image(systemName: "chevron.right")
                .font(Typo.footnote.font.weight(.semibold))
                .foregroundStyle(Theme.tertiaryText)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, minHeight: Metric.row, alignment: .leading)
        .contentShape(Rectangle())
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

/// 第三段的卡片放這裡：上個月的月結、這個月的訪客。水族館頁已經把它排在兩張缸的卡下面、圖鑑入口上面。
/// 外面不要用條件包住：月結完卡片會不見，包住的話正在看結果的月結視窗會跟著被收掉。
struct AquariumExtras: View {
    var body: some View {
        AquariumMonthCards()
    }
}
