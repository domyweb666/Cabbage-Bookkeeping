import Foundation

// 開館布置（多米 2026-12-28「這不是遊戲，不要負債，可以說新開始」）：用門票裝招牌、燈這六樣，裝一樣亮一塊，沒有期限；
// 還有星等、裝完之後的加碼布置、開場的那張卡、舊玩家怎麼接上。
// 26 版叫開館布置、分六期、每週開放一期，拿掉了。存檔欄位 paid 沿用：付過幾期就是裝好幾樣。
// 數值在 MuseumParams。「星等」在程式裡叫 stars；MuseumState.star 是招牌缸在第幾個缸位，兩個不一樣。

/// 開館布置現在的樣子。
public struct MuseumSetup: Hashable, Sendable {
    /// 裝好幾樣。
    public let paid: Int
    /// 一共幾樣。
    public let count: Int
    /// 下一樣要幾張門票。都裝好了是 nil。
    public let next: Int?
    /// 裝下一樣還差幾張門票。只看手上的，等著收的不算。
    public let shortTickets: Int
    /// 下一樣是哪一塊。都裝好了是 nil。
    public let nextPiece: MuseumPiece?

    /// 六樣都裝好了，正式開幕。
    public var isCleared: Bool { paid >= count }
    /// 現在按得下去。
    public var canInstall: Bool { next != nil && shortTickets == 0 }
}

/// 升下一顆星還差什麼。
public struct MuseumStarNeeds: Hashable, Sendable {
    public enum Key: String, Hashable, Sendable {
        /// 修好的缸幾個。
        case tanks
        /// 全館人氣。
        case popularity
        /// 開館布置裝好幾樣。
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
    /// 照畫面上的順序：缸、人氣、開館布置，5 星多一條裝修。夠了的也在裡面。
    public let items: [Item]
}

/// 一打開要先給人看的東西。
public enum MuseumIntro: Hashable, Sendable {
    /// 新玩家：「你的水族館，今天開始」。
    case letter
    /// 更新前就在玩的人：一則簡短說明，缸、魚、材料、門票都還在。
    case veteranNote
}

public enum MuseumTakeover {
    // MARK: - 舊玩家接上

    /// 第 1 版的存檔補上接手那一天。缸、魚、材料、門票一樣都不動，蓋過的缸就是布置好的缸，開過的館照樣開著。
    /// 星等照現在的樣子算：布置一樣都還沒裝，所以先是 1 星，裝了就升。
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

    /// 看過了（按了「開始布置」）。已經看過回 false。
    @discardableResult
    public static func markIntroSeen(_ state: inout MuseumState) -> Bool {
        guard !state.introSeen else { return false }
        state.introSeen = true
        return true
    }

    // MARK: - 開館布置

    public static func setup(_ state: MuseumState, params: MuseumParams = .standard) -> MuseumSetup {
        let count = params.pieceTickets.count
        let paid = min(state.paid, count)
        let next = paid < count ? params.pieceTickets[paid] : nil
        return MuseumSetup(
            paid: paid, count: count, next: next,
            shortTickets: max(0, (next ?? 0) - state.tickets), nextPiece: MuseumPiece(rawValue: paid)
        )
    }

    /// 裝下一樣。門票不夠、都裝好了都不動。沒有期限，門票夠就能一直裝。
    @discardableResult
    public static func installPiece(_ state: inout MuseumState, params: MuseumParams = .standard) -> Bool {
        let now = setup(state, params: params)
        guard now.canInstall, let amount = now.next else { return false }
        state.tickets -= amount
        state.paid = now.paid + 1
        return true
    }

    /// 亮了的那幾塊，照亮的先後。
    public static func litPieces(_ state: MuseumState) -> [MuseumPiece] {
        Array(MuseumPiece.allCases.prefix(state.paid))
    }

    // MARK: - 裝修

    /// 六樣都裝好才有加碼布置。
    public static func refitsOpen(_ state: MuseumState, params: MuseumParams = .standard) -> Bool {
        state.paid >= params.pieceTickets.count
    }

    public static func refitPrice(_ refit: MuseumRefit, params: MuseumParams = .standard) -> Int {
        params.refitTickets[refit] ?? 0
    }

    public static func canRefit(_ refit: MuseumRefit, state: MuseumState, params: MuseumParams = .standard) -> Bool {
        refitsOpen(state, params: params) && !state.refits.contains(refit)
            && state.tickets >= refitPrice(refit, params: params)
    }

    /// 做一項裝修，全館門票多 5%。六樣還沒裝完、做過了、門票不夠都不動。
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
