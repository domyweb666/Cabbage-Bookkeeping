@testable import FinanceCore
import XCTest

/// 每週喊價的一年模擬：固定種子的假紀錄，照真的規則（WeeklyBidRules）一週一週喊、一週一週揭曉。
/// 每個人每週都喊推薦的那一組，而且一整年都喊同一級，看三級各自守住幾成。
/// 每一行用 BIDSIM| 開頭印出來，從 CI log 抓表。
/// 2026-12-23 用 node 跑過同一套（亂數和花費的算法一樣），每格 294 週裡守住：
/// 花費穩 134、80、49；忽高忽低 146、123、100；沒在忍 140、99、70；有在忍 245、200、142。
final class WeeklyBidSimTests: XCTestCase {
    /// 一種人怎麼花錢。
    private struct Persona {
        let name: String
        /// 每週整體多花少花的幅度：0.15 是上下 15%。
        let mood: Double
        /// 想買的東西價錢差多少：1 是整個範圍，0.3 只在中間那一段。
        var narrow = 1.0
        /// 想買的東西最貴的那一頭乘幾倍。
        var big = 1.0
        /// 想買東西的機會乘幾倍、躲不掉的花費乘幾倍。
        var wants = 1.0
        var must = 1.0
        /// 喊了的那一組，想買的忍住幾成。
        var hold = 0.0
    }

    /// 一組的花費長什麼樣子：一天幾筆躲不掉的，加上可能有一筆想買的。
    private struct Habit {
        let category: String
        let mustCount: Int
        let mustChance: Double
        let weekdaysOnly: Bool
        let mustLow: Double
        let mustHigh: Double
        let wantChance: Double
        let wantLow: Double
        let wantHigh: Double
    }

    private struct Purchase {
        let day: String
        let category: String
        let amount: Int
        let isWant: Bool
        /// 忍不忍得住，先抽好。三級遇到的是同一批花費，才比得出高低。
        let roll: Double
    }

    /// 固定種子的亂數（mulberry32），跟網頁試玩版同一種。
    private struct Dice {
        var seed: UInt32

        mutating func next() -> Double {
            seed = seed &+ 0x6D2B_79F5
            var t: UInt32 = seed
            t = (t ^ (t >> 15)) &* (t | 1)
            let mixed: UInt32 = (t ^ (t >> 7)) &* (t | 61)
            t = t ^ (t &+ mixed)
            return Double(t ^ (t >> 14)) / 4_294_967_296.0
        }
    }

    private struct Tally {
        var kept = 0
        var missed = 0
        var bonus = 0

        var played: Int { kept + missed }
        var percent: Int { played == 0 ? 0 : kept * 100 / played }
    }

    private static let steady = Persona(name: "花費穩", mood: 0.05, narrow: 0.3, wants: 0.4, must: 1.3)
    private static let wild = Persona(name: "忽高忽低", mood: 0.5, big: 1.8)
    private static let careless = Persona(name: "沒在忍", mood: 0.15)
    /// 花錢的習慣跟「沒在忍」一模一樣，只差喊了的那一組會忍。
    private static let careful = Persona(name: "有在忍", mood: 0.15, hold: 0.6)

    private static let habits: [Habit] = [
        Habit(
            category: "飲食", mustCount: 2, mustChance: 0.95, weekdaysOnly: false, mustLow: 70, mustHigh: 130,
            wantChance: 0.45, wantLow: 60, wantHigh: 450
        ),
        Habit(
            category: "交通", mustCount: 1, mustChance: 0.95, weekdaysOnly: true, mustLow: 50, mustHigh: 70,
            wantChance: 0.2, wantLow: 100, wantHigh: 250
        ),
        Habit(
            category: "娛樂", mustCount: 0, mustChance: 0, weekdaysOnly: false, mustLow: 0, mustHigh: 0,
            wantChance: 0.25, wantLow: 100, wantHigh: 500
        ),
        Habit(
            category: "購物", mustCount: 1, mustChance: 0.15, weekdaysOnly: false, mustLow: 50, mustHigh: 150,
            wantChance: 0.22, wantLow: 100, wantHigh: 900
        ),
    ]

    private let days = Days.taipei
    private let firstMonday = "2026-01-05"
    private let weekCount = 52
    private let people = 6

    /// 一個人一整年想花的錢，一週一個陣列。
    private func purchases(_ persona: Persona, seed: UInt32) -> [[Purchase]] {
        var dice = Dice(seed: seed)
        var weeks: [[Purchase]] = []
        for week in 0..<weekCount {
            let mood: Double = 1 - persona.mood + dice.next() * 2 * persona.mood
            var list: [Purchase] = []
            for index in 0..<7 {
                let day = days.adding(days: week * 7 + index, to: firstMonday)
                for habit in Self.habits {
                    for _ in 0..<habit.mustCount {
                        let chance = dice.next()
                        let size = dice.next()
                        guard chance < habit.mustChance, !habit.weekdaysOnly || index < 5 else { continue }
                        let price: Double = habit.mustLow + size * (habit.mustHigh - habit.mustLow)
                        let amount = Int((price * persona.must * mood).rounded())
                        list.append(Purchase(day: day, category: habit.category, amount: amount, isWant: false, roll: 0))
                    }
                    let chance = dice.next()
                    let size = dice.next()
                    let roll = dice.next()
                    guard chance < habit.wantChance * persona.wants else { continue }
                    let high: Double = habit.wantHigh * persona.big
                    let middle: Double = (habit.wantLow + high) / 2
                    let half: Double = (high - habit.wantLow) / 2 * persona.narrow
                    let price: Double = middle - half + size * 2 * half
                    let amount = Int((price * mood).rounded())
                    list.append(Purchase(day: day, category: habit.category, amount: amount, isWant: true, roll: roll))
                }
            }
            weeks.append(list)
        }
        return weeks
    }

    /// 一個人喊一整年。
    private func play(_ persona: Persona, level: WeeklyBidLevel, seed: UInt32) -> Tally {
        let book = CategoryBook()
        let plan = purchases(persona, seed: seed)
        var state = WeeklyBidState()
        var tally = Tally()
        var recorded: [[Txn]] = []

        // 多跑一輪，揭曉最後一週。
        for week in 0...weekCount {
            let monday = days.adding(days: week * 7, to: firstMonday)
            // 規則最多往回看 12 週，更早的不用給，跑得比較快。
            let recent: [Txn] = recorded.suffix(16).flatMap { $0 }
            let input = WeeklyBidInput(
                transactions: recent, ledger: Ledger.mainID, book: book, days: days, today: monday
            )
            if let result = WeeklyBidRules.reveal(&state, input) {
                if result.outcome == .kept { tally.kept += 1 }
                if result.outcome == .missed { tally.missed += 1 }
                if result.bonusFish != nil { tally.bonus += 1 }
            }
            guard week < weekCount else { break }

            if let offer = WeeklyBidRules.offers(state: state, input).first {
                let placed = WeeklyBidRules.place(offer.group, level: level, state: &state, input)
                XCTAssertTrue(placed, "\(persona.name)：\(monday) 有得喊就要喊得下去")
            }

            var rows: [Txn] = []
            for item in plan[week] {
                let category = Categories.named(item.category)
                let isBid = state.current?.group == WeeklyBidGroup.of(category)
                if isBid, item.isWant, item.roll < persona.hold { continue }
                let fields = TxnFields(
                    type: .expense, amount: item.amount, occurredOn: item.day, categoryId: category.id
                )
                rows.append(Txn(
                    fields: fields, createdAt: Date(timeIntervalSince1970: 0), timeZone: "Asia/Taipei"
                ))
            }
            recorded.append(rows)
        }
        checkRules(state, name: persona.name)
        return tally
    }

    /// 每一種人都要守的：一週最多一次、來的魚跟守住的週數對得上、B13 一個月最多一次、寄居蟹最多一次。
    private func checkRules(_ state: WeeklyBidState, name: String) {
        let weeks = state.history.map { $0.bid.weekStart }
        XCTAssertEqual(Set(weeks).count, weeks.count, "\(name)：一週一次")
        let kept = state.history.filter { $0.outcome == .kept }
        let bonusMonths = state.history.filter { $0.bonusFish != nil }.map { String($0.bid.weekStart.prefix(7)) }
        XCTAssertEqual(Set(bonusMonths).count, bonusMonths.count, "\(name)：B13 一個月一次")
        XCTAssertEqual(state.fishCounts.values.reduce(0, +), kept.count + bonusMonths.count, name)
        XCTAssertLessThanOrEqual(state.history.filter { $0.bringsHermitCrab }.count, 1, name)
        for item in state.history {
            XCTAssertGreaterThan(item.bid.usual, 0, name)
        }
    }

    private func total(_ persona: Persona, _ level: WeeklyBidLevel) -> Tally {
        var sum = Tally()
        for seed in 1...people {
            let one = play(persona, level: level, seed: UInt32(seed))
            sum.kept += one.kept
            sum.missed += one.missed
            sum.bonus += one.bonus
        }
        return sum
    }

    func testAYearOfBids() {
        print("BIDSIM|誰|哪一級|守住幾成|守住幾週|一共幾週|B13 幾次")
        var table: [String: [WeeklyBidLevel: Tally]] = [:]
        for persona in [Self.steady, Self.wild, Self.careless, Self.careful] {
            var row: [WeeklyBidLevel: Tally] = [:]
            for level in WeeklyBidLevel.allCases {
                let sum = total(persona, level)
                row[level] = sum
                print("BIDSIM|\(persona.name)|\(level.rawValue)|\(sum.percent)%|\(sum.kept)|\(sum.played)|\(sum.bonus)")
                XCTAssertGreaterThan(sum.played, people * 40, "\(persona.name)：幾乎每週都有得喊")
            }
            table[persona.name] = row
        }

        func percent(_ persona: Persona, _ level: WeeklyBidLevel) -> Int {
            table[persona.name]?[level]?.percent ?? 0
        }
        // 喊越低，守住越少。
        for persona in [Self.steady, Self.wild, Self.careless, Self.careful] {
            XCTAssertGreaterThan(percent(persona, .small), percent(persona, .medium), persona.name)
            XCTAssertGreaterThan(percent(persona, .medium), percent(persona, .large), persona.name)
        }
        // 有在忍的人，每一級都比沒在忍的守住多。
        for level in WeeklyBidLevel.allCases {
            XCTAssertGreaterThan(percent(Self.careful, level), percent(Self.careless, level) + 10, level.rawValue)
        }
        // 完全沒忍不能太容易拿到大的；有在忍的人喊小的多半守得住。
        XCTAssertLessThan(percent(Self.careless, .large), 45)
        XCTAssertGreaterThan(percent(Self.careful, .small), 65)
    }
}
