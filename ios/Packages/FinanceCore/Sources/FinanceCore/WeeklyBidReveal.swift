import Foundation

// 每週喊價接進水族館的那一層（多米 2026-12-23）：揭曉之後的收尾、喊價才會來的 13 種魚、再記一筆還剩多少。
// 喊價本身的規則在 WeeklyBid.swift。這裡一樣都是純函式，畫面要說的話在 App 的 Words+WeeklyBid.swift。

/// 揭曉一週之後的樣子，揭曉畫面用。
public struct WeeklyBidReveal: Hashable, Sendable {
    public let result: WeeklyBidResult
    /// 守住來的那條魚，連這次一共來過幾次。沒守住、紀錄太少是 0。
    public let fishTimes: Int
    /// 寄居蟹連這次一共來過幾次。這次沒搬進來是 nil。
    public let crabTimes: Int?

    public init(result: WeeklyBidResult, fishTimes: Int, crabTimes: Int?) {
        self.result = result
        self.fishTimes = fishTimes
        self.crabTimes = crabTimes
    }

    /// 這種魚第一次來。
    public var isNewFish: Bool { fishTimes == 1 }
    /// 喊的金額還剩多少。超過了是 0。
    public var left: Int { max(0, result.bid.limit - result.spent) }
    /// 比喊的金額多花多少。沒超過是 0。
    public var over: Int { max(0, result.spent - result.bid.limit) }
}

extension WeeklyBidRules {
    /// 沒守住時搬進來的寄居蟹（Fish 的代號）。
    static let hermitCrab = "F02"

    /// 揭曉，連水族館要跟著變的一起做完：第一次沒守住，寄居蟹算來過一次，次數和住下來都照晚上來的魚算。
    /// 還不能揭曉回 nil，什麼都不動。
    public static func reveal(
        in state: inout AquariumState, _ input: WeeklyBidInput, params: WeeklyBidParams = .standard,
        aquarium: AquariumParams = .standard
    ) -> WeeklyBidReveal? {
        guard let result = reveal(&state.bids, input, params: params) else { return nil }
        var crabTimes: Int?
        if result.bringsHermitCrab, let crab = Fish.named(hermitCrab) {
            crabTimes = AquariumNight.record(crab, on: input.today, state: &state, params: aquarium).times
        }
        let fishTimes: Int = result.fish.map { state.bids.fishCounts[$0] ?? 0 } ?? 0
        return WeeklyBidReveal(result: result, fishTimes: fishTimes, crabTimes: crabTimes)
    }

    /// 再記一筆 amount 之後，這週還剩多少。負的是超過。
    /// 這一筆不會算進喊價的話是 nil：不是喊的那一組、日期不在那一週、不是喊的那一本帳。
    /// editing 是正在改的那一筆：它原本的金額已經算在 progress 裡，先拿掉再加新的，不會扣兩次。
    /// 固定支出自動記的、一次性的，改了也不算進喊價，一樣是 nil。
    public static func left(
        adding amount: Int, to category: TxCategory, on day: String, ledger: UUID, editing old: Txn? = nil,
        progress: WeeklyBidProgress, book: CategoryBook, days: Days
    ) -> Int? {
        let bid = progress.bid
        let end = days.adding(days: 6, to: bid.weekStart)
        guard ledger == bid.ledgerId, WeeklyBidGroup.of(category) == bid.group,
              day >= bid.weekStart, day <= end else { return nil }
        var spent = progress.spent
        if let old {
            guard old.fixed == nil, !old.isOneOff else { return nil }
            let wasCounted = isCounted(old) && old.belongs(to: bid.ledgerId)
                && old.occurredOn >= bid.weekStart && old.occurredOn <= end
                && WeeklyBidGroup.of(book.category(of: old)) == bid.group
            if wasCounted { spent -= old.amount }
        }
        return bid.limit - spent - amount
    }
}

extension WeeklyBidProgress {
    /// 那一缸的水剩百分之幾（0 到 100），剩下的錢佔喊的金額多少。
    public var waterPercent: Int {
        guard bid.limit > 0 else { return 0 }
        return min(100, left * 100 / bid.limit)
    }
}

/// 喊價才會來的一種魚。
public struct WeeklyBidFish: Identifiable, Hashable, Sendable {
    /// B01 到 B13。
    public let id: String
    /// 喊哪一組、哪一級會來。藍鯨（一個月守住 3 週）兩個都是 nil。
    public let group: WeeklyBidGroup?
    public let level: WeeklyBidLevel?

    /// 一格幾顆像素：小 32、中 48、大 64、藍鯨 96。要跟 design/aquarium/make_bid_fish.py 的 CELL 一樣。
    public var pixelCell: Int {
        switch level {
        case .small: return 32
        case .medium: return 48
        case .large: return 64
        case .none: return 96
        }
    }

    /// 靜止圖、轉身圖在 Assets 裡的名字。
    public var imageName: String { "Fish-" + id }
    public var sheetName: String { "FishSheet-" + id }

    /// 13 種，照代號排。
    public static let all: [WeeklyBidFish] = {
        var list: [WeeklyBidFish] = []
        for group in WeeklyBidGroup.allCases {
            for level in WeeklyBidLevel.allCases {
                list.append(WeeklyBidFish(id: group.fish(level), group: group, level: level))
            }
        }
        list.append(WeeklyBidFish(id: WeeklyBidParams.standard.bonusFish, group: nil, level: nil))
        return list
    }()

    /// 用代號找。不認得的回 nil。
    public static func named(_ id: String) -> WeeklyBidFish? {
        all.first { $0.id == id }
    }
}

// MARK: - 照原本的

extension WeeklyBidRules {
    /// 問要不要改喊時選了照原本的。跟改喊一樣一週一次，選了就不再問。現在不能改就什麼都不動，回傳 false。
    @discardableResult
    public static func keep(
        state: inout WeeklyBidState, _ input: WeeklyBidInput, params: WeeklyBidParams = .standard
    ) -> Bool {
        guard var bid = state.current, !changeLevels(state: state, input, params: params).isEmpty else { return false }
        bid.keptOn = input.today
        state.current = bid
        return true
    }
}
