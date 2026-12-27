import FinanceCore
import Foundation

// 今天卡（館下面那張卡，MuseumTodayCard）要問的事。規則在 FinanceCore，這裡只管拿資料。

/// 今天卡那一顆主按鈕現在做什麼。照順序判斷，一次只有一件。
enum MuseumTodayStep: Equatable {
    /// 有門票等著收，收幾張。
    case collect(Int)
    /// 今天還沒記。
    case entry
    /// 材料和門票都夠了（修缸時用自選材料補得起也算）：修缸或開館。
    case goal(MuseumGoal)
    /// 今天的事都做完了，去看第幾個缸位的魚。
    case look(Int)
    /// 都做完了，但一條魚都沒有，或這支手機畫不出立體的館。
    case entryAgain
}

extension LedgerModel {
    /// 今天發過材料的那幾筆各拿了什麼。刪掉的不在了，所以可能比發過的少。
    var museumTodayGains: [MuseumGain] {
        let state = museum
        guard let current = state.today, current.day == today, current.credited > 0 else { return [] }
        let categories = book
        return MuseumRules.todayGains(
            state, today: today, transactions: myTransactions, reconciliations: allReconciliations, days: days,
            kindOf: { MuseumKind(category: categories.category(of: $0)) }
        )
    }

    /// 這一週還沒拿過對帳的材料。不看 reconciledThisWeek：那是問這本帳對了沒，跟拿不拿得到是兩件事。
    var isMuseumReconcileDue: Bool {
        guard MuseumLayer.isOn, !loadFailed else { return false }
        return Reconcile.weekStart(of: today, days: days) > (museum.lastReconcileWeek ?? "")
    }

    func museumTodayStep(_ state: MuseumState, goal: MuseumGoal, hasRecorded: Bool) -> MuseumTodayStep {
        // 目標把還沒收的門票也算進去，所以一定要先收，後面才付得起。
        if state.due > 0 { return .collect(state.due) }
        if !hasRecorded { return .entry }
        if goal.isReady || museumGoalFills(goal, state) { return .goal(goal) }
        if MuseumScene.isAvailable, let site = firstFishSite(state) { return .look(site) }
        return .entryAgain
    }

    /// 招牌缸有魚就看招牌缸，沒有就找第一個有魚的。
    private func firstFishSite(_ state: MuseumState) -> Int? {
        ([state.star] + Array(state.sites.indices)).first { state.tank(at: $0)?.fish.isEmpty == false }
    }

    /// 「今天沒花錢」：拿自選材料，跳提示條。放到隔天才按的話，先對一次今天。沒有復原。
    func takeNoSpendAndTell() {
        refreshToday()
        guard museumNoSpend == .ask else { return }
        let count = takeNoSpendDay()
        guard count > 0 else {
            fail(Words.Failure.saveToast)
            return
        }
        Haptics.saved()
        let gains = [MuseumGain(free: count)]
        show(Toast(message: Words.MuseumHome.noSpendSaved(gains), gains: gains))
    }

    // MARK: - 下一個目標的兩句話

    /// 修缸的目標：同一種材料還不夠，可是手上的自選材料補得起，門票也夠。
    /// 這時主按鈕就帶去修缸的視窗，要不要補在那裡自己選（剛接手時手上只有自選材料）。
    func museumGoalFills(_ goal: MuseumGoal, _ state: MuseumState) -> Bool {
        guard case let .build(kind, site, materials, tickets) = goal, materials > 0, tickets == 0,
              let price = MuseumRules.buildPrice(at: site, state: state) else { return false }
        return MuseumRules.payment(price.materials, of: kind, from: state, fills: true).short == 0
    }

    /// 上面一句還差什麼，下面一句怎麼拿。全部都開了、都修好了就沒有下面那句。
    func museumGoalLines(_ goal: MuseumGoal, _ state: MuseumState) -> (title: String, how: String?) {
        switch goal {
        case let .build(kind, site, materials, tickets):
            guard !goal.isReady else {
                let price = MuseumRules.buildPrice(at: site, state: state)
                return (Words.MuseumToday.canBuild(kind), price.map { Words.MuseumToday.buildPrice($0, kind) })
            }
            let title = Words.MuseumToday.buildNeeds(kind, materials: materials, tickets: tickets)
            guard materials > 0 else { return (title, Words.MuseumToday.howTickets) }
            if museumGoalFills(goal, state) { return (title, Words.MuseumToday.howFill) }
            return (title, Words.MuseumToday.howMaterials(kind, entries: museumEntriesNeeded(materials)))
        case let .openHall(hall, stars, tickets):
            // 開新館看星等和門票，不收材料。
            guard !goal.isReady else {
                return (Words.MuseumToday.canOpen(hall), Words.MuseumHall.openNote)
            }
            // 星等還沒到：先講要幾星，下面一句是升下一星還差什麼。星等到了才講門票。
            if stars > 0, let need = MuseumRules.nextHallStars(state) {
                return (
                    Words.MuseumToday.openStars(hall, stars: need),
                    Words.MuseumToday.starNeeds(MuseumTakeover.starNeeds(state))
                )
            }
            return (Words.MuseumToday.openNeeds(hall, tickets: tickets), Words.MuseumToday.howTickets)
        case .done:
            return (Words.MuseumToday.allDone, nil)
        }
    }

    /// 今天再記幾筆同一類就湊滿 short 份。今天湊不滿是 nil。
    private func museumEntriesNeeded(_ short: Int) -> Int? {
        guard nextMuseumGain > 0 else { return nil }
        var left = short
        for (index, gain) in MuseumParams.standard.perEntry.dropFirst(museumEntryCount).enumerated() {
            left -= gain
            if left <= 0 { return index + 1 }
        }
        return nil
    }
}
