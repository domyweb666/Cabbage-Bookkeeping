import Foundation

// 可以升級的設施：售票亭（門票變多）、過濾機房（水電變少），全館各一座，各 0 到 3 級。
// 後面四樣（飼料間、導覽板、繁殖室、表演池）也走這一套價錢和升級，各自的效果在 MuseumLate.swift。
// 用門票和材料升級，材料哪一種都收：先從手上最多的那一種拿，都沒了才用自選。
// 價錢和效果在 MuseumParams（facilityPrice、facilityPercent）。

/// 下一樣設施，還差多少。
public struct MuseumFacilityGoal: Hashable, Sendable {
    public let facility: MuseumFacility
    /// 升完是幾級。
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

extension MuseumRules {
    /// 這樣設施升下一級要多少。滿級是 nil。
    public static func facilityPrice(
        _ facility: MuseumFacility, state: MuseumState, params: MuseumParams = .standard
    ) -> MuseumPrice? {
        guard let steps = params.facilityPrice[facility] else { return nil }
        let level = state.level(of: facility)
        return steps.indices.contains(level) ? steps[level] : nil
    }

    /// 這樣設施現在的效果是百分之幾：售票亭是門票多幾成，過濾機房是水電少幾成。
    public static func facilityPercent(
        _ facility: MuseumFacility, state: MuseumState, params: MuseumParams = .standard
    ) -> Int {
        params.percent(of: facility, level: state.level(of: facility))
    }

    /// 現在升不升得起：能蓋了（facilityIsOpen）、還沒滿級，手上的門票和材料都夠。等著收的門票不算，要先收。
    public static func canUpgradeFacility(
        _ facility: MuseumFacility, state: MuseumState, params: MuseumParams = .standard
    ) -> Bool {
        guard facilityIsOpen(facility, state: state, params: params),
              let price = facilityPrice(facility, state: state, params: params) else { return false }
        return state.tickets >= price.tickets && payment(price.materials, of: nil, from: state).short == 0
    }

    /// 升一級。還不能蓋、滿級、門票或材料不夠都不動。
    @discardableResult
    public static func upgradeFacility(
        _ facility: MuseumFacility, state: inout MuseumState, params: MuseumParams = .standard
    ) -> Bool {
        guard facilityIsOpen(facility, state: state, params: params),
              let price = facilityPrice(facility, state: state, params: params),
              pay(price, of: nil, from: &state, params: params) else { return false }
        switch facility {
        case .booth: state.boothLevel += 1
        case .filter: state.filterLevel += 1
        case .pantry: state.pantryLevel += 1
        case .board: state.boardLevel += 1
        case .nursery: state.nurseryLevel += 1
        case .pool: state.poolLevel += 1
        }
        return true
    }
}

extension MuseumGoal {
    /// 下一樣設施：還沒滿級的裡面，門票最便宜的那一樣（一樣便宜拿排前面的）。都滿級了是 nil。
    /// 還沒有水電的時候（沒升過濾機房也是 0 張）不推過濾機房，升了也沒有東西可以省。
    /// 還不能蓋的（館數不夠）不提；飼料間要省得回來才提（MuseumCosts.pantryIsWorth）。
    /// 跟 next 分開問：修缸、開館是主線，這個是旁邊那張「下一樣設施 180／300 張」的卡。
    public static func nextFacility(
        _ state: MuseumState, params: MuseumParams = .standard
    ) -> MuseumFacilityGoal? {
        let tickets = state.tickets + state.due
        var best: MuseumFacilityGoal?
        for facility in MuseumFacility.allCases {
            guard let price = MuseumRules.facilityPrice(facility, state: state, params: params) else { continue }
            guard MuseumRules.facilityIsOpen(facility, state: state, params: params) else { continue }
            if facility == .filter, MuseumCosts.power(state, filterLevel: 0, params: params) == 0 { continue }
            if facility == .pantry, !MuseumCosts.pantryIsWorth(state, params: params) { continue }
            if let held = best, held.price.tickets <= price.tickets { continue }
            best = MuseumFacilityGoal(
                facility: facility, level: state.level(of: facility) + 1, price: price, tickets: tickets,
                shortTickets: max(0, price.tickets - tickets),
                shortMaterials: MuseumRules.payment(price.materials, of: nil, from: state).short
            )
        }
        return best
    }
}
