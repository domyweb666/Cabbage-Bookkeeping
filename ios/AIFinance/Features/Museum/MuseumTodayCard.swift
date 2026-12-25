import FinanceCore
import SwiftUI

/// 今天卡上按得到的事。都在 MuseumView 那邊做。
struct MuseumTodayActions {
    let star: () -> Void
    let collect: () -> Void
    let entry: () -> Void
    let goal: (MuseumGoal) -> Void
    let look: (Int) -> Void
    let reconcile: () -> Void
    let month: (String) -> Void
}

/// 館下面那張今天卡：今天的材料、門票、客人、這週對帳、月結、下一個目標、一顆主按鈕。
/// 每天 30 秒的事都在上面，做完的那一列就不出現。
/// 高度有上限（hallDockShare），放不下先收合次要的，再不行上面用捲的；主按鈕固定在下面，一定看得到。
struct MuseumTodayCard: View {
    @Environment(LedgerModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize

    let state: MuseumState
    /// 今天記過了（或按過「今天沒花錢」）。
    let hasRecorded: Bool
    /// 昨天沒記帳。
    let hasMissed: Bool
    /// 今天在這一頁收了幾張。
    let collected: Int
    let actions: MuseumTodayActions

    var body: some View {
        let goal = MuseumGoal.next(state)
        ViewThatFits(in: .vertical) {
            page(typeSize.isAccessibilitySize ? .compact : .full, goal)
            page(.compact, goal)
            page(.tight, goal)
            VStack(spacing: Gap.group) {
                ScrollView { rows(.compact, goal) }
                    .scrollBounceBehavior(.basedOnSize)
                mainButton(goal)
            }
            .padding(Gap.cardPad)
        }
        .modifier(MuseumDockShell())
    }

    private func page(_ density: MuseumTodayDensity, _ goal: MuseumGoal) -> some View {
        VStack(spacing: Gap.group) {
            rows(density, goal)
            mainButton(goal)
        }
        .padding(.horizontal, Gap.cardPad)
        .padding(.vertical, density == .tight ? Gap.group : Gap.cardPad)
    }

    // MARK: - 上面那幾列

    private func rows(_ density: MuseumTodayDensity, _ goal: MuseumGoal) -> some View {
        VStack(alignment: .leading, spacing: Gap.group) {
            VStack(alignment: .leading, spacing: 0) {
                MuseumTodayHead(
                    state: state, today: model.today, gains: model.museumTodayGains, noSpend: model.museumNoSpend,
                    onNoSpend: { model.takeNoSpendAndTell() }
                )
                .frame(minHeight: density.rowHeight)
                if state.due > 0, density == .full {
                    RowDivider()
                    MuseumTodayLine(
                        text: Words.MuseumHome.due(state.due), height: density.rowHeight, id: "museum-due"
                    )
                }
                if !isFirstStep(goal) { guestRow(density) }
                tasks(density, goal)
            }
            goalBox(density, goal)
        }
    }

    /// 記過了、招牌也不用換，客人那一列就換成「今天記過了」。
    @ViewBuilder
    private func guestRow(_ density: MuseumTodayDensity) -> some View {
        let guest = model.museumGuest
        let hits = MuseumIncome.starHits(guest, state: state)
        let hasWanted = state.sites.contains { tank in tank.map { MuseumIncome.wants(guest, tank: $0) } ?? false }
        RowDivider()
        if hasRecorded, hits || !hasWanted {
            MuseumTodayLine(
                symbol: "checkmark", text: tomorrow(guest, collected: collected), height: density.rowHeight,
                id: "museum-tomorrow"
            )
        } else {
            MuseumTodayGuest(
                guest: guest, hits: hits, hasWanted: hasWanted,
                note: guestNote(guest, hits: hits, hasWanted: hasWanted), density: density, onStar: actions.star
            )
        }
    }

    private func guestNote(_ guest: MuseumGuest, hits: Bool, hasWanted: Bool) -> String {
        if hasRecorded { return tomorrow(guest, collected: 0) }
        if hasMissed, state.due == 0 { return Words.MuseumHome.missed }
        if hits, let star = state.tank(at: state.star) {
            return Words.MuseumHall.bonus(star.kind, MuseumIncome.takings(state, guest: guest).bonus)
        }
        return hasWanted ? Words.MuseumHall.starWrong : Words.MuseumHall.noneYet
    }

    private func tomorrow(_ guest: MuseumGuest, collected: Int) -> String {
        Words.MuseumHall.tomorrow(
            collected: collected, hasRecorded: true, tickets: MuseumIncome.takings(state, guest: guest).total
        )
    }

    @ViewBuilder
    private func tasks(_ density: MuseumTodayDensity, _ goal: MuseumGoal) -> some View {
        let isReconcileDue = model.isMuseumReconcileDue && !isFirstStep(goal)
        let month = model.pendingMonthClose
        if isReconcileDue || month != nil {
            RowDivider()
            MuseumTodayTasks(
                isReconcileDue: isReconcileDue, month: month, density: density,
                onReconcile: actions.reconcile, onMonth: actions.month
            )
        }
    }

    // MARK: - 下一個目標

    /// 今天才開館、只有送的那一缸、一筆都還沒記：只講第一步，客人和對帳先不提。
    private func isFirstStep(_ goal: MuseumGoal) -> Bool {
        guard case .build = goal, !goal.isReady else { return false }
        return state.openedOn == model.today && !hasRecorded && state.sites.compactMap { $0 }.count == 1
    }

    @ViewBuilder
    private func goalBox(_ density: MuseumTodayDensity, _ goal: MuseumGoal) -> some View {
        let lines = model.museumGoalLines(goal, state)
        if isFirstStep(goal), case let .build(kind, site, short, _) = goal, short > 0,
           let price = MuseumRules.buildPrice(at: site, state: state) {
            MuseumTodayFirstStep(
                state: state, kind: kind, price: price, short: short, how: lines.how, density: density
            )
        } else {
            MuseumTodayGoal(title: lines.title, how: lines.how, density: density)
        }
    }

    // MARK: - 主按鈕

    /// 整頁只有這一顆是金黃實心。
    @ViewBuilder
    private func mainButton(_ goal: MuseumGoal) -> some View {
        switch model.museumTodayStep(state, goal: goal, hasRecorded: hasRecorded) {
        case .collect(let count):
            // 黃底上看不清楚黃色的門票，用同一個字色的符號。
            button(Words.MuseumHall.collect(count), "ticket.fill", id: "museum-collect", action: actions.collect)
        case .entry:
            button(Words.MuseumHall.entry, "plus", id: "museum-entry", action: actions.entry)
        case .goal(let ready):
            button(goalTitle(ready), nil, id: "museum-goal") { actions.goal(ready) }
        case .look(let site):
            button(Words.MuseumHall.look, "fish", id: "museum-look") { actions.look(site) }
        case .entryAgain:
            button(Words.MuseumHall.entryAgain, nil, isSoft: true, id: "museum-entry", action: actions.entry)
        }
    }

    private func goalTitle(_ goal: MuseumGoal) -> String {
        switch goal {
        case let .build(kind, _, _, _): Words.MuseumHall.spokenBuild(kind)
        case let .openHall(hall, _, _): Words.MuseumHall.open(hall)
        // 都蓋滿了不會走到這裡。
        case .done: Words.MuseumHall.look
        }
    }

    private func button(
        _ title: String, _ symbol: String?, isSoft: Bool = false, id: String, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) { MuseumMainLabel(title: title, isSoft: isSoft, symbol: symbol) }
            .buttonStyle(.press)
            // 按鈕太高會把上面那幾列擠光。
            .dynamicTypeSize(...DynamicTypeSize.accessibility2)
            .accessibilityLabel(title)
            .accessibilityIdentifier(id)
    }
}
