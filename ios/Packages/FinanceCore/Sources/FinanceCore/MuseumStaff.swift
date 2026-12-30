import Foundation

// 員工（docs/經營成本與設施-規劃-2026-12-30.md 第三段）：售票員、飼育員、導覽員、採購員，全館各一位，1 到 3 級。
//   售票員：開館那天換日時幫忙把門票收進來（不用自己按收門票），門票也多賣一點。
//           多賣的百分比跟售票亭的先加起來再算一次，不會乘兩次。
//   飼育員：飼料變少。
//   導覽員：今天的客人想看的缸，除了招牌缸，再多帶幾個對得上的（人氣高的先），每個照那一缸的人氣多賣一份。
//   採購員：開館那天有店沒貨，從手上的材料補一份（只用那間店賣的那一種，自選材料不動），照館的順序。
//           手上沒有那種材料就不補，不會憑空變出貨。
//   薪水：每位在職的員工每個開館日一筆，排在飼料、水電後面，從那天賣的裡面扣，扣到 0 為止。休館不扣。
//   請人、培訓只收門票。開到第 2 館（MuseumParams.staffFromHalls）以後才能請。
//   請走：隨時可以，不退門票，馬上沒有效果也不用付薪水。等級留著，請回來要再付一次請人的門票。
// 數值在 MuseumParams，跟試玩版一樣，MuseumGoldenTests 會逐步比對。

/// 下一樣跟員工有關的目標：請一位，或把在職的培訓一級。
public struct MuseumStaffGoal: Hashable, Sendable {
    public let kind: MuseumStaffKind
    /// 做完是幾級。1 是請人，2、3 是培訓。
    public let level: Int
    /// 只收門票，materials 一直是 0。
    public let price: MuseumPrice
    /// 現在有幾張門票，等著收的也算（跟 MuseumGoal 一樣，所以要先收門票才付得起）。
    public let tickets: Int
    public let shortTickets: Int

    /// 是請人，不是培訓。
    public var isHire: Bool { level <= 1 }
    /// 都夠了，可以按。
    public var isReady: Bool { shortTickets == 0 }
}

extension MuseumRules {
    // MARK: - 請人、培訓、請走

    /// 能不能請人了：開到第 2 館以後。
    public static func staffIsOpen(_ state: MuseumState, params: MuseumParams = .standard) -> Bool {
        state.halls >= params.staffFromHalls
    }

    /// 請這一位要多少（請走以後請回來也是這個價錢）。還不能請人、已經在職是 nil。
    public static func hirePrice(
        _ kind: MuseumStaffKind, state: MuseumState, params: MuseumParams = .standard
    ) -> MuseumPrice? {
        guard staffIsOpen(state, params: params), !state.staff[kind].isHired,
              let tickets = params.staffHire[kind] else { return nil }
        return MuseumPrice(materials: 0, tickets: tickets)
    }

    /// 現在請不請得起：能請人了、還沒在職，手上的門票夠。等著收的門票不算。
    public static func canHire(
        _ kind: MuseumStaffKind, state: MuseumState, params: MuseumParams = .standard
    ) -> Bool {
        guard let price = hirePrice(kind, state: state, params: params) else { return false }
        return state.tickets >= price.tickets
    }

    /// 請一位。第一次請是 1 級，請走過的回來是原本的等級。不能請就不動。
    @discardableResult
    public static func hire(
        _ kind: MuseumStaffKind, state: inout MuseumState, params: MuseumParams = .standard
    ) -> Bool {
        guard let price = hirePrice(kind, state: state, params: params),
              pay(price, of: nil, from: &state, params: params) else { return false }
        state.staff[kind].level = max(1, state.staff[kind].level)
        state.staff[kind].isHired = true
        return true
    }

    /// 這一位培訓到下一級要多少。沒在職、滿級是 nil。
    public static func trainPrice(
        _ kind: MuseumStaffKind, state: MuseumState, params: MuseumParams = .standard
    ) -> MuseumPrice? {
        let one = state.staff[kind]
        guard one.isHired, let steps = params.staffTrain[kind], steps.indices.contains(one.level - 1) else {
            return nil
        }
        return MuseumPrice(materials: 0, tickets: steps[one.level - 1])
    }

    /// 現在培訓得起嗎：在職、還沒滿級，手上的門票夠。等著收的門票不算。
    public static func canTrain(
        _ kind: MuseumStaffKind, state: MuseumState, params: MuseumParams = .standard
    ) -> Bool {
        guard let price = trainPrice(kind, state: state, params: params) else { return false }
        return state.tickets >= price.tickets
    }

    /// 培訓一級。沒在職、滿級、門票不夠都不動。
    @discardableResult
    public static func train(
        _ kind: MuseumStaffKind, state: inout MuseumState, params: MuseumParams = .standard
    ) -> Bool {
        guard let price = trainPrice(kind, state: state, params: params),
              pay(price, of: nil, from: &state, params: params) else { return false }
        state.staff[kind].level += 1
        return true
    }

    /// 請走。不退門票，等級留著。本來就沒在職是 false。
    @discardableResult
    public static func dismiss(_ kind: MuseumStaffKind, state: inout MuseumState) -> Bool {
        guard state.staff[kind].isHired else { return false }
        state.staff[kind].isHired = false
        return true
    }

    // MARK: - 採購員

    /// 採購員今天會幫哪幾間店補貨：每間館的空地各補幾份（0 或 1），照館的順序。
    /// 只補沒貨的店，只用那間店賣的那一種材料，手上沒有就跳過；一天最多顧 buyerShops 間。
    public static func buyerPlan(_ state: MuseumState, params: MuseumParams = .standard) -> [Int] {
        var plan = Array(repeating: 0, count: state.lots.count)
        var left = params.buyerShops(level: state.duty(of: .buyer))
        var mats = state.mats
        for hall in state.lots.indices where left > 0 {
            guard let lot = state.lots[hall], let goods = lot.kind.goods, lot.stock <= 0, mats[goods] > 0 else {
                continue
            }
            mats[goods] -= 1
            plan[hall] = 1
            left -= 1
        }
        return plan
    }

    /// 照 buyerPlan 真的補：扣材料、店裡多一份貨。回傳每間館補了幾份。
    @discardableResult
    static func runBuyer(_ state: inout MuseumState, params: MuseumParams = .standard) -> [Int] {
        let plan = buyerPlan(state, params: params)
        for hall in plan.indices where plan[hall] > 0 {
            guard let lot = state.lots[hall], let goods = lot.kind.goods else { continue }
            state.mats[goods] -= plan[hall]
            state.lots[hall]?.stock += plan[hall] * params.shopDays(of: lot.kind, level: lot.level)
        }
        return plan
    }
}

extension MuseumCosts {
    /// 開館一天要付多少薪水：在職的每一位照等級加起來。沒請人是 0。
    /// 這是該付的，那天賣的扣完飼料、水電不夠，就只扣到 0（看 MuseumBill.salary）。
    public static func salary(_ state: MuseumState, params: MuseumParams = .standard) -> Int {
        MuseumStaffKind.allCases.reduce(0) { $0 + params.salary(of: $1, level: state.duty(of: $1)) }
    }
}

extension MuseumIncome {
    // MARK: - 導覽員

    /// 導覽員今天多帶客人去看哪幾個缸位：招牌缸以外、這種客人想看的，人氣高的先（一樣高拿排前面的）。
    /// 招牌缸有沒有對上都照帶。沒請導覽員是空的。
    public static func guidedSites(
        _ guest: MuseumGuest, state: MuseumState, params: MuseumParams = .standard
    ) -> [Int] {
        let count = params.guideTanks(level: state.duty(of: .guide))
        guard count > 0 else { return [] }
        let each = popularities(state, params: params)
        let wanted = state.sites.indices.filter { site in
            guard site != state.star, each[site] > 0, let tank = state.sites[site] else { return false }
            return wants(guest, tank: tank, params: params)
        }
        return Array(wanted.sorted { each[$0] != each[$1] ? each[$0] > each[$1] : $0 < $1 }.prefix(count))
    }

    /// 這種客人來的那天，每個缸位因為對上客人多賣幾張：招牌缸對上的、導覽員帶去的，各多賣一份那一缸的人氣。
    static func guestExtras(_ guest: MuseumGuest, state: MuseumState, params: MuseumParams = .standard) -> [Int] {
        let each = popularities(state, params: params)
        var extras = Array(repeating: 0, count: each.count)
        if starHits(guest, state: state, params: params), each.indices.contains(state.star) {
            extras[state.star] = each[state.star]
        }
        for site in guidedSites(guest, state: state, params: params) {
            extras[site] = each[site]
        }
        return extras
    }
}

extension MuseumGoal {
    /// 下一樣員工的事：還沒請過的（請人）和在職還沒滿級的（培訓）裡面，門票最便宜的，一樣便宜拿排前面的。
    /// 請走的不提，那是玩家自己決定的。還不能請人、都做完了是 nil。
    public static func nextStaff(_ state: MuseumState, params: MuseumParams = .standard) -> MuseumStaffGoal? {
        guard MuseumRules.staffIsOpen(state, params: params) else { return nil }
        let tickets = state.tickets + state.due
        var best: MuseumStaffGoal?
        for kind in MuseumStaffKind.allCases {
            let one = state.staff[kind]
            let price = one.level == 0
                ? MuseumRules.hirePrice(kind, state: state, params: params)
                : MuseumRules.trainPrice(kind, state: state, params: params)
            guard let price else { continue }
            if let held = best, held.price.tickets <= price.tickets { continue }
            best = MuseumStaffGoal(
                kind: kind, level: one.level + 1, price: price, tickets: tickets,
                shortTickets: max(0, price.tickets - tickets)
            )
        }
        return best
    }
}
