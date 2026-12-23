@testable import FinanceCore
import XCTest

/// 四種人各玩 365 天，走真的規則（記帳、按沒花錢、對帳、蓋缸、買魚、升級、開館、換招牌、收門票）。
/// 同樣的人在 golden.js 用 rules.js 也玩一遍，兩邊的開館日、剩下的材料、門票要一模一樣。
final class MuseumSimTests: XCTestCase {
    private struct Persona {
        let name: String
        /// 每天有多少機會記帳。
        let rate: Double
        /// 週日有多少機會對帳。
        let reconciles: Double
        /// 會不會排缸、配魚、換招牌。
        let isSmart: Bool
    }

    private static let personas = [
        Persona(name: "週二天", rate: 2.0 / 7.0, reconciles: 0.2, isSmart: true),
        Persona(name: "週五天", rate: 5.0 / 7.0, reconciles: 0.6, isSmart: true),
        Persona(name: "每天", rate: 1, reconciles: 1, isSmart: true),
        Persona(name: "週五天隨便擺", rate: 5.0 / 7.0, reconciles: 0.6, isSmart: false),
    ]
    private static let seeds: [UInt32] = [1, 2]

    /// 跟 golden.js 的 rng 同一個算法，種子一樣抽出來就一樣。
    private struct Dice {
        var seed: UInt32

        mutating func roll() -> Double {
            seed = seed &+ 0x6D2B_79F5
            var mixed = (seed ^ (seed >> 15)) &* (1 | seed)
            mixed = (mixed &+ ((mixed ^ (mixed >> 7)) &* (61 | mixed))) ^ mixed
            return Double(mixed ^ (mixed >> 14)) / 4_294_967_296
        }
    }

    private struct Year {
        let persona: Persona
        let days = Days.taipei
        let params = MuseumParams.standard
        var dice: Dice
        var state = MuseumState(openedOn: "2026-12-23")
        /// 第 2 到 5 館在第幾天開。
        var opened: [Int] = []
        /// 第幾天全部滿級，0 是還沒。
        var finished = 0
        /// 第 90、180、365 天手上剩幾份材料。
        var left: [Int] = []
        var popularityAt90 = 0

        init(_ persona: Persona, seed: UInt32) {
            self.persona = persona
            dice = Dice(seed: seed)
        }

        var popularity: Int { MuseumIncome.popularities(state).reduce(0, +) }

        func summary(seed: UInt32) -> String {
            func list(_ numbers: [Int]) -> String { numbers.map { String($0) }.joined(separator: ",") }
            return "\(seed) 開館\(list(opened)) 滿級\(finished) 剩\(list(left))"
                + " 人氣\(popularityAt90),\(popularity) 門票\(state.tickets)"
        }

        mutating func run() {
            for number in 1...365 {
                let today = days.adding(days: number - 1, to: "2026-12-23")
                if dice.roll() < persona.rate { live(today, number: number) }
                if finished == 0, state.halls == 5, state.sites.allSatisfy({ $0?.level == 2 }) { finished = number }
                if number == 90 { popularityAt90 = popularity }
                if [90, 180, 365].contains(number) { left.append(state.materials) }
            }
            // 最後一天的門票還沒換日，golden.js 也沒有收。
        }

        /// 有打開 app 的一天。
        mutating func live(_ today: String, number: Int) {
            MuseumIncome.settle(&state, today: today, days: days)
            MuseumIncome.collect(&state)
            if dice.roll() < 0.1 {
                MuseumRules.creditNoSpend(&state, today: today, days: days)
            } else {
                MuseumRules.creditEntries(&state, today: today, transactions: spend(today), days: days)
            }
            if number % 7 == 5, dice.roll() < persona.reconciles {
                MuseumRules.creditReconcile(&state, day: today, days: days)
            }
            let before = state.halls
            for _ in 0..<8 {
                guard step() else { break }
            }
            for _ in before..<state.halls { opened.append(number) }
            if persona.isSmart { pickStar(for: MuseumIncome.guest(on: today, state: state, days: days)) }
        }

        /// 今天記一到四筆，吃喝最多。
        mutating func spend(_ today: String) -> [Txn] {
            let shares: [(Double, String)] = [(0.52, "飲食"), (0.67, "交通"), (0.77, "娛樂"), (0.85, "購物")]
            let noon = days.date(of: today) ?? Date(timeIntervalSince1970: 0)
            var rows: [Txn] = []
            for index in 0..<(1 + Int(dice.roll() * 4)) {
                let roll = dice.roll()
                let name = shares.first { roll < $0.0 }?.1 ?? "居住"
                rows.append(Txn(
                    fields: TxnFields(
                        type: .expense, amount: 100, occurredOn: today, categoryId: Categories.named(name).id
                    ),
                    createdAt: noon.addingTimeInterval(Double(index)), timeZone: "Asia/Taipei"
                ))
            }
            return rows
        }

        /// 做一件事：先蓋缸或開館，再買魚，再放沉船，材料有多才升級。沒事可做是 false。
        mutating func step() -> Bool {
            let empty = state.sites.firstIndex(where: { $0 == nil })
            if let empty {
                if MuseumRules.build(kindToBuild(at: empty), at: empty, state: &state) { return true }
            } else if MuseumRules.openHall(&state) {
                return true
            }
            if buyFish() { return true }
            if persona.isSmart, state.tickets >= 60, state.sites[2]?.fish.isEmpty == false,
               !state.sites.contains(where: { $0?.hasShip == true }), MuseumRules.addShip(to: 2, state: &state) {
                return true
            }
            return upgrade(empty: empty)
        }

        func kindToBuild(at site: Int) -> MuseumKind {
            let previous = site % 6 == 0 ? nil : state.sites[site - 1]?.kind
            var best: MuseumKind?
            for kind in MuseumKind.allCases where !(persona.isSmart && kind == previous) {
                if let held = best, state.mats[held] >= state.mats[kind] { continue }
                best = kind
            }
            return best ?? .food
        }

        mutating func buyFish() -> Bool {
            // rules.js 只有前 16 種。
            let shop = MuseumFish.all.prefix(16).filter { params.tickets(for: $0.size) <= state.tickets }
            for (site, slot) in state.sites.enumerated() {
                guard let tank = slot else { continue }
                let room = MuseumRules.room(in: tank)
                guard room > 0 else { continue }
                var best: MuseumFish?
                var twin: MuseumFish?
                for fish in shop where fish.size.slots <= room {
                    if persona.isSmart, fish.home != tank.kind { continue }
                    if persona.isSmart, tank.fish.contains(fish.id) {
                        if fish.size.slots > (twin?.size.slots ?? 0) { twin = fish }
                    } else if fish.size.slots > (best?.size.slots ?? 0) {
                        best = fish
                    }
                }
                if let pick = best ?? twin, MuseumRules.addFish(pick.id, to: site, state: &state) { return true }
            }
            return false
        }

        /// 留著下一步要的材料，三天門票付得起才升最便宜的那一缸。
        mutating func upgrade(empty: Int?) -> Bool {
            let daily = popularity
            let keep = empty != nil ? 12 : (MuseumRules.nextHallPrice(state)?.materials ?? 0)
            let isFull = empty == nil && state.halls == 5
            var pick: Int?
            var cheapest = Int.max
            for site in state.sites.indices {
                guard let price = MuseumRules.upgradePrice(at: site, state: state), price.tickets < cheapest,
                      isFull || (price.tickets <= 3 * daily && state.materials - price.materials >= keep) else { continue }
                pick = site
                cheapest = price.tickets
            }
            guard let pick else { return false }
            return MuseumRules.upgrade(at: pick, state: &state)
        }

        mutating func pickStar(for guest: MuseumGuest) {
            let each = MuseumIncome.popularities(state)
            var best: Int?
            for (site, slot) in state.sites.enumerated() {
                guard let tank = slot, MuseumIncome.wants(guest, tank: tank) else { continue }
                if let held = best, each[held] >= each[site] { continue }
                best = site
            }
            if let best { MuseumRules.setStar(best, state: &state) }
        }
    }

    func testFourPeopleForAYear() {
        var lines: [String] = []
        var years: [String: [Year]] = [:]
        for persona in Self.personas {
            lines.append("# " + persona.name)
            for seed in Self.seeds {
                var year = Year(persona, seed: seed)
                year.run()
                lines.append(year.summary(seed: seed))
                years[persona.name, default: []].append(year)
            }
        }
        XCTAssertEqual(lines, museumGoldenSims.split(separator: "\n").map(String.init), "要跟 rules.js 玩出來的一樣")

        for year in years["週五天"] ?? [] {
            XCTAssertEqual(year.opened.count, 4, "一週記 5 天的人一年內要開滿五館")
            XCTAssertTrue((14...45).contains(year.opened.first ?? 0), "第 2 館太快或太慢：\(year.opened)")
            XCTAssertTrue((130...230).contains(year.opened.last ?? 0), "第 5 館太快或太慢：\(year.opened)")
            XCTAssertLessThan(year.left.max() ?? .max, 70, "材料不能一直堆：\(year.left)")
        }
        for year in years["每天"] ?? [] {
            XCTAssertTrue((100...160).contains(year.opened.last ?? 0), "第 5 館太快或太慢：\(year.opened)")
            XCTAssertGreaterThan(year.finished, 180, "半年內不該全部滿級")
            XCTAssertLessThan(year.left.prefix(2).max() ?? .max, 70, "滿級之前材料不能一直堆：\(year.left)")
        }
        for year in years["週二天"] ?? [] {
            XCTAssertGreaterThanOrEqual(year.opened.count, 3, "一週記 2 天的人一年內至少開到第 4 館")
            XCTAssertLessThan(year.left.max() ?? .max, 80, "材料不能一直堆：\(year.left)")
        }
        for (casual, smart) in zip(years["週五天隨便擺"] ?? [], years["週五天"] ?? []) {
            XCTAssertEqual(casual.opened.count, 4, "隨便擺也要開得滿五館")
            XCTAssertLessThan(casual.popularity, smart.popularity, "會排缸的人氣要比較高")
        }
    }
}
