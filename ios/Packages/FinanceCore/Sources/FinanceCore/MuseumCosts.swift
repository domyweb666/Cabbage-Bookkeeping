import Foundation

// 開館那天的開銷：飼料、水電（docs/經營成本與設施-規劃-2026-12-30.md 第一段）和薪水（第三段，MuseumStaff.swift）。
// 三條不能破的規則：
//   1. 只有開館的那天（有記帳或按過「今天沒花錢」）才有開銷，休館完全不扣。
//   2. 開銷只從那天賣的門票（加店賣的）裡扣，最多扣到 0。存起來的、還沒收的門票都不動，不會變成負的，也不會留到隔天。
//   3. 修好的缸不到 3 個（MuseumParams.costFromTanks）沒有開銷。
// 數值跟試玩版（design/takeover-proto-1227/index.html）一樣，MuseumGoldenTests 會逐步比對，要調兩邊一起改。

/// 一天的結算單：賣了多少門票、店多賣多少、扣了哪些開銷、實收多少。
/// 畫面照這個順序列：門票（tickets）、店和休息區多賣的（lots，一塊空地一行）、飼料、水電、薪水、實收。
public struct MuseumBill: Hashable, Sendable {
    /// 門票是怎麼賣出來的，還沒扣開銷。
    public let takings: MuseumTakings
    /// 每間館的空地那天多賣幾張，照館的順序（對 state.lots）。還沒蓋、店沒貨是 0。
    public let lots: [Int]
    /// 扣的飼料。
    public let feed: Int
    /// 扣的水電。
    public let power: Int
    /// 扣的薪水，在職的員工加起來。排在飼料、水電後面扣。
    public let salary: Int
    /// 採購員那天幫每間館的店補了幾份貨，照館的順序。沒請、不用補都是 0。
    public let restocked: [Int]
    /// 開銷比門票多的時候，沒扣到的那些。不用補，隔天也不會再算。
    public let waived: Int
    /// 售票員換日時幫忙收進來幾張（含以前留著沒收的）。沒請售票員、只是預估的結算單都是 0。
    public internal(set) var collected = 0

    /// 客人買的門票（含售票亭多賣的），不含店賣的。
    public var tickets: Int { takings.total }
    /// 店和休息區多賣的，全部加起來。
    public var shop: Int { lots.reduce(0, +) }
    /// 那天一共賣了幾張：門票加店賣的，還沒扣開銷。
    public var gross: Int { takings.total + shop }
    /// 開銷加起來。
    public var costs: Int { feed + power + salary }
    /// 實收：門票扣掉開銷，最少是 0。
    public var net: Int { gross - costs }
}

public enum MuseumCosts {
    /// 現在有沒有開銷：修好的缸到 3 個了才有。
    public static func isCharging(_ state: MuseumState, params: MuseumParams = .standard) -> Bool {
        state.tankCount >= params.costFromTanks
    }

    /// 開館一天要多少飼料。魚越多、越大吃越多；不滿一張的零頭不收。還沒有開銷是 0。
    /// 這是照現在的樣子該付的，那天門票不夠就只扣到 0（看 MuseumBill）。
    /// 已經算進飼育員省的。
    public static func feed(_ state: MuseumState, params: MuseumParams = .standard) -> Int {
        feed(state, keeperLevel: state.duty(of: .keeper), params: params)
    }

    /// 飼育員是這一級的話（0 是沒請），飼料是多少。畫面要寫「請了以後飼料變成幾張」用這個。
    public static func feed(_ state: MuseumState, keeperLevel: Int, params: MuseumParams = .standard) -> Int {
        guard isCharging(state, params: params) else { return 0 }
        var tenths = 0
        for tank in state.sites.compactMap({ $0 }) {
            // 這一版不認得的魚不算，牠也不算人氣。
            for fish in tank.fish.compactMap({ MuseumFish.named($0) }) {
                tenths += params.feedTenths(of: fish.size)
            }
        }
        return tenths * (100 - params.keeperPercent(level: keeperLevel)) / 1000
    }

    /// 開館一天要多少水電，已經算進過濾機房省的。缸越多、越大耗越多，越後面的館越耗；不滿一張的零頭不收。
    public static func power(_ state: MuseumState, params: MuseumParams = .standard) -> Int {
        power(state, filterLevel: state.filterLevel, params: params)
    }

    /// 過濾機房是這一級的話，水電是多少。畫面要寫「升級後水電變成幾張」用這個。
    public static func power(_ state: MuseumState, filterLevel: Int, params: MuseumParams = .standard) -> Int {
        guard isCharging(state, params: params) else { return 0 }
        var tenths = 0
        for tank in state.sites.compactMap({ $0 }) {
            let units = params.powerUnits[min(tank.level, params.powerUnits.count - 1)]
            tenths += units * params.powerHallTenths[min(tank.hall, params.powerHallTenths.count - 1)]
        }
        return tenths * (100 - params.percent(of: .filter, level: filterLevel)) / 1000
    }
}

extension MuseumIncome {
    /// 現在這樣擺，這種客人來的那天的結算單。換日（settle）用的是同一份。
    /// 店有貨才算它賣的；採購員會補的那幾間也算有貨。先扣飼料、再扣水電、最後扣薪水，那天賣的扣完就停。
    public static func bill(
        _ state: MuseumState, guest: MuseumGuest, params: MuseumParams = .standard
    ) -> MuseumBill {
        var stocked = state
        let restocked = MuseumRules.runBuyer(&stocked, params: params)
        return slip(stocked, guest: guest, restocked: restocked, params: params)
    }

    /// 採購員已經補過貨的樣子（restocked 是他補了幾份），算出結算單。
    static func slip(
        _ state: MuseumState, guest: MuseumGuest, restocked: [Int], params: MuseumParams
    ) -> MuseumBill {
        let takings = Self.takings(state, guest: guest, params: params)
        let owedFeed = MuseumCosts.feed(state, params: params)
        let owedPower = MuseumCosts.power(state, params: params)
        let owedSalary = MuseumCosts.salary(state, params: params)
        let lots = lotSales(state, tickets: takings.total, params: params)
        let gross = takings.total + lots.reduce(0, +)
        let feed = min(gross, owedFeed)
        let power = min(gross - feed, owedPower)
        let salary = min(gross - feed - power, owedSalary)
        return MuseumBill(
            takings: takings, lots: lots, feed: feed, power: power, salary: salary, restocked: restocked,
            waived: owedFeed + owedPower + owedSalary - feed - power - salary
        )
    }
}
