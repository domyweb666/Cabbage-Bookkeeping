import Foundation

// 接手水族館（多米 2026-12-27）：欠款分期、還一期亮一塊、星等、還完之後的裝修、開場的信、舊玩家怎麼接上。
// 數值照 design/takeover-proto-1227/index.html，都在 MuseumParams。
// 「星等」在程式裡叫 stars；MuseumState.star 是招牌缸在第幾個缸位，兩個不一樣。

/// 欠款現在的樣子。
public struct MuseumDebt: Hashable, Sendable {
    /// 還了幾期。
    public let paid: Int
    /// 一共幾期。
    public let count: Int
    /// 還欠幾張門票。
    public let left: Int
    /// 接手後第幾週，從 1 開始。
    public let week: Int
    /// 現在可以還幾期：開放了還沒還的。0 是這週的還過了，等下週。
    public let open: Int
    /// 下一期要幾張。還完了是 nil。
    public let next: Int?
    /// 還下一期還差幾張門票。只看手上的，等著收的不算。
    public let shortTickets: Int
    /// 還了下一期會亮哪一塊。還完了是 nil。
    public let nextPiece: MuseumPiece?

    /// 六期都還完了，館是你的了。
    public var isCleared: Bool { paid >= count }
    /// 現在按得下去。
    public var canPay: Bool { open > 0 && shortTickets == 0 }
}

/// 升下一顆星還差什麼。
public struct MuseumStarNeeds: Hashable, Sendable {
    public enum Key: String, Hashable, Sendable {
        /// 修好的缸幾個。
        case tanks
        /// 全館人氣。
        case popularity
        /// 欠款還了幾期。
        case paid
        /// 裝修做了幾項。
        case refits
    }

    /// 一個條件：現在多少、要多少。
    public struct Item: Hashable, Sendable {
        public let key: Key
        public let have: Int
        public let need: Int

        public var isMet: Bool { have >= need }
        /// 還差多少，夠了是 0。
        public var short: Int { max(0, need - have) }
    }

    /// 要升到幾星。
    public let next: Int
    /// 照畫面上的順序：缸、人氣、還款，5 星多一條裝修。夠了的也在裡面。
    public let items: [Item]
}

/// 一打開要先給人看的東西。
public enum MuseumIntro: Hashable, Sendable {
    /// 新玩家：前館長的信。
    case letter
    /// 更新前就在玩的人：一則簡短說明，缸、魚、材料、門票都還在。
    case veteranNote
}

public enum MuseumTakeover {
    // MARK: - 舊玩家接上

    /// 第 1 版的存檔補上接手那一天。缸、魚、材料、門票一樣都不動，蓋過的缸就是修好的缸，開過的館照樣開著。
    /// 欠款從這一天起算第一週。星等照現在的樣子算：欠款一期都還沒還，所以先是 1 星，還了就升。
    /// 補過就不再動，每次讀存檔都可以叫。
    public static func adopt(_ state: inout MuseumState, on day: String) {
        guard state.takeoverOn == nil else { return }
        state.takeoverOn = day
        if state.schemaVersion < MuseumState.currentSchema { state.isVeteran = true }
        state.schemaVersion = MuseumState.currentSchema
    }

    /// 還沒看過開場的東西就回傳要看哪一種。
    public static func intro(_ state: MuseumState) -> MuseumIntro? {
        guard !state.introSeen else { return nil }
        return state.isVeteran ? .veteranNote : .letter
    }

    /// 看過了（按了「我來接手」）。已經看過回 false。
    @discardableResult
    public static func markIntroSeen(_ state: inout MuseumState) -> Bool {
        guard !state.introSeen else { return false }
        state.introSeen = true
        return true
    }

    // MARK: - 欠款

    /// 接手後第幾週，從 1 開始，七天一週。還沒補上接手日、時鐘倒退都算第 1 週。
    public static func week(_ state: MuseumState, today: String, days: Days) -> Int {
        guard let first = state.takeoverOn, let start = days.date(of: first), let now = days.date(of: today) else {
            return 1
        }
        // 兩邊都是當天中午，日光節約那天差一小時，四捨五入就對了。
        let gap = Int((now.timeIntervalSince(start) / 86_400).rounded())
        return max(0, gap) / 7 + 1
    }

    public static func debt(
        _ state: MuseumState, today: String, days: Days, params: MuseumParams = .standard
    ) -> MuseumDebt {
        let count = params.debt.count
        let paid = min(state.paid, count)
        let week = Self.week(state, today: today, days: days)
        let next = paid < count ? params.debt[paid] : nil
        return MuseumDebt(
            paid: paid, count: count, left: params.debt.dropFirst(paid).reduce(0, +), week: week,
            open: max(0, min(count, week) - paid), next: next,
            shortTickets: max(0, (next ?? 0) - state.tickets), nextPiece: MuseumPiece(rawValue: paid)
        )
    }

    /// 還一期。這週的還過了、門票不夠、已經還完都不動。晚還不罰，前面沒還的之後可以一期一期補。
    @discardableResult
    public static func payDebt(
        _ state: inout MuseumState, today: String, days: Days, params: MuseumParams = .standard
    ) -> Bool {
        let now = debt(state, today: today, days: days, params: params)
        guard now.canPay, let amount = now.next else { return false }
        state.tickets -= amount
        state.paid = now.paid + 1
        return true
    }

    /// 亮了的那幾塊，照亮的先後。
    public static func litPieces(_ state: MuseumState) -> [MuseumPiece] {
        Array(MuseumPiece.allCases.prefix(state.paid))
    }

    // MARK: - 裝修

    /// 欠款還完才有裝修。
    public static func refitsOpen(_ state: MuseumState, params: MuseumParams = .standard) -> Bool {
        state.paid >= params.debt.count
    }

    public static func refitPrice(_ refit: MuseumRefit, params: MuseumParams = .standard) -> Int {
        params.refitTickets[refit] ?? 0
    }

    public static func canRefit(_ refit: MuseumRefit, state: MuseumState, params: MuseumParams = .standard) -> Bool {
        refitsOpen(state, params: params) && !state.refits.contains(refit)
            && state.tickets >= refitPrice(refit, params: params)
    }

    /// 做一項裝修，全館門票多 5%。欠款沒還完、做過了、門票不夠都不動。
    @discardableResult
    public static func refit(
        _ refit: MuseumRefit, state: inout MuseumState, params: MuseumParams = .standard
    ) -> Bool {
        guard canRefit(refit, state: state, params: params) else { return false }
        state.tickets -= refitPrice(refit, params: params)
        state.refits.append(refit)
        return true
    }

    // MARK: - 星等

    private static func meets(_ rule: MuseumStarRule, _ state: MuseumState, popularity: Int) -> Bool {
        state.tankCount >= rule.tanks && popularity >= rule.popularity && state.paid >= rule.paid
            && state.refits.count >= rule.refits
    }

    /// 現在幾星，1 到 5。照當下的樣子算，不存。要一顆一顆升，前一顆沒到就不看後面的。
    public static func stars(_ state: MuseumState, params: MuseumParams = .standard) -> Int {
        let popularity = MuseumIncome.popularity(state, params: params).total
        var level = 1
        for rule in params.stars {
            guard meets(rule, state, popularity: popularity) else { break }
            level += 1
        }
        return level
    }

    /// 最高幾星。
    public static func topStars(params: MuseumParams = .standard) -> Int { params.stars.count + 1 }

    /// 升下一顆星的條件，一條一條列出來。已經最高是 nil。
    public static func starNeeds(_ state: MuseumState, params: MuseumParams = .standard) -> MuseumStarNeeds? {
        let level = stars(state, params: params)
        guard params.stars.indices.contains(level - 1) else { return nil }
        let rule = params.stars[level - 1]
        var items = [
            MuseumStarNeeds.Item(key: .tanks, have: state.tankCount, need: rule.tanks),
            MuseumStarNeeds.Item(
                key: .popularity, have: MuseumIncome.popularity(state, params: params).total, need: rule.popularity
            ),
            MuseumStarNeeds.Item(key: .paid, have: state.paid, need: rule.paid),
        ]
        if rule.refits > 0 {
            items.append(MuseumStarNeeds.Item(key: .refits, have: state.refits.count, need: rule.refits))
        }
        return MuseumStarNeeds(next: level + 1, items: items)
    }

    /// 星等比慶祝過的高，就記下來並回傳升到幾星；沒有是 nil。做完任何會改館的事之後叫。
    @discardableResult
    public static func noteStars(_ state: inout MuseumState, params: MuseumParams = .standard) -> Int? {
        let level = stars(state, params: params)
        guard level > state.starsSeen else { return nil }
        state.starsSeen = level
        return level
    }
}
