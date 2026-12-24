import FinanceCore
import Foundation

// 晚上放飼料、隔天早上看誰來過（多米 2026-12-22）。規則在 FinanceCore 的 AquariumNight.swift，這裡只管拿資料、存起來。

/// 圖鑑上一條「牠喜歡什麼」。還不知道的那幾條，字裡留空格。
struct FishWishLine: Identifiable {
    let wish: FishWish
    let text: String
    let isKnown: Bool

    var id: String { wish.key.rawValue }
}

extension LedgerModel {
    /// 今晚的樣子：有哪些地方放得了飼料、水各剩多少。
    var tonight: Night { Night(day: today, tanks: dailyTanks, state: aquarium) }

    /// 今晚有沒有飼料。
    var isFedTonight: Bool { aquarium.lastFedDay == today }

    /// 那一天晚上的日常缸：只算到那一天為止的紀錄。隔好幾天才打開也算得出來。
    func tanks(on night: String) -> [TankStatus] {
        let rows: [Txn] = transactions.filter { $0.occurredOn <= night }
        let made: MonthReport = Analysis.report(
            month: days.monthStart(of: night), today: night, transactions: rows, budgets: budgets, book: book,
            days: days, fixed: fixed
        )
        return Tanks.daily(report: made)
    }

    /// 這一缸擺了哪些造景。tanks 給全部的日常缸。
    func decor(in id: String, tanks: [TankStatus]) -> [Decor] {
        let placed: [String: String] = AquariumRules.placements(aquarium, tanks: tanks.map(\.id))
        return Decor.all.filter { placed[$0.id] == id }
    }

    /// 今晚的飼料換一缸放。沒存成回 false。
    func setBait(_ id: String) -> Bool {
        let saved = updateAquarium { state in state.bait = id }
        if saved { Haptics.saved() } else { Haptics.failed() }
        return saved
    }

    /// 今天沒花錢：今晚照樣有飼料，每週喊價也算這天有記。沒存成回 false。
    func feedWithoutSpending() -> Bool {
        let day = today
        let saved = updateAquarium { state in
            _ = AquariumRules.feedWithoutSpending(&state, today: day)
            WeeklyBidRules.markNoSpend(&state.bids, on: day)
        }
        if saved { Haptics.saved() } else { Haptics.failed() }
        return saved
    }

    /// 揭曉最早來的那一位，記進圖鑑。沒有客人、沒存成都是 nil。
    func revealNight() -> NightReveal? {
        var shown: NightReveal?
        let saved = updateAquarium { state in shown = AquariumNight.reveal(&state) }
        guard saved, let shown else { return nil }
        Haptics.saved()
        return shown
    }

    /// 一種魚喜歡什麼，一條一行。見過的全部寫出來；沒見過的，線索補到哪寫到哪。
    func wishLines(of fish: Fish, night: Night) -> [FishWishLine] {
        let known: Set<FishWish.Key> = Set(aquarium.clues[fish.id] ?? [])
        let hasMet: Bool = aquarium.hasMet(fish)
        return fish.wishes.map { (wish: FishWish) -> FishWishLine in
            if case .group(let name) = wish, !night.hasGroup(name) {
                return FishWishLine(wish: wish, text: Words.NightFeed.anyTank, isKnown: true)
            }
            let isKnown: Bool = hasMet || wish.isOpen || known.contains(wish.key)
            let text: String = isKnown ? Words.NightFeed.wish(wish) : Words.NightFeed.blank(wish)
            return FishWishLine(wish: wish, text: text, isKnown: isKnown)
        }
    }
}
