import Foundation

// 空地（docs/經營成本與設施-規劃-2026-12-30.md 第二段）：每間開了的館有一塊，蓋紀念品店、小吃部、休息區其中一樣。
//   紀念品店賣貝殼、小吃部賣海藻，自選材料哪一種貨都能當。貨要玩家自己補，有上限。
//   開館而且有貨的那天，店用掉一天份的貨，照那天賣的門票多賣一筆（MuseumBill.lots）。
//   沒貨或休館：沒有這一筆，不耗貨、不罰，貨不會壞。
//   休息區不用貨：每一間店多賣一點，自己也讓門票多一點。
//   改蓋別種：付蓋的時候一半的門票，等級留著，店裡剩的貨退回手上。
// 開始有開銷（修好 3 個缸）以後才能蓋。數值在 MuseumParams，跟試玩版一樣，MuseumGoldenTests 會逐步比對。

/// 下一樣跟空地有關的目標：蓋一塊空地，或把蓋好的升一級。
public struct MuseumLotGoal: Hashable, Sendable {
    /// 第幾館的空地（0 是淺海館）。
    public let hall: Int
    /// 現在蓋的是哪一種。nil 是還沒蓋，要玩家選。
    public let kind: MuseumLotKind?
    /// 做完是幾級。蓋好是 1 級。
    public let level: Int
    public let price: MuseumPrice
    /// 現在有幾張門票，等著收的也算（跟 MuseumGoal 一樣，所以要先收門票才付得起）。
    public let tickets: Int
    public let shortTickets: Int
    /// 材料還差幾份，四種和自選都算進去了。
    public let shortMaterials: Int

    /// 都夠了，可以按。
    public var isReady: Bool { shortTickets == 0 && shortMaterials == 0 }
}

/// 主線（修缸、開館）旁邊那張「下一樣」的卡：升設施、空地，或是請人和培訓。
public enum MuseumSideGoal: Hashable, Sendable {
    case facility(MuseumFacilityGoal)
    case lot(MuseumLotGoal)
    /// 請一位員工（level 是 1），或把在職的培訓一級。只收門票。
    case staff(MuseumStaffGoal)

    public var price: MuseumPrice {
        switch self {
        case let .facility(goal): return goal.price
        case let .lot(goal): return goal.price
        case let .staff(goal): return goal.price
        }
    }

    /// 現在有幾張門票，等著收的也算。
    public var tickets: Int {
        switch self {
        case let .facility(goal): return goal.tickets
        case let .lot(goal): return goal.tickets
        case let .staff(goal): return goal.tickets
        }
    }

    public var shortTickets: Int { max(0, price.tickets - tickets) }

    public var shortMaterials: Int {
        switch self {
        case let .facility(goal): return goal.shortMaterials
        case let .lot(goal): return goal.shortMaterials
        case .staff: return 0
        }
    }

    public var isReady: Bool { shortTickets == 0 && shortMaterials == 0 }
}

extension MuseumRules {
    // MARK: - 蓋、改蓋、升級

    /// 空地能不能用了：開始有開銷（修好 3 個缸）以後才能蓋。
    public static func lotsAreOpen(_ state: MuseumState, params: MuseumParams = .standard) -> Bool {
        MuseumCosts.isCharging(state, params: params)
    }

    /// 在這間館的空地上蓋要多少，三種都一樣。館還沒開、已經蓋了是 nil。
    public static func lotBuildPrice(
        at hall: Int, state: MuseumState, params: MuseumParams = .standard
    ) -> MuseumPrice? {
        guard state.lots.indices.contains(hall), state.lots[hall] == nil,
              params.lotBuild.indices.contains(hall) else { return nil }
        return params.lotBuild[hall]
    }

    /// 現在蓋不蓋得起：空地能用了、這塊還沒蓋，手上的門票和材料都夠。等著收的門票不算。
    public static func canBuildLot(at hall: Int, state: MuseumState, params: MuseumParams = .standard) -> Bool {
        guard lotsAreOpen(state, params: params),
              let price = lotBuildPrice(at: hall, state: state, params: params) else { return false }
        return state.tickets >= price.tickets && payment(price.materials, of: nil, from: state).short == 0
    }

    /// 在這塊空地上蓋一樣。蓋好是 1 級，店裡還沒有貨。不能蓋就不動。
    @discardableResult
    public static func buildLot(
        _ kind: MuseumLotKind, at hall: Int, state: inout MuseumState, params: MuseumParams = .standard
    ) -> Bool {
        guard lotsAreOpen(state, params: params),
              let price = lotBuildPrice(at: hall, state: state, params: params),
              pay(price, of: nil, from: &state, params: params) else { return false }
        state.lots[hall] = MuseumLot(kind: kind)
        return true
    }

    /// 這塊地改蓋別種要幾張門票：蓋的時候門票價的一半，不收材料。還沒蓋是 nil。
    public static func lotChangeTickets(
        at hall: Int, state: MuseumState, params: MuseumParams = .standard
    ) -> Int? {
        guard state.lot(at: hall) != nil, params.lotBuild.indices.contains(hall) else { return nil }
        return MuseumIncome.rounded(params.lotBuild[hall].tickets * params.lotChangePercent)
    }

    /// 改蓋的時候，店裡剩的貨退回幾份材料（退的是這間店賣的那一種）。不滿一份的算一份，貨不會白白不見。
    public static func lotRefund(at hall: Int, state: MuseumState, params: MuseumParams = .standard) -> Int {
        guard let lot = state.lot(at: hall), lot.kind.isShop else { return 0 }
        let days = max(1, params.shopDays(of: lot.kind, level: lot.level))
        return (lot.stock + days - 1) / days
    }

    /// 現在能不能改成這一種：已經蓋了、不是同一種、手上的門票夠。
    public static func canChangeLot(
        to kind: MuseumLotKind, at hall: Int, state: MuseumState, params: MuseumParams = .standard
    ) -> Bool {
        guard let lot = state.lot(at: hall), lot.kind != kind,
              let tickets = lotChangeTickets(at: hall, state: state, params: params) else { return false }
        return state.tickets >= tickets
    }

    /// 改蓋別種。等級留著，店裡剩的貨先退回手上，新的店從沒貨開始。不能改就不動。
    @discardableResult
    public static func changeLot(
        to kind: MuseumLotKind, at hall: Int, state: inout MuseumState, params: MuseumParams = .standard
    ) -> Bool {
        guard canChangeLot(to: kind, at: hall, state: state, params: params), let lot = state.lot(at: hall),
              let tickets = lotChangeTickets(at: hall, state: state, params: params) else { return false }
        if let goods = lot.kind.goods {
            state.mats[goods] = MuseumLimit.clamp(state.mats[goods] + lotRefund(at: hall, state: state, params: params))
        }
        state.tickets -= tickets
        state.lots[hall] = MuseumLot(kind: kind, level: lot.level)
        return true
    }

    /// 這塊地上蓋的升下一級要多少，照空地在第幾館，三種都一樣。還沒蓋、滿級是 nil。
    public static func lotUpgradePrice(
        at hall: Int, state: MuseumState, params: MuseumParams = .standard
    ) -> MuseumPrice? {
        guard let lot = state.lot(at: hall), params.lotUpgrade.indices.contains(lot.level - 1),
              params.lotUpgrade[lot.level - 1].indices.contains(hall) else { return nil }
        return params.lotUpgrade[lot.level - 1][hall]
    }

    /// 現在升不升得起：還沒滿級，手上的門票和材料都夠。等著收的門票不算。
    public static func canUpgradeLot(at hall: Int, state: MuseumState, params: MuseumParams = .standard) -> Bool {
        guard let price = lotUpgradePrice(at: hall, state: state, params: params) else { return false }
        return state.tickets >= price.tickets && payment(price.materials, of: nil, from: state).short == 0
    }

    /// 升一級。材料哪一種都收。滿級、門票或材料不夠都不動。
    @discardableResult
    public static func upgradeLot(at hall: Int, state: inout MuseumState, params: MuseumParams = .standard) -> Bool {
        guard let price = lotUpgradePrice(at: hall, state: state, params: params),
              pay(price, of: nil, from: &state, params: params) else { return false }
        state.lots[hall]?.level += 1
        return true
    }

    // MARK: - 補貨

    /// 這間店還放得下幾份貨。休息區、還沒蓋都是 0。
    public static func restockRoom(at hall: Int, state: MuseumState, params: MuseumParams = .standard) -> Int {
        guard let lot = state.lot(at: hall), lot.kind.isShop else { return 0 }
        let days = max(1, params.shopDays(of: lot.kind, level: lot.level))
        return max(0, (params.shopRoom(of: lot.kind, level: lot.level) - lot.stock) / days)
    }

    /// 現在最多補得了幾份：看放不放得下，也看手上這一種材料加自選有幾份。
    public static func restockable(at hall: Int, state: MuseumState, params: MuseumParams = .standard) -> Int {
        guard let goods = state.lot(at: hall)?.kind.goods else { return 0 }
        return min(restockRoom(at: hall, state: state, params: params), state.mats[goods] + state.free)
    }

    /// 補貨：把手上的材料放進店裡，回傳真的放進去幾份。先用這間店賣的那一種，沒有才用自選。
    /// 放不下、沒材料就少放或不放，不會多扣。
    @discardableResult
    public static func restock(
        at hall: Int, items: Int = 1, state: inout MuseumState, params: MuseumParams = .standard
    ) -> Int {
        guard let lot = state.lot(at: hall), let goods = lot.kind.goods else { return 0 }
        let count = min(max(items, 0), restockable(at: hall, state: state, params: params))
        guard count > 0, pay(MuseumPrice(materials: count, tickets: 0), of: goods, from: &state, params: params) else {
            return 0
        }
        state.lots[hall]?.stock += count * params.shopDays(of: lot.kind, level: lot.level)
        return count
    }
}

extension MuseumIncome {
    // MARK: - 店和休息區多賣的

    /// 全館的休息區讓每一間店多賣百分之幾。有幾間就加幾次。
    public static func loungeBoost(_ state: MuseumState, params: MuseumParams = .standard) -> Int {
        state.lots.reduce(0) { (sum: Int, lot: MuseumLot?) -> Int in
            guard let lot, lot.kind == .lounge else { return sum }
            return sum + params.loungeBoost(level: lot.level)
        }
    }

    /// 那天賣了 tickets 張門票的話，這一種、這一級多賣幾張。店算的是有貨的樣子，全館休息區的加成也算進去。
    /// 畫面要寫「蓋了會多賣幾張」「升級後多賣幾張」用這個。
    public static func lotSale(
        of kind: MuseumLotKind, level: Int, tickets: Int, state: MuseumState, params: MuseumParams = .standard
    ) -> Int {
        guard kind.isShop else { return rounded(tickets * params.loungeOwn(level: level)) }
        let boosted = 100 + loungeBoost(state, params: params)
        return max(0, (tickets * params.shopPercent(of: kind, level: level) * boosted + 5000) / 10000)
    }

    /// 那天賣了 tickets 張門票的話，每間館的空地各多賣幾張，照館的順序。還沒蓋、店沒貨是 0。
    public static func lotSales(_ state: MuseumState, tickets: Int, params: MuseumParams = .standard) -> [Int] {
        state.lots.map { lot -> Int in
            guard let lot, !(lot.kind.isShop && lot.stock <= 0) else { return 0 }
            return lotSale(of: lot.kind, level: lot.level, tickets: tickets, state: state, params: params)
        }
    }

    /// 一份貨換幾張門票：照現在的擺法和這種客人，這間店一份貨開張的那幾天一共多賣幾張。
    /// 畫面寫「一份貝殼換 18 張門票」用這個。休息區、還沒蓋是 0。
    public static func ticketsPerItem(
        at hall: Int, state: MuseumState, guest: MuseumGuest, params: MuseumParams = .standard
    ) -> Int {
        guard let lot = state.lot(at: hall), lot.kind.isShop else { return 0 }
        let sold = takings(state, guest: guest, params: params).total
        return lotSale(of: lot.kind, level: lot.level, tickets: sold, state: state, params: params)
            * params.shopDays(of: lot.kind, level: lot.level)
    }
}

extension MuseumGoal {
    /// 下一樣空地的事：有空地還沒蓋就是蓋（館小的先），都蓋了就是升級裡門票最便宜的。沒有是 nil。
    public static func nextLot(_ state: MuseumState, params: MuseumParams = .standard) -> MuseumLotGoal? {
        let tickets = state.tickets + state.due
        func goal(_ hall: Int, _ lot: MuseumLot?, _ price: MuseumPrice) -> MuseumLotGoal {
            MuseumLotGoal(
                hall: hall, kind: lot?.kind, level: (lot?.level ?? 0) + 1, price: price, tickets: tickets,
                shortTickets: max(0, price.tickets - tickets),
                shortMaterials: MuseumRules.payment(price.materials, of: nil, from: state).short
            )
        }
        if MuseumRules.lotsAreOpen(state, params: params) {
            for hall in state.lots.indices {
                if let price = MuseumRules.lotBuildPrice(at: hall, state: state, params: params) {
                    return goal(hall, nil, price)
                }
            }
        }
        var best: MuseumLotGoal?
        for hall in state.lots.indices {
            guard let price = MuseumRules.lotUpgradePrice(at: hall, state: state, params: params) else { continue }
            if let held = best, held.price.tickets <= price.tickets { continue }
            best = goal(hall, state.lots[hall], price)
        }
        return best
    }

    /// 主線旁邊那張「下一樣」的卡：有空地還沒蓋先提這個；都蓋了，就拿設施、空地升級、請人和培訓裡門票最便宜的
    /// （一樣便宜先提設施，再來空地，最後員工）。都做完了是 nil。
    /// 只問設施的 nextFacility 還在，售票亭、過濾機房的視窗照用；只問員工的是 nextStaff。
    public static func nextSide(_ state: MuseumState, params: MuseumParams = .standard) -> MuseumSideGoal? {
        let lot = nextLot(state, params: params)
        if let lot, lot.kind == nil { return .lot(lot) }
        var best = nextFacility(state, params: params).map { MuseumSideGoal.facility($0) }
        if let lot, best.map({ lot.price.tickets < $0.price.tickets }) ?? true { best = .lot(lot) }
        if let staff = nextStaff(state, params: params),
           best.map({ staff.price.tickets < $0.price.tickets }) ?? true {
            best = .staff(staff)
        }
        return best
    }
}
