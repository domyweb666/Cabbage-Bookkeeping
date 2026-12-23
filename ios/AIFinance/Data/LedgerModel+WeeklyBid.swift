import FinanceCore
import Foundation

// 每週喊價（多米 2026-12-23）。畫面只從這裡拿資料、做動作；規則在 FinanceCore 的 WeeklyBid.swift、WeeklyBidReveal.swift。
// 只算自己記的（myTransactions）。喊的時候在哪一本帳，就算那一本。
// 水族館的開關不會讓畫面自己重畫：畫面照 GameLayer.swift 的寫法用 @AppStorage 讀開關。

/// 算過的階段。紀錄、分類、帳本、今天變了，LedgerModel.changed() 會整個丟掉；
/// 喊價的進度和「哪幾筆是別人記的」不走 changed()，所以記著當時的，不一樣就重算。
struct WeeklyBidCache {
    let bids: WeeklyBidState
    let authors: [UUID: String]
    let stage: WeeklyBidStage
}

/// 主畫面那一行現在是哪一種。沒有要顯示就是 nil（LedgerModel.bidHomeRow）。
enum WeeklyBidHomeRow: Hashable {
    /// 還沒喊，帶的是推薦的那一組。點了開喊價視窗。
    case canBid(WeeklyBidOffer)
    /// 進行中。點了去水族館頁。
    case running(WeeklyBidProgress)
    /// 進行中，今天可以改喊。點了開改喊視窗。
    case canChange(WeeklyBidProgress)
    /// 等揭曉。點了開揭曉視窗。isLastWeek 是 false：隔了好幾週才打開。
    case waitingReveal(WeeklyBid, isLastWeek: Bool)

    /// 左邊影子畫哪一條魚。還沒喊的先放中的那一條。
    var fishId: String {
        switch self {
        case .canBid(let offer): return offer.group.fish(.medium)
        case .running(let now), .canChange(let now): return now.bid.group.fish(now.bid.level)
        case .waitingReveal(let bid, _): return bid.group.fish(bid.level)
        }
    }

    /// 進行中才有：下面那條水位要用。
    var progress: WeeklyBidProgress? {
        switch self {
        case .running(let now), .canChange(let now): return now
        case .canBid, .waitingReveal: return nil
        }
    }
}

/// 喊價來的一種魚，和來過幾次。
struct WeeklyBidCatch: Identifiable, Hashable {
    let fish: WeeklyBidFish
    let times: Int

    var id: String { fish.id }
    var hasMet: Bool { times > 0 }
}

extension LedgerModel {
    // MARK: - 現在的樣子

    /// 現在是哪個階段。水族館關著、換成經營水族館了、紀錄讀不出來都是 nothing。算過就留著，畫面重畫時不會重掃紀錄。
    var bidStage: WeeklyBidStage {
        // 拿現成的時候不會讀到這些；先碰一下，資料變了畫面才會跟著重畫。
        _ = transactions
        _ = allTransactions
        _ = book
        _ = today
        _ = currentLedgerId
        let bids: WeeklyBidState = aquarium.bids
        let authors: [UUID: String] = SharedLedgers.shared.authors
        guard GameLayer.isOn, !MuseumLayer.isOn, !loadFailed else { return .nothing }
        if let saved = cachedBid, saved.bids == bids, saved.authors == authors { return saved.stage }
        let stage: WeeklyBidStage = WeeklyBidRules.stage(state: bids, bidInput)
        cachedBid = WeeklyBidCache(bids: bids, authors: authors, stage: stage)
        return stage
    }

    /// 主畫面那一行。資料不夠、過了週二沒喊的都是 nil，不佔位子。
    var bidHomeRow: WeeklyBidHomeRow? {
        switch bidStage {
        case .canBid(let offers):
            return offers.first.map { WeeklyBidHomeRow.canBid($0) }
        case .running(let now):
            return .running(now)
        case .canChange(let now, _):
            return .canChange(now)
        case .waitingReveal(let bid):
            let thisWeek: String = Reconcile.weekStart(of: today, days: days)
            return .waitingReveal(bid, isLastWeek: days.adding(days: 7, to: bid.weekStart) == thisWeek)
        case .nothing, .unavailable:
            return nil
        }
    }

    /// 這週進行到哪：花了多少、還能花多少（left）、超過多少（over）、剩幾天。沒在進行是 nil。
    var bidProgress: WeeklyBidProgress? { bidHomeRow?.progress }

    /// 再記幾週就能喊價，只寫在水族館頁。大於 0 才有。
    var bidWeeksShort: Int? {
        guard case .unavailable(let short) = bidStage, short > 0 else { return nil }
        return short
    }

    /// 喊的那一本不是現在開著的這本時，那一本的名字。同一本、沒喊、那本已經不在了都是 nil。
    var bidLedgerName: String? {
        guard let bid = aquarium.bids.current, bid.ledgerId != currentLedgerId else { return nil }
        return ledgerList.first { $0.id == bid.ledgerId }?.name
    }

    /// 喊價的 13 種魚各來過幾次，照圖鑑的順序。沒來過的也在（times 是 0）。
    var bidCatches: [WeeklyBidCatch] {
        let counts: [String: Int] = aquarium.bids.fishCounts
        return WeeklyBidFish.all.map { WeeklyBidCatch(fish: $0, times: counts[$0.id] ?? 0) }
    }

    /// 在這本帳的 day 這天，把 amount 記到這個分類之後，這週還剩多少。負的是超過。amount 給 0 就是現在還剩多少。
    /// 不用顯示就是 nil：還沒選分類、不是喊的那一組、日期不在這一週、不是喊的那本帳、沒在進行中。
    /// ledger 給記一筆打開時的那本，沒給用現在這本。editing 給正在改的那一筆，原本的金額不會重複扣。
    func bidLeft(
        adding amount: Int, to categoryId: UUID?, on day: String, ledger: UUID? = nil, editing row: Txn? = nil
    ) -> Int? {
        guard let now = bidProgress, let category = book.find(categoryId) else { return nil }
        // 畫面開著時，共用帳本的另一個人可能改過這一筆，拿現在的樣子來扣。
        let old: Txn? = row.map { latest($0) }
        // 別人記的那幾筆不算進喊價，改了也一樣。
        if let old, SharedLedgers.shared.authors[old.id] != nil { return nil }
        return WeeklyBidRules.left(
            adding: amount, to: category, on: day, ledger: old?.ledgerKey ?? ledger ?? currentLedgerId, editing: old,
            progress: now, book: book, days: days
        )
    }

    // MARK: - 動作

    /// 喊價。水族館還沒開始就從今天算開始。沒存成、現在不能喊回 false，什麼都不動。
    func placeBid(_ group: WeeklyBidGroup, level: WeeklyBidLevel) -> Bool {
        let input: WeeklyBidInput = bidInput
        let day: String = today
        return changeBids { state in
            guard WeeklyBidRules.place(group, level: level, state: &state.bids, input) else { return false }
            AquariumRules.start(&state, on: day)
            return true
        }
    }

    /// 改喊，一週一次。沒存成、現在不能改回 false，什麼都不動。
    func changeBid(to level: WeeklyBidLevel) -> Bool {
        let input: WeeklyBidInput = bidInput
        return changeBids { state in
            WeeklyBidRules.change(to: level, state: &state.bids, input)
        }
    }

    /// 改喊時選了照原本的，這週不再問。沒存成、現在不能改回 false，什麼都不動。
    func keepBid() -> Bool {
        let input: WeeklyBidInput = bidInput
        return changeBids { state in
            WeeklyBidRules.keep(state: &state.bids, input)
        }
    }

    /// 揭曉過完的那一週：結果、來的魚、寄居蟹一次存。還不能揭曉、沒存成都是 nil，什麼都不動。
    func revealBid() -> WeeklyBidReveal? {
        guard GameLayer.isOn else { return nil }
        let input: WeeklyBidInput = bidInput
        var shown: WeeklyBidReveal?
        let saved = updateAquarium { state in shown = WeeklyBidRules.reveal(in: &state, input) }
        guard saved, let shown else {
            Haptics.failed()
            return nil
        }
        if shown.result.outcome == .kept { Haptics.saved() } else { Haptics.selected() }
        return shown
    }

    // MARK: - 小工具

    private var bidInput: WeeklyBidInput {
        WeeklyBidInput(transactions: myTransactions, ledger: currentLedgerId, book: book, days: days, today: today)
    }

    /// change 回傳 false 代表現在不能做。真的做了、也存成了才回 true，震動在這裡。
    private func changeBids(_ change: (inout AquariumState) -> Bool) -> Bool {
        guard GameLayer.isOn else { return false }
        var done = false
        let saved = updateAquarium { state in done = change(&state) }
        guard saved, done else {
            Haptics.failed()
            return false
        }
        Haptics.saved()
        return true
    }
}
