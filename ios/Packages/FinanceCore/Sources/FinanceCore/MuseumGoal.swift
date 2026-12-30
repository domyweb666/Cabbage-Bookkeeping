import Foundation

// 下一個目標：還有空的缸就修缸，都修好了就開下一館。今天卡和記一筆那一行都問這裡。
// 開館布置和升星不排在這裡，它們各有自己的卡（MuseumTakeover.setup、starNeeds）。
// 售票亭、過濾機房也另外問：MuseumGoal.nextFacility（MuseumFacility.swift）。

/// 下一個目標，還差多少。
public enum MuseumGoal: Hashable, Sendable {
    /// 把第 site 個缸位修成 kind。材料只算同一種，自選的不算進去（要玩家自己選才補）。
    case build(kind: MuseumKind, site: Int, shortMaterials: Int, shortTickets: Int)
    /// 缸都修好了，開第 hall 館（0 是淺海館，跟 MuseumParams.halls 的順序一樣）。開館看星等和門票，不收材料。
    case openHall(hall: Int, shortStars: Int, shortTickets: Int)
    /// 五個館都開了，缸也都修好了。
    case done

    /// 都夠了，可以按。門票含還沒收的，所以要先收門票才付得起。
    public var isReady: Bool {
        switch self {
        case let .build(_, _, materials, tickets):
            return materials == 0 && tickets == 0
        case let .openHall(_, stars, tickets):
            return stars == 0 && tickets == 0
        case .done:
            return false
        }
    }

    /// 四種缸裡挑同種材料缺最少的，一樣少拿排前面的。等著收的門票也算有。
    public static func next(_ state: MuseumState, params: MuseumParams = .standard) -> MuseumGoal {
        let tickets = state.tickets + state.due
        if let site = state.sites.firstIndex(where: { $0 == nil }),
           let price = MuseumRules.buildPrice(at: site, state: state, params: params) {
            var pick = MuseumKind.food
            var least = Int.max
            for kind in MuseumKind.allCases {
                let short = MuseumRules.payment(price.materials, of: kind, from: state, fills: false).short
                if short < least {
                    pick = kind
                    least = short
                }
            }
            return .build(
                kind: pick, site: site, shortMaterials: least, shortTickets: max(0, price.tickets - tickets)
            )
        }
        guard let price = MuseumRules.nextHallPrice(state, params: params),
              let stars = MuseumRules.nextHallStars(state, params: params) else { return .done }
        return .openHall(
            hall: state.halls, shortStars: max(0, stars - MuseumTakeover.stars(state, params: params)),
            shortTickets: max(0, price.tickets - tickets)
        )
    }
}
