import FinanceCore
import SwiftUI

// 今天卡裡的每一塊：今天的材料三格、客人、對帳和月結、下一個目標、第一步，和做完一件時打的勾。

extension Theme.Part {
    /// 材料三格的一格最窄多寬，裡面的材料圖示多大。
    static let todaySlot: CGFloat = 48
    static let todaySlotIcon: CGFloat = 22
    /// 還沒拿到的虛線框。
    static let todaySlotDash = StrokeStyle(lineWidth: 1.5, dash: [4, 3])
    /// 目標打勾時，底下的字淡到多少。
    static let todayGoalFaded: Double = 0.35
}

extension Motion {
    /// 今天卡做完一件：勾彈出來，停一下，那一列再收走。減少動態時勾用淡入。
    static let todayCheck = Animation.bouncy(duration: 0.4)
    /// 勾從多小彈出來。
    static let todayCheckFrom: CGFloat = 0.3
    /// 從勾出來到換成新的樣子（秒）。
    static let todayCheckStay: Double = 0.8
    /// 主按鈕的字換好要多久，這段時間按的不算。比 Motion.change 長一點。
    static let todayButtonSwap: Double = 0.3
    /// 剛打開、剛換日的這幾秒，資料變了直接換，不演。
    static let todayOpening: Double = 0.5
}

// MARK: - 現在是什麼樣子、做完了什麼

/// 今天卡上面那幾列要畫的東西，同一刻的。拿前後兩份來比，就知道剛做完什麼。
struct MuseumTodayFacts: Equatable {
    let state: MuseumState
    let today: String
    let hasRecorded: Bool
    let hasMissed: Bool
    let collected: Int
    let gains: [MuseumGain]
    let noSpend: MuseumNoSpend
    let guest: MuseumGuest
    let isReconcileDue: Bool
    /// 可以月結的那個月（yyyy-MM）。
    let month: String?
    let goal: MuseumGoal
    let goalTitle: String
    let goalHow: String?
    let step: MuseumTodayStep
    /// 有表演池、今天開館了，而且今天是特展日。
    var isShowDay = false

    /// 今天才接手、只有留下來的那一缸、一筆都還沒記：只講第一步，客人和對帳先不提。
    var isFirstStep: Bool {
        guard case .build = goal, !goal.isReady else { return false }
        return state.openedOn == today && !hasRecorded && state.sites.compactMap { $0 }.count == 1
    }

    /// 今天已經發過幾格材料。
    var credited: Int {
        guard let current = state.today, current.day == today else { return 0 }
        return current.credited
    }
}

/// 剛做完的一件，那一列要打勾。
enum MuseumTodayDone: Hashable {
    /// 收過門票。
    case due
    /// 記了第幾筆，從 0 開始。
    case slot(Int)
    case noSpend
    case reconcile
    case month
    /// 下一個目標修好了、開好了。
    case goal

    static func between(_ before: MuseumTodayFacts, _ now: MuseumTodayFacts) -> Set<MuseumTodayDone> {
        var done: Set<MuseumTodayDone> = []
        if before.state.due > 0, now.state.due == 0 { done.insert(.due) }
        if before.credited < now.credited {
            for index in before.credited..<now.credited { done.insert(.slot(index)) }
        }
        if before.noSpend == .ask, now.noSpend == .done { done.insert(.noSpend) }
        if before.isReconcileDue, !now.isReconcileDue { done.insert(.reconcile) }
        if before.month != nil, before.month != now.month { done.insert(.month) }
        if before.goal.isReached(from: before.state, to: now.state) { done.insert(.goal) }
        return done
    }
}

extension MuseumGoal {
    /// 照著做完了：多修好一缸同一種的，或那一館開了。只是換成別的目標不算。
    func isReached(from before: MuseumState, to now: MuseumState) -> Bool {
        switch self {
        case let .build(kind, _, _, _):
            let old = before.sites.filter { $0?.kind == kind }.count
            return now.sites.filter { $0?.kind == kind }.count > old
        case let .openHall(hall, _, _):
            return now.halls > hall
        case .done:
            return false
        }
    }

    /// 還是同一個目標，兩邊都還差一些：只有數字不一樣。
    func isCloser(to next: MuseumGoal) -> Bool {
        guard !isReady, !next.isReady else { return false }
        switch (self, next) {
        case let (.build(kind, site, _, _), .build(nextKind, nextSite, _, _)):
            return kind == nextKind && site == nextSite
        case let (.openHall(hall, _, _), .openHall(nextHall, _, _)):
            return hall == nextHall
        default:
            return false
        }
    }
}

/// 打勾：原本的東西讓開，勾在同一個位置彈出來。位子不變，那一列不會變高變寬。
private struct MuseumTodayCheck: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isDone: Bool

    private var arrival: AnyTransition {
        reduceMotion ? .opacity : .scale(scale: Motion.todayCheckFrom).combined(with: .opacity)
    }

    func body(content: Content) -> some View {
        content
            .opacity(isDone ? 0 : 1)
            .overlay {
                if isDone {
                    MuseumTodayCheckMark().transition(arrival)
                }
            }
    }
}

private struct MuseumTodayCheckMark: View {
    var body: some View {
        Image(systemName: "checkmark")
            .font(Typo.body.font.weight(.bold))
            .foregroundStyle(Theme.accent)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .fixedSize()
            .accessibilityHidden(true)
    }
}

private extension View {
    func todayCheck(_ isDone: Bool) -> some View { modifier(MuseumTodayCheck(isDone: isDone)) }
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
    let done: Set<MuseumTodayDone>
    /// 今天是特展日：「今天」旁邊多一個小標。
    var isShowDay = false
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
                    heading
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
                heading
                Spacer(minLength: 0)
                noSpendView
            }
            slots(fills: true)
        }
    }

    /// 「今天」，特展日後面多一個小標。
    private var heading: some View {
        HStack(spacing: Gap.item) {
            title
            if isShowDay {
                MuseumTag(Words.Late.showDay, .good)
                    .lineLimit(1)
                    .fixedSize(horizontal: !typeSize.isAccessibilitySize, vertical: false)
                    .accessibilityIdentifier("museum-today-show")
            }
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
        let isDone = done.contains(.slot(index))
        // 記過又刪掉的那一格不知道是哪一種，只亮數字。
        let gain = isTaken && gains.indices.contains(index) ? gains[index] : nil
        return HStack(spacing: Gap.tight) {
            if let gain { MuseumMaterialIcon(gain.kind, size: Theme.Part.todaySlotIcon) }
            number(count, isTaken: isTaken)
        }
        .todayCheck(isDone)
        .padding(.horizontal, Gap.item)
        .frame(minWidth: Theme.Part.todaySlot, maxWidth: fills ? .infinity : nil, minHeight: Metric.buttonCompact)
        .background { MuseumTodaySlotFrame(isTaken: isTaken || isDone) }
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
                    .todayCheck(done.contains(.noSpend))
                    .frame(minHeight: Metric.touch)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .allowsHitTesting(!done.contains(.noSpend))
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
    var isDone = false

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
                    .todayCheck(isDone)
            }
            Text(text)
                .font(Typo.subheadline.font.monospacedDigit())
                .foregroundStyle(Theme.primaryText)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        // 兩三行的時候，字不要貼到上下的線。
        .padding(.vertical, Gap.tight)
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
    let done: Set<MuseumTodayDone>
    let onReconcile: () -> Void
    let onMonth: (String) -> Void

    private var params: MuseumParams { .standard }

    var body: some View {
        if isReconcileDue, let month, density != .full {
            HStack(spacing: Gap.item) {
                chip(
                    Words.MuseumToday.reconcileShort(params.reconcile),
                    spoken: Words.MuseumToday.reconcile(params.reconcile), id: "museum-reconcile",
                    isDone: done.contains(.reconcile), action: onReconcile
                )
                chip(
                    Words.MuseumToday.monthCloseShort(params.monthClose),
                    spoken: Words.MuseumToday.monthClose(month, params.monthClose), id: "museum-month",
                    isDone: done.contains(.month), action: { onMonth(month) }
                )
            }
            .padding(.vertical, Gap.tight)
        } else {
            if isReconcileDue {
                row(
                    Words.MuseumToday.reconcile(params.reconcile), id: "museum-reconcile",
                    isDone: done.contains(.reconcile), action: onReconcile
                )
            }
            if isReconcileDue, month != nil { RowDivider() }
            if let month {
                row(
                    Words.MuseumToday.monthClose(month, params.monthClose), id: "museum-month",
                    isDone: done.contains(.month), action: { onMonth(month) }
                )
            }
        }
    }

    private func row(_ text: String, id: String, isDone: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: Gap.group) {
                MuseumMaterialIcon(nil, size: Theme.Part.hallIcon)
                    .todayCheck(isDone)
                Text(text)
                    .font(Typo.subheadline.font.monospacedDigit())
                    .foregroundStyle(Theme.primaryText)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(Typo.footnote.font.weight(.semibold))
                    .foregroundStyle(Theme.accent)
                    .opacity(isDone ? 0 : 1)
            }
            .frame(minHeight: density.rowHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityLabel(text)
        .accessibilityIdentifier(id)
    }

    private func chip(
        _ text: String, spoken: String, id: String, isDone: Bool, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: Gap.tight) {
                MuseumMaterialIcon(nil, size: Theme.Part.todaySlotIcon)
                    .todayCheck(isDone)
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

/// 淡底的一塊：還差什麼、怎麼拿。同一個目標只是差的變少，數字用滾的；換了目標淡入淡出。
struct MuseumTodayGoal: View {
    let title: String
    let how: String?
    let density: MuseumTodayDensity
    var isDone = false
    var rolls = false

    private var change: ContentTransition { rolls ? .numericText(countsDown: true) : .opacity }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(Typo.subheadline.font.weight(.semibold).monospacedDigit())
                .foregroundStyle(Theme.primaryText)
                .contentTransition(change)
            if density != .tight, let how {
                Text(how)
                    .font(Typo.subheadline.font.monospacedDigit())
                    .foregroundStyle(Theme.primaryText)
                    .contentTransition(change)
            }
        }
        .opacity(isDone ? Theme.Part.todayGoalFaded : 1)
        // 字只是變淡，勾疊在上面，那一塊不會變高。
        .overlay { Color.clear.todayCheck(isDone) }
        .modifier(MuseumTodayGoalBox(isTight: density == .tight))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("museum-today-goal")
    }
}

/// 第一次打開，一筆都還沒記：只講第一步。
/// 剛接手時手上只有倉庫那箱自選材料：夠修一個缸就直接說夠，不叫人先去湊同一種。
struct MuseumTodayFirstStep: View {
    let state: MuseumState
    let kind: MuseumKind
    let price: MuseumPrice
    let short: Int
    let how: String?
    let density: MuseumTodayDensity
    /// 用自選材料補的話會怎麼扣。
    let fill: MuseumPayment

    private var tickets: Int { state.tickets + state.due }

    /// 自選材料補得起。
    private var fills: Bool { fill.short == 0 && fill.free > 0 }

    private var title: String { fills ? Words.MuseumToday.firstStepFree : Words.MuseumToday.firstStep(kind) }

    private var note: String {
        fills
            ? Words.MuseumToday.firstStepFreeNote(state.free)
            : Words.MuseumToday.firstStepNeeds(price, kind, short: short) + (how ?? "")
    }

    /// 材料那一格：補得起寫自選材料有幾份，不然寫同一種還差多少。
    private var materialText: String {
        fills
            ? Words.Museum.material(nil) + " " + Words.MuseumHall.progress(state.free, fill.free)
            : Words.Museum.material(kind) + " " + Words.MuseumHall.progress(state.mats[kind], price.materials)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            Text(title)
                .font(Typo.headline.font)
                .foregroundStyle(Theme.primaryText)
            Text(note)
                .font(Typo.subheadline.font.monospacedDigit())
                .foregroundStyle(Theme.primaryText)
            if density == .full {
                MuseumFlow(spacing: Gap.item) {
                    chip(materialText) { MuseumMaterialIcon(fills ? nil : kind, size: Theme.Part.todaySlotIcon) }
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
