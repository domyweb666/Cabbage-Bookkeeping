import FinanceCore
import SwiftUI

// 今天卡裡的每一塊：今天的材料三格、客人、對帳和月結、下一個目標、第一步。

extension Theme.Part {
    /// 材料三格的一格最窄多寬，裡面的材料圖示多大。
    static let todaySlot: CGFloat = 48
    static let todaySlotIcon: CGFloat = 22
    /// 還沒拿到的虛線框。
    static let todaySlotDash = StrokeStyle(lineWidth: 1.5, dash: [4, 3])
}

/// 今天卡有多擠。放不下就換下一種，再放不下才用捲的。
enum MuseumTodayDensity {
    /// 全部都在。
    case full
    /// 拿掉門票那一列（張數已經寫在按鈕上）和小標，對帳、月結擠成一排。
    case compact
    /// 再拿掉客人的小字、目標只剩一句。
    case tight

    var rowHeight: CGFloat { self == .full ? Metric.field : Metric.touch }
}

// MARK: - 今天的材料

/// 「今天」、三格、右邊的「今天沒花錢」。
struct MuseumTodayHead: View {
    @Environment(\.dynamicTypeSize) private var typeSize

    let state: MuseumState
    let today: String
    let gains: [MuseumGain]
    let noSpend: MuseumNoSpend
    let onNoSpend: () -> Void

    private var credited: Int {
        guard let current = state.today, current.day == today else { return 0 }
        return current.credited
    }

    /// 按過「今天沒花錢」。之後又記了帳，今天也不會再發材料，三格不能變回還沒拿。
    private var tookNoSpend: Bool {
        guard let current = state.today, current.day == today else { return false }
        return current.noSpend
    }

    /// 字放到無障礙大小，三格一律換到第二排。
    var body: some View {
        if typeSize.isAccessibilitySize {
            twoRows
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Gap.group) {
                    title
                    slots(fills: false)
                    Spacer(minLength: 0)
                    noSpendView
                }
                twoRows
            }
        }
    }

    private var twoRows: some View {
        VStack(alignment: .leading, spacing: Gap.tight) {
            HStack(spacing: Gap.group) {
                title
                Spacer(minLength: 0)
                noSpendView
            }
            slots(fills: true)
        }
    }

    private var title: some View {
        Text(Words.MuseumToday.title)
            .font(Typo.title3.font)
            .foregroundStyle(Theme.primaryText)
            .lineLimit(1)
            .fixedSize()
            .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder
    private func slots(fills: Bool) -> some View {
        if tookNoSpend {
            noSpendSlot
        } else {
            HStack(spacing: Gap.item) {
                ForEach(0..<MuseumParams.standard.perEntry.count, id: \.self) { index in
                    slot(index, fills: fills)
                }
            }
        }
    }

    private func slot(_ index: Int, fills: Bool) -> some View {
        let count = MuseumParams.standard.perEntry[index]
        let isTaken = index < credited
        // 記過又刪掉的那一格不知道是哪一種，只亮數字。
        let gain = isTaken && gains.indices.contains(index) ? gains[index] : nil
        return HStack(spacing: Gap.tight) {
            if let gain { MuseumMaterialIcon(gain.kind, size: Theme.Part.todaySlotIcon) }
            number(count, isTaken: isTaken)
        }
        .padding(.horizontal, Gap.item)
        .frame(minWidth: Theme.Part.todaySlot, maxWidth: fills ? .infinity : nil, minHeight: Metric.buttonCompact)
        .background { MuseumTodaySlotFrame(isTaken: isTaken) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            isTaken
                ? Words.MuseumToday.slotTaken(index + 1, count, gain) : Words.MuseumToday.slotWaiting(index + 1, count)
        )
        .accessibilityIdentifier("museum-today-\(index)")
    }

    /// 按過「今天沒花錢」：三格換成一格自選材料。
    private var noSpendSlot: some View {
        HStack(spacing: Gap.tight) {
            MuseumMaterialIcon(nil, size: Theme.Part.todaySlotIcon)
            number(MuseumParams.standard.noSpend, isTaken: true)
            Text(Words.MuseumToday.taken)
                .font(Typo.footnote.font)
                .foregroundStyle(Theme.secondaryText)
                .lineLimit(1)
                .fixedSize()
        }
        .padding(.horizontal, Gap.item)
        .frame(minHeight: Metric.buttonCompact)
        .background { MuseumTodaySlotFrame(isTaken: true) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Words.MuseumToday.noSpendTaken(MuseumParams.standard.noSpend))
        .accessibilityIdentifier("museum-no-spend-done")
    }

    private func number(_ count: Int, isTaken: Bool) -> some View {
        Text(String(count))
            .font(Typo.subheadline.font.weight(.semibold).monospacedDigit())
            .foregroundStyle(isTaken ? Theme.primaryText : Theme.secondaryText)
            .lineLimit(1)
            .fixedSize()
    }

    /// 今天還沒記過帳才能按；按過了留一行淡的字；記過帳就不出現。
    @ViewBuilder private var noSpendView: some View {
        switch noSpend {
        case .hidden:
            EmptyView()
        case .ask:
            Button(action: onNoSpend) {
                Text(Words.MuseumHome.noSpend)
                    .font(Typo.subheadline.font.weight(.semibold))
                    .foregroundStyle(Theme.accent)
                    .frame(minHeight: Metric.touch)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .accessibilityLabel(Words.MuseumToday.noSpendSpoken(MuseumParams.standard.noSpend))
            .accessibilityIdentifier("museum-no-spend")
        case .done:
            // 左邊那一格已經念過了。
            Text(Words.MuseumHome.noSpend)
                .font(Typo.footnote.font)
                .foregroundStyle(Theme.secondaryText)
                .accessibilityHidden(true)
        }
    }
}

/// 一格的底：拿到了是淡底，還沒拿是虛線框。
private struct MuseumTodaySlotFrame: View {
    let isTaken: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.badgeRadius, style: .continuous)
        if isTaken {
            shape.fill(Theme.hallSoft)
        } else {
            shape.strokeBorder(Theme.disabledText, style: Theme.Part.todaySlotDash)
        }
    }
}

// MARK: - 一列一列

/// 圖示和一行字。門票可以收、今天記過了都用這個。
struct MuseumTodayLine: View {
    /// nil 是門票的圖。
    var symbol: String?
    let text: String
    let height: CGFloat
    let id: String

    var body: some View {
        HStack(spacing: Gap.group) {
            if let symbol {
                Image(systemName: symbol)
                    .font(Typo.body.font.weight(.semibold))
                    .foregroundStyle(Theme.accent)
                    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                    .frame(width: Theme.Part.hallIcon)
            } else {
                MuseumTicketIcon(size: Theme.Part.hallIcon)
            }
            Text(text)
                .font(Typo.subheadline.font.monospacedDigit())
                .foregroundStyle(Theme.primaryText)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minHeight: height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
        .accessibilityIdentifier(id)
    }
}

/// 今天的客人想看什麼。招牌沒對上而且館裡有對得上的缸，右邊才有「換招牌」。
struct MuseumTodayGuest: View {
    let guest: MuseumGuest
    let hits: Bool
    let hasWanted: Bool
    let note: String
    let density: MuseumTodayDensity
    let onStar: () -> Void

    var body: some View {
        MuseumSplit {
            HStack(spacing: Gap.group) {
                Image(systemName: "person.2")
                    .font(Typo.body.font)
                    .foregroundStyle(Theme.accent)
                    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                    .frame(width: Theme.Part.hallIcon)
                    .accessibilityHidden(true)
                words
            }
        } trailing: {
            if hits {
                MuseumTag(Words.MuseumHall.starRight, .good)
            } else if hasWanted {
                Button(action: onStar) { MuseumSoftLabel(title: Words.MuseumHall.changeStar) }
                    .buttonStyle(.press)
                    .accessibilityIdentifier("museum-star")
            }
        }
        .frame(minHeight: density.rowHeight)
        .padding(.vertical, density == .full ? Gap.tight : 0)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 0) {
            if density == .full {
                Text(Words.MuseumStar.today)
                    .font(Typo.caption.font)
                    .foregroundStyle(Theme.secondaryText)
            }
            Text(Words.MuseumStar.guest(guest))
                .font(Typo.subheadline.font.weight(.semibold).monospacedDigit())
                .foregroundStyle(Theme.primaryText)
            if density != .tight {
                Text(note)
                    .font(Typo.footnote.font.monospacedDigit())
                    .foregroundStyle(hits ? Theme.income : Theme.secondaryText)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("museum-guest")
    }
}

/// 這週對帳、月結：沒做才有這一列，點了打開那個視窗。兩件都有、位置又不夠時擠成一排。
struct MuseumTodayTasks: View {
    let isReconcileDue: Bool
    /// 可以月結的那個月（yyyy-MM）。
    let month: String?
    let density: MuseumTodayDensity
    let onReconcile: () -> Void
    let onMonth: (String) -> Void

    private var params: MuseumParams { .standard }

    var body: some View {
        if isReconcileDue, let month, density != .full {
            HStack(spacing: Gap.item) {
                chip(
                    Words.MuseumToday.reconcileShort(params.reconcile),
                    spoken: Words.MuseumToday.reconcile(params.reconcile), id: "museum-reconcile", action: onReconcile
                )
                chip(
                    Words.MuseumToday.monthCloseShort(params.monthClose),
                    spoken: Words.MuseumToday.monthClose(month, params.monthClose), id: "museum-month",
                    action: { onMonth(month) }
                )
            }
            .padding(.vertical, Gap.tight)
        } else {
            if isReconcileDue {
                row(Words.MuseumToday.reconcile(params.reconcile), id: "museum-reconcile", action: onReconcile)
            }
            if isReconcileDue, month != nil { RowDivider() }
            if let month {
                row(Words.MuseumToday.monthClose(month, params.monthClose), id: "museum-month") { onMonth(month) }
            }
        }
    }

    private func row(_ text: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: Gap.group) {
                MuseumMaterialIcon(nil, size: Theme.Part.hallIcon)
                Text(text)
                    .font(Typo.subheadline.font.monospacedDigit())
                    .foregroundStyle(Theme.primaryText)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(Typo.footnote.font.weight(.semibold))
                    .foregroundStyle(Theme.accent)
            }
            .frame(minHeight: density.rowHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityLabel(text)
        .accessibilityIdentifier(id)
    }

    private func chip(_ text: String, spoken: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: Gap.tight) {
                MuseumMaterialIcon(nil, size: Theme.Part.todaySlotIcon)
                Text(text)
                    .font(Typo.subheadline.font.weight(.semibold).monospacedDigit())
                    .foregroundStyle(Theme.accent)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, Gap.item)
            .frame(maxWidth: .infinity, minHeight: Metric.touch)
            .background(Theme.hallSoft, in: .rect(cornerRadius: Metric.touch / 2, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityLabel(spoken)
        .accessibilityIdentifier(id)
    }
}

// MARK: - 下一個目標

/// 淡底的一塊：還差什麼、怎麼拿。
struct MuseumTodayGoal: View {
    let title: String
    let how: String?
    let density: MuseumTodayDensity

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(Typo.subheadline.font.weight(.semibold).monospacedDigit())
                .foregroundStyle(Theme.primaryText)
            if density != .tight, let how {
                Text(how)
                    .font(Typo.subheadline.font.monospacedDigit())
                    .foregroundStyle(Theme.primaryText)
            }
        }
        .modifier(MuseumTodayGoalBox(isTight: density == .tight))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("museum-today-goal")
    }
}

/// 第一次打開，一筆都還沒記：只講第一步。
struct MuseumTodayFirstStep: View {
    let state: MuseumState
    let kind: MuseumKind
    let price: MuseumPrice
    let short: Int
    let how: String?
    let density: MuseumTodayDensity

    private var tickets: Int { state.tickets + state.due }

    var body: some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            Text(Words.MuseumToday.firstStep(kind))
                .font(Typo.headline.font)
                .foregroundStyle(Theme.primaryText)
            Text(Words.MuseumToday.firstStepNeeds(price, kind, short: short) + (how ?? ""))
                .font(Typo.subheadline.font.monospacedDigit())
                .foregroundStyle(Theme.primaryText)
            if density == .full {
                MuseumFlow(spacing: Gap.item) {
                    chip(
                        Words.Museum.material(kind) + " "
                            + Words.MuseumHall.progress(state.mats[kind], price.materials)
                    ) { MuseumMaterialIcon(kind, size: Theme.Part.todaySlotIcon) }
                    chip(
                        tickets >= price.tickets
                            ? Words.MuseumToday.ticketsEnough
                            : Words.MuseumHall.ticket + " " + Words.MuseumHall.progress(tickets, price.tickets)
                    ) { MuseumTicketIcon(size: Theme.Part.todaySlotIcon) }
                }
                .accessibilityHidden(true)
            }
        }
        .modifier(MuseumTodayGoalBox(isTight: false))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("museum-today-first")
    }

    private func chip<Icon: View>(_ text: String, @ViewBuilder icon: () -> Icon) -> some View {
        HStack(spacing: Gap.tight) {
            icon()
            Text(text)
                .font(Typo.subheadline.font.weight(.medium).monospacedDigit())
                .foregroundStyle(Theme.primaryText)
        }
        .padding(.horizontal, Gap.group)
        .frame(minHeight: Metric.buttonCompact)
        .background(Theme.card, in: .capsule)
    }
}

private struct MuseumTodayGoalBox: ViewModifier {
    let isTight: Bool

    func body(content: Content) -> some View {
        content
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Gap.group)
            .padding(.vertical, isTight ? Gap.item : Gap.group)
            .background(Theme.hallSoft, in: .rect(cornerRadius: Theme.badgeRadius, style: .continuous))
    }
}
