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

/// 館下面那張今天卡：今天的材料、門票、客人、這週對帳、月結、下一個目標（修缸、開館）、一顆主按鈕。
/// 每天 30 秒的事都在上面，做完的那一列就不出現。
/// 高度有上限（hallDockShare），放不下先收合次要的，再不行上面用捲的；主按鈕固定在下面，一定看得到。
/// 在眼前做完一件：那一列先打勾、停一下，再一次換成新的樣子，高度只變這一次（館的鏡頭跟著卡片高度對位）。
/// 上面幾列畫的是 shown，會晚一點；主按鈕寫的跟做的一定是同一件事，讀屏念的一律是最新的。
struct MuseumTodayCard: View {
    @Environment(LedgerModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let state: MuseumState
    /// 今天記過了（或按過「今天沒花錢」）。
    let hasRecorded: Bool
    /// 昨天沒記帳。
    let hasMissed: Bool
    /// 今天在這一頁收了幾張。
    let collected: Int
    let actions: MuseumTodayActions

    /// 上面幾列現在畫的樣子。nil 是剛打開，畫最新的。
    @State private var shown: MuseumTodayFacts?
    /// 主按鈕現在寫的那件事，比上面幾列早換。
    @State private var shownStep: MuseumTodayStep?
    /// 主按鈕的字剛換，這之前按的不算，免得連點兩下做到下一件事。
    @State private var readyAt = Date.distantPast
    /// 正在打勾的那幾件。
    @State private var done: Set<MuseumTodayDone> = []
    /// 目標是同一個、只是差的份數變了：數字用滾的。
    @State private var rollsGoal = false
    /// 這一頁什麼時候打開、什麼時候換日。
    @State private var settledAt = Date.distantPast

    var body: some View {
        let live = facts
        let page = MuseumScreens.isStill ? live : shown ?? live
        let step = MuseumScreens.isStill ? live.step : shownStep ?? live.step
        ViewThatFits(in: .vertical) {
            fitted(typeSize.isAccessibilitySize ? .compact : .full, page, live, step)
            fitted(.compact, page, live, step)
            fitted(.tight, page, live, step)
            VStack(spacing: Gap.group) {
                ScrollView { rows(.compact, page, live) }
                    .scrollBounceBehavior(.basedOnSize)
                mainButton(step, live)
            }
            .padding(Gap.cardPad)
        }
        .modifier(MuseumDockShell())
        // 剛打開、從別頁回來：直接是結果。
        .onAppear { settle(facts) }
        .task(id: live) { await follow(live) }
    }

    /// 現在真的是什麼樣子。
    private var facts: MuseumTodayFacts {
        let goal = MuseumGoal.next(state)
        let lines = model.museumGoalLines(goal, state)
        return MuseumTodayFacts(
            state: state, today: model.today, hasRecorded: hasRecorded, hasMissed: hasMissed, collected: collected,
            gains: model.museumTodayGains, noSpend: model.museumNoSpend, guest: model.museumGuest,
            isReconcileDue: model.isMuseumReconcileDue, month: model.pendingMonthClose,
            goal: goal, goalTitle: lines.title, goalHow: lines.how,
            step: model.museumTodayStep(state, goal: goal, hasRecorded: hasRecorded),
            isShowDay: state.poolLevel > 0
                && MuseumShowStatus.current(state, today: model.today, days: model.days, hasRecorded: hasRecorded) == .today
        )
    }

    // MARK: - 做完一件

    /// 直接換成最新的，不演。
    private func settle(_ live: MuseumTodayFacts) {
        settledAt = Date()
        shown = live
        shownStep = live.step
        done = []
    }

    /// 資料變了：等蓋在上面的視窗收掉，做完的打勾、停一下，再換成新的。
    /// 演到一半資料又變，這一次會被取消，下一次從還沒換掉的樣子接著演。
    private func follow(_ live: MuseumTodayFacts) async {
        guard !MuseumScreens.isStill, let before = shown else { return }
        // 剛打開那一下會補算門票和換日，那不是在眼前做完的。
        let isOpening = Date().timeIntervalSince(settledAt) < Motion.todayOpening
        guard before.today == live.today, !isOpening else {
            settle(live)
            return
        }
        guard before != live else {
            // 停著打勾的時候又復原了，勾要收掉。
            shownStep = live.step
            done = []
            return
        }
        while MuseumScreens.hasPresented {
            guard await pause(Motion.afterSheet) else { return }
        }
        let finished = MuseumTodayDone.between(before, live)
        if shownStep != live.step { readyAt = Date().addingTimeInterval(Motion.todayButtonSwap) }
        withAnimation(reduceMotion ? Motion.changeReduced : Motion.change) { shownStep = live.step }
        if !finished.isEmpty {
            withAnimation(reduceMotion ? Motion.changeReduced : Motion.todayCheck) { done = finished }
            guard await pause(Motion.todayCheckStay) else { return }
        }
        withAnimation(reduceMotion ? Motion.changeReduced : Motion.change) {
            rollsGoal = before.goal.isCloser(to: live.goal) && !reduceMotion
            shown = live
            done = []
        }
    }

    /// 等一下。中途被取消（資料又變了、離開這一頁）回 false。
    private func pause(_ seconds: Double) async -> Bool {
        try? await Task.sleep(for: .seconds(seconds))
        return !Task.isCancelled
    }

    private func fitted(
        _ density: MuseumTodayDensity, _ page: MuseumTodayFacts, _ live: MuseumTodayFacts, _ step: MuseumTodayStep
    ) -> some View {
        VStack(spacing: Gap.group) {
            rows(density, page, live)
            mainButton(step, live)
        }
        .padding(.horizontal, Gap.cardPad)
        .padding(.vertical, density == .tight ? Gap.group : Gap.cardPad)
    }

    // MARK: - 上面那幾列

    private func rows(
        _ density: MuseumTodayDensity, _ page: MuseumTodayFacts, _ live: MuseumTodayFacts
    ) -> some View {
        VStack(alignment: .leading, spacing: Gap.group) {
            VStack(alignment: .leading, spacing: 0) {
                MuseumTodayHead(
                    state: page.state, today: page.today, gains: page.gains, noSpend: page.noSpend, done: done,
                    isShowDay: page.isShowDay, onNoSpend: { model.takeNoSpendAndTell() }
                )
                .frame(minHeight: density.rowHeight)
                if page.state.due > 0, density == .full {
                    RowDivider()
                    MuseumTodayLine(
                        text: Words.MuseumHome.due(page.state.due), height: density.rowHeight, id: "museum-due",
                        isDone: done.contains(.due)
                    )
                }
                if !page.isFirstStep { guestRow(density, page) }
                tasks(density, page, live)
            }
            goalBox(density, page)
        }
    }

    /// 記過了、招牌也不用換，客人那一列就換成「今天記過了」。
    @ViewBuilder
    private func guestRow(_ density: MuseumTodayDensity, _ page: MuseumTodayFacts) -> some View {
        let guest = page.guest
        let hits = MuseumIncome.starHits(guest, state: page.state)
        let hasWanted = page.state.sites.contains { tank in tank.map { MuseumIncome.wants(guest, tank: $0) } ?? false }
        RowDivider()
        if page.hasRecorded, hits || !hasWanted {
            MuseumTodayLine(
                symbol: "checkmark", text: tomorrow(page, collected: page.collected, breaksDown: density == .full),
                height: density.rowHeight,
                id: "museum-tomorrow"
            )
        } else {
            MuseumTodayGuest(
                guest: guest, hits: hits, hasWanted: hasWanted,
                note: guestNote(page, hits: hits, hasWanted: hasWanted), density: density, onStar: actions.star
            )
        }
    }

    private func guestNote(_ page: MuseumTodayFacts, hits: Bool, hasWanted: Bool) -> String {
        if page.hasRecorded { return tomorrow(page, collected: 0) }
        if page.hasMissed, page.state.due == 0 { return Words.MuseumHome.missed }
        if hits, let star = page.state.tank(at: page.state.star) {
            return Words.MuseumHall.bonus(star.kind, MuseumIncome.takings(page.state, guest: page.guest).bonus)
        }
        return hasWanted ? Words.MuseumHall.starWrong : Words.MuseumHall.noneYet
    }

    /// 明天收得到幾張，是扣掉飼料、水電和薪水的實收。breaksDown：有扣到開銷就多一句賣幾張、各扣幾張。
    /// 還沒有開銷的人，這一句跟以前一樣。
    private func tomorrow(_ page: MuseumTodayFacts, collected: Int, breaksDown: Bool = false) -> String {
        // 照日期算：今天是特展日的話，多賣的也算進去。
        let bill = MuseumIncome.bill(page.state, on: page.today, days: model.days)
        let first = Words.MuseumHall.tomorrow(collected: collected, hasRecorded: true, tickets: bill.net)
        guard breaksDown, bill.costs > 0 else { return first }
        return first + Words.Costs.breakdown(
            sold: bill.gross, feed: bill.feed, power: bill.power, salary: bill.salary, show: bill.takings.show
        )
    }

    @ViewBuilder
    private func tasks(
        _ density: MuseumTodayDensity, _ page: MuseumTodayFacts, _ live: MuseumTodayFacts
    ) -> some View {
        let isReconcileDue = page.isReconcileDue && !page.isFirstStep
        if isReconcileDue || page.month != nil {
            RowDivider()
            MuseumTodayTasks(
                isReconcileDue: isReconcileDue, month: page.month, density: density, done: done,
                onReconcile: actions.reconcile, onMonth: actions.month
            )
            // 還沒換掉的那一列已經做完了，不能再按一次。
            .allowsHitTesting(page.isReconcileDue == live.isReconcileDue && page.month == live.month)
        }
    }

    // MARK: - 下一個目標

    @ViewBuilder
    private func goalBox(_ density: MuseumTodayDensity, _ page: MuseumTodayFacts) -> some View {
        if page.isFirstStep, case let .build(kind, site, short, _) = page.goal, short > 0,
           let price = MuseumRules.buildPrice(at: site, state: page.state) {
            MuseumTodayFirstStep(
                state: page.state, kind: kind, price: price, short: short, how: page.goalHow, density: density,
                fill: MuseumRules.payment(price.materials, of: kind, from: page.state, fills: true)
            )
        } else {
            MuseumTodayGoal(
                title: page.goalTitle, how: page.goalHow, density: density, isDone: done.contains(.goal),
                rolls: rollsGoal
            )
        }
    }

    // MARK: - 主按鈕

    /// 整頁只有這一顆是金黃實心。寫的字淡入淡出換過去，讀屏念的一律是現在該做的那件事；字換好才按得下去。
    /// 從頭到尾是同一顆按鈕，沒有舊的那顆留在上面被點到。
    private func mainButton(_ step: MuseumTodayStep, _ live: MuseumTodayFacts) -> some View {
        let face = look(of: step)
        let now = look(of: live.step)
        return Button {
            // 寫的字還沒換到現在這件事時不做，看到什麼才做什麼。
            guard step == live.step, Date() >= readyAt else { return }
            perform(live.step)
        } label: {
            ZStack {
                MuseumMainLabel(title: face.title, isSoft: face.isSoft, symbol: face.symbol)
                    .id(face)
                    .transition(.opacity)
            }
            // 兩張字交換時底色不能跟著變淡。
            .background(
                face.isSoft ? Theme.accentSoft : Theme.accentFill,
                in: .rect(cornerRadius: Metric.button / 2, style: .continuous)
            )
        }
        .buttonStyle(.press)
        // 按鈕太高會把上面那幾列擠光。
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .accessibilityLabel(now.title)
        .accessibilityIdentifier(now.id)
    }

    private func perform(_ step: MuseumTodayStep) {
        switch step {
        case .collect: actions.collect()
        case .entry, .entryAgain: actions.entry()
        case .goal(let ready): actions.goal(ready)
        case .look(let site): actions.look(site)
        }
    }

    private func look(of step: MuseumTodayStep) -> MuseumTodayButtonLook {
        switch step {
        case .collect(let count):
            // 黃底上看不清楚黃色的門票，用同一個字色的符號。
            MuseumTodayButtonLook(title: Words.MuseumHall.collect(count), symbol: "ticket.fill", id: "museum-collect")
        case .entry:
            MuseumTodayButtonLook(title: Words.MuseumHall.entry, symbol: "plus", id: "museum-entry")
        case .goal(let ready):
            MuseumTodayButtonLook(title: goalTitle(ready), symbol: nil, id: "museum-goal")
        case .look:
            MuseumTodayButtonLook(title: Words.MuseumHall.look, symbol: "fish", id: "museum-look")
        case .entryAgain:
            MuseumTodayButtonLook(title: Words.MuseumHall.entryAgain, symbol: nil, isSoft: true, id: "museum-entry")
        }
    }

    private func goalTitle(_ goal: MuseumGoal) -> String {
        switch goal {
        case let .build(kind, _, _, _): Words.MuseumHall.spokenBuild(kind)
        case let .openHall(hall, _, _): Words.MuseumHall.open(hall)
        // 都修好了不會走到這裡。
        case .done: Words.MuseumHall.look
        }
    }
}

/// 主按鈕長什麼樣子。
private struct MuseumTodayButtonLook: Hashable {
    let title: String
    let symbol: String?
    var isSoft = false
    let id: String
}
