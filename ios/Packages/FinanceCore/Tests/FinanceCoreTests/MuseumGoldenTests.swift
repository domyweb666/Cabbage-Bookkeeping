@testable import FinanceCore
import XCTest

// 跟 design/aquarium/museum-app/rules.js 逐步比對。
// 兩段資料由 node design/aquarium/play-museum/golden.js 產生，不要手改。
// 一行是「做什麼 > 結果 | 做完的樣子」，# 開頭是新的一套劇本，從剛開館重新開始。

/// 照劇本一步一步做的人。
private struct Player {
    let days = Days.taipei
    var state = MuseumState(openedOn: "2026-12-23")
    var today = "2026-12-23"
    /// 今天記的那幾筆。
    var rows: [Txn] = []

    /// 做一步，回傳跟 rules.js 同一種意思的數字。
    mutating func perform(_ words: [String]) -> Int? {
        let name = words.first ?? ""
        let texts = Array(words.dropFirst())
        let numbers = texts.map { Int($0) ?? 0 }
        switch name {
        case "rec", "none", "check", "next", "collect":
            return daily(name, texts.first ?? "")
        case "build":
            guard let kind = MuseumKind(rawValue: texts[1]) else { return nil }
            return MuseumRules.build(kind, at: numbers[0], state: &state) ? 1 : 0
        case "up": return MuseumRules.upgrade(at: numbers[0], state: &state) ? 1 : 0
        case "open": return MuseumRules.openHall(&state) ? 1 : 0
        case "fish": return MuseumRules.addFish(texts[1], to: numbers[0], state: &state) ? 1 : 0
        case "take": return MuseumRules.takeFish(at: numbers[1], from: numbers[0], state: &state) ? 1 : 0
        case "ship": return MuseumRules.addShip(to: numbers[0], state: &state) ? 1 : 0
        case "star": return MuseumRules.setStar(numbers[0], state: &state) ? 1 : 0
        case "move":
            MuseumRules.move(from: numbers[0], to: numbers[1], state: &state)
            return 1
        case "give":
            state.free += numbers[0]
            state.tickets += numbers[1]
            return 1
        case "mats":
            state.mats = MuseumMats(food: numbers[0], ride: numbers[1], fun: numbers[2], shop: numbers[3])
            state.free = 0
            return 1
        default: return nil
        }
    }

    private mutating func daily(_ name: String, _ text: String) -> Int? {
        switch name {
        case "rec":
            let names = ["food": "飲食", "ride": "交通", "fun": "娛樂", "shop": "購物"]
            let category = Categories.named(names[text] ?? "居住")
            let noon = days.date(of: today) ?? Date(timeIntervalSince1970: 0)
            rows.append(Txn(
                fields: TxnFields(type: .expense, amount: 100, occurredOn: today, categoryId: category.id),
                createdAt: noon.addingTimeInterval(Double(rows.count)), timeZone: "Asia/Taipei"
            ))
            let gains = MuseumRules.creditEntries(&state, today: today, transactions: rows, days: days)
            return gains.reduce(0) { $0 + $1.count }
        case "none": return MuseumRules.creditNoSpend(&state, today: today, days: days)
        case "check": return MuseumRules.creditReconcile(&state, day: today, days: days)
        case "collect": return MuseumIncome.collect(&state).reduce(0, +)
        default:
            // rules.js 的客人是它自己抽的，劇本裡寫明那天來誰。
            guard let guest = MuseumGuest(rawValue: text) else { return nil }
            today = days.adding(days: 1, to: today)
            rows = []
            return MuseumIncome.settle(&state, today: today, days: days, guest: guest)
        }
    }

    /// 跟 golden.js 的 shot 排成一樣的字。
    var snapshot: String {
        let popularities = MuseumIncome.popularities(state)
        var sites: [String] = []
        for (index, slot) in state.sites.enumerated() {
            guard let tank = slot else {
                sites.append("-")
                continue
            }
            let ship = tank.hasShip ? "*" : ""
            let fish = tank.fish.joined(separator: "+")
            sites.append("\(tank.kind.rawValue)\(tank.hall)\(tank.level)\(ship):\(fish)=\(popularities[index])/\(tank.due)")
        }
        let mats = MuseumKind.allCases.map { String(state.mats[$0]) }.joined(separator: ",")
        let store = state.store.joined(separator: "+")
        let head = "m\(mats) f\(state.free) t\(state.tickets) h\(state.halls) s\(state.star) [\(store)]"
        return head + " " + sites.joined(separator: " ")
    }
}

final class MuseumGoldenTests: XCTestCase {
    func testEveryStepMatchesRulesJS() {
        var player = Player()
        var script = ""
        var steps = 0
        for line in goldenSteps.split(separator: "\n").map(String.init) {
            if line.hasPrefix("# ") {
                script = line
                player = Player()
                continue
            }
            guard let arrow = line.range(of: " > ") else { return XCTFail("看不懂這一行：\(line)") }
            let move = String(line[..<arrow.lowerBound])
            let result = player.perform(move.split(separator: " ").map(String.init))
            let actual = "\(move) > \(result.map { String($0) } ?? "?") | \(player.snapshot)"
            steps += 1
            // 一步不一樣，後面全部都會不一樣，看第一個就好。
            guard actual == line else {
                return XCTFail("\(script) 第 \(steps) 步跟 rules.js 不一樣\n應該是 \(line)\n結果是 \(actual)")
            }
        }
        XCTAssertGreaterThan(steps, 400, "劇本不能是空的")
    }
}

// GOLDEN-BEGIN（golden.js 產生）
private let goldenSteps = """
# 拿材料和排缸
none > 4 | m4,0,0,0 f6 t20 h1 s0 [] food00:D02+D01=5/0 - - - - -
rec food > 0 | m4,0,0,0 f6 t20 h1 s0 [] food00:D02+D01=5/0 - - - - -
next class > 5 | m4,0,0,0 f6 t20 h1 s0 [] food00:D02+D01=5/5 - - - - -
next class > 0 | m4,0,0,0 f6 t20 h1 s0 [] food00:D02+D01=5/5 - - - - -
rec food > 2 | m6,0,0,0 f6 t20 h1 s0 [] food00:D02+D01=5/5 - - - - -
rec ride > 1 | m6,1,0,0 f6 t20 h1 s0 [] food00:D02+D01=5/5 - - - - -
rec any > 1 | m6,1,0,0 f7 t20 h1 s0 [] food00:D02+D01=5/5 - - - - -
rec shop > 0 | m6,1,0,0 f7 t20 h1 s0 [] food00:D02+D01=5/5 - - - - -
none > 0 | m6,1,0,0 f7 t20 h1 s0 [] food00:D02+D01=5/5 - - - - -
check > 5 | m6,1,0,0 f12 t20 h1 s0 [] food00:D02+D01=5/5 - - - - -
check > 0 | m6,1,0,0 f12 t20 h1 s0 [] food00:D02+D01=5/5 - - - - -
next class > 5 | m6,1,0,0 f12 t20 h1 s0 [] food00:D02+D01=5/10 - - - - -
build 1 food > 1 | m0,1,0,0 f12 t10 h1 s0 [] food00:D02+D01=4/10 food00:=0/0 - - - -
build 1 ride > 0 | m0,1,0,0 f12 t10 h1 s0 [] food00:D02+D01=4/10 food00:=0/0 - - - -
build 0 ride > 0 | m0,1,0,0 f12 t10 h1 s0 [] food00:D02+D01=4/10 food00:=0/0 - - - -
build 6 ride > 0 | m0,1,0,0 f12 t10 h1 s0 [] food00:D02+D01=4/10 food00:=0/0 - - - -
give 20 200 > 1 | m0,1,0,0 f32 t210 h1 s0 [] food00:D02+D01=4/10 food00:=0/0 - - - -
build 1 food > 0 | m0,1,0,0 f32 t210 h1 s0 [] food00:D02+D01=4/10 food00:=0/0 - - - -
build 2 fun > 1 | m0,1,0,0 f26 t200 h1 s0 [] food00:D02+D01=4/10 food00:=0/0 fun00:=0/0 - - -
fish 1 V01 > 1 | m0,1,0,0 f26 t120 h1 s0 [] food00:D02+D01=4/10 food00:V01=5/0 fun00:=0/0 - - -
fish 1 D01 > 1 | m0,1,0,0 f26 t110 h1 s0 [] food00:D02+D01=4/10 food00:V01+D01=8/0 fun00:=0/0 - - -
fish 1 D01 > 1 | m0,1,0,0 f26 t100 h1 s0 [] food00:D02+D01=4/10 food00:V01+D01+D01=10/0 fun00:=0/0 - - -
fish 1 D02 > 0 | m0,1,0,0 f26 t100 h1 s0 [] food00:D02+D01=4/10 food00:V01+D01+D01=10/0 fun00:=0/0 - - -
fish 2 D11 > 0 | m0,1,0,0 f26 t100 h1 s0 [] food00:D02+D01=4/10 food00:V01+D01+D01=10/0 fun00:=0/0 - - -
fish 2 V02 > 1 | m0,1,0,0 f26 t90 h1 s0 [] food00:D02+D01=4/10 food00:V01+D01+D01=10/0 fun00:V02=2/0 - - -
fish 2 V02 > 1 | m0,1,0,0 f26 t80 h1 s0 [] food00:D02+D01=4/10 food00:V01+D01+D01=10/0 fun00:V02+V02=4/0 - - -
move 1 2 > 1 | m0,1,0,0 f26 t80 h1 s0 [] food00:D02+D01=5/10 fun00:V02+V02=5/0 food00:V01+D01+D01=12/0 - - -
move 0 4 > 1 | m0,1,0,0 f26 t80 h1 s4 [] - fun00:V02+V02=4/0 food00:V01+D01+D01=12/0 - food00:D02+D01=5/10 -
move 4 5 > 1 | m0,1,0,0 f26 t80 h1 s5 [] - fun00:V02+V02=4/0 food00:V01+D01+D01=12/0 - - food00:D02+D01=5/10
move 3 3 > 1 | m0,1,0,0 f26 t80 h1 s5 [] - fun00:V02+V02=4/0 food00:V01+D01+D01=12/0 - - food00:D02+D01=5/10
rec fun > 2 | m0,1,2,0 f26 t80 h1 s5 [] - fun00:V02+V02=4/0 food00:V01+D01+D01=12/0 - - food00:D02+D01=5/10
next photo > 21 | m0,1,2,0 f26 t80 h1 s5 [] - fun00:V02+V02=4/4 food00:V01+D01+D01=12/12 - - food00:D02+D01=5/15
collect > 31 | m0,1,2,0 f26 t111 h1 s5 [] - fun00:V02+V02=4/0 food00:V01+D01+D01=12/0 - - food00:D02+D01=5/0
collect > 0 | m0,1,2,0 f26 t111 h1 s5 [] - fun00:V02+V02=4/0 food00:V01+D01+D01=12/0 - - food00:D02+D01=5/0
take 5 0 > 1 | m0,1,2,0 f26 t111 h1 s5 [D02] - fun00:V02+V02=4/0 food00:V01+D01+D01=12/0 - - food00:D01=2/0
take 5 5 > 0 | m0,1,2,0 f26 t111 h1 s5 [D02] - fun00:V02+V02=4/0 food00:V01+D01+D01=12/0 - - food00:D01=2/0
fish 5 D02 > 1 | m0,1,2,0 f26 t111 h1 s5 [] - fun00:V02+V02=4/0 food00:V01+D01+D01=12/0 - - food00:D01+D02=5/0
next date > 0 | m0,1,2,0 f26 t111 h1 s5 [] - fun00:V02+V02=4/0 food00:V01+D01+D01=12/0 - - food00:D01+D02=5/0
collect > 0 | m0,1,2,0 f26 t111 h1 s5 [] - fun00:V02+V02=4/0 food00:V01+D01+D01=12/0 - - food00:D01+D02=5/0
# 2 換 1 和付不起
give 0 500 > 1 | m4,0,0,0 f2 t520 h1 s0 [] food00:D02+D01=5/0 - - - - -
mats 5 0 0 0 > 1 | m5,0,0,0 f0 t520 h1 s0 [] food00:D02+D01=5/0 - - - - -
build 1 food > 0 | m5,0,0,0 f0 t520 h1 s0 [] food00:D02+D01=5/0 - - - - -
mats 6 0 0 0 > 1 | m6,0,0,0 f0 t520 h1 s0 [] food00:D02+D01=5/0 - - - - -
build 1 food > 1 | m0,0,0,0 f0 t510 h1 s0 [] food00:D02+D01=4/0 food00:=0/0 - - - -
mats 11 0 0 0 > 1 | m11,0,0,0 f0 t510 h1 s0 [] food00:D02+D01=4/0 food00:=0/0 - - - -
build 2 ride > 0 | m11,0,0,0 f0 t510 h1 s0 [] food00:D02+D01=4/0 food00:=0/0 - - - -
mats 12 0 0 0 > 1 | m12,0,0,0 f0 t510 h1 s0 [] food00:D02+D01=4/0 food00:=0/0 - - - -
build 2 ride > 1 | m0,0,0,0 f0 t500 h1 s0 [] food00:D02+D01=4/0 food00:=0/0 ride00:=0/0 - - -
mats 3 2 5 5 > 1 | m3,2,5,5 f0 t500 h1 s0 [] food00:D02+D01=4/0 food00:=0/0 ride00:=0/0 - - -
build 3 ride > 1 | m1,0,1,3 f0 t490 h1 s0 [] food00:D02+D01=4/0 food00:=0/0 ride00:=0/0 ride00:=0/0 - -
give 1 0 > 1 | m1,0,1,3 f1 t490 h1 s0 [] food00:D02+D01=4/0 food00:=0/0 ride00:=0/0 ride00:=0/0 - -
build 3 ride > 0 | m1,0,1,3 f1 t490 h1 s0 [] food00:D02+D01=4/0 food00:=0/0 ride00:=0/0 ride00:=0/0 - -
mats 4 4 4 0 > 1 | m4,4,4,0 f0 t490 h1 s0 [] food00:D02+D01=4/0 food00:=0/0 ride00:=0/0 ride00:=0/0 - -
build 4 shop > 1 | m0,0,0,0 f0 t480 h1 s0 [] food00:D02+D01=4/0 food00:=0/0 ride00:=0/0 ride00:=0/0 shop00:=0/0 -
mats 1 9 9 9 > 1 | m1,9,9,9 f0 t480 h1 s0 [] food00:D02+D01=4/0 food00:=0/0 ride00:=0/0 ride00:=0/0 shop00:=0/0 -
give 2 0 > 1 | m1,9,9,9 f2 t480 h1 s0 [] food00:D02+D01=4/0 food00:=0/0 ride00:=0/0 ride00:=0/0 shop00:=0/0 -
build 4 food > 0 | m1,9,9,9 f2 t480 h1 s0 [] food00:D02+D01=4/0 food00:=0/0 ride00:=0/0 ride00:=0/0 shop00:=0/0 -
mats 2 3 9 1 > 1 | m2,3,9,1 f0 t480 h1 s0 [] food00:D02+D01=4/0 food00:=0/0 ride00:=0/0 ride00:=0/0 shop00:=0/0 -
up 0 > 0 | m2,3,9,1 f0 t480 h1 s0 [] food00:D02+D01=4/0 food00:=0/0 ride00:=0/0 ride00:=0/0 shop00:=0/0 -
mats 9 9 9 9 > 1 | m9,9,9,9 f0 t480 h1 s0 [] food00:D02+D01=4/0 food00:=0/0 ride00:=0/0 ride00:=0/0 shop00:=0/0 -
give 3 -400 > 1 | m9,9,9,9 f3 t80 h1 s0 [] food00:D02+D01=4/0 food00:=0/0 ride00:=0/0 ride00:=0/0 shop00:=0/0 -
up 0 > 1 | m1,9,9,9 f3 t30 h1 s0 [] food01:D02+D01=4/0 food00:=0/0 ride00:=0/0 ride00:=0/0 shop00:=0/0 -
ship 0 > 0 | m1,9,9,9 f3 t30 h1 s0 [] food01:D02+D01=4/0 food00:=0/0 ride00:=0/0 ride00:=0/0 shop00:=0/0 -
ship 0 > 0 | m1,9,9,9 f3 t30 h1 s0 [] food01:D02+D01=4/0 food00:=0/0 ride00:=0/0 ride00:=0/0 shop00:=0/0 -
ship 5 > 0 | m1,9,9,9 f3 t30 h1 s0 [] food01:D02+D01=4/0 food00:=0/0 ride00:=0/0 ride00:=0/0 shop00:=0/0 -
mats 5 5 5 4 > 1 | m5,5,5,4 f0 t30 h1 s0 [] food01:D02+D01=4/0 food00:=0/0 ride00:=0/0 ride00:=0/0 shop00:=0/0 -
give 0 500 > 1 | m5,5,5,4 f0 t530 h1 s0 [] food01:D02+D01=4/0 food00:=0/0 ride00:=0/0 ride00:=0/0 shop00:=0/0 -
open > 0 | m5,5,5,4 f0 t530 h1 s0 [] food01:D02+D01=4/0 food00:=0/0 ride00:=0/0 ride00:=0/0 shop00:=0/0 -
give 1 0 > 1 | m5,5,5,4 f1 t530 h1 s0 [] food01:D02+D01=4/0 food00:=0/0 ride00:=0/0 ride00:=0/0 shop00:=0/0 -
open > 1 | m0,0,0,0 f0 t380 h2 s0 [] food01:D02+D01=4/0 food00:=0/0 ride00:=0/0 ride00:=0/0 shop00:=0/0 - - - - - - -
open > 0 | m0,0,0,0 f0 t380 h2 s0 [] food01:D02+D01=4/0 food00:=0/0 ride00:=0/0 ride00:=0/0 shop00:=0/0 - - - - - - -
build 6 shop > 0 | m0,0,0,0 f0 t380 h2 s0 [] food01:D02+D01=4/0 food00:=0/0 ride00:=0/0 ride00:=0/0 shop00:=0/0 - - - - - - -
mats 8 8 8 8 > 1 | m8,8,8,8 f0 t380 h2 s0 [] food01:D02+D01=4/0 food00:=0/0 ride00:=0/0 ride00:=0/0 shop00:=0/0 - - - - - - -
build 6 shop > 1 | m8,8,8,2 f0 t330 h2 s0 [] food01:D02+D01=4/0 food00:=0/0 ride00:=0/0 ride00:=0/0 shop00:=0/0 - shop10:=0/0 - - - - -
fish 6 D07 > 1 | m8,8,8,2 f0 t30 h2 s0 [] food01:D02+D01=4/0 food00:=0/0 ride00:=0/0 ride00:=0/0 shop00:=0/0 - shop10:D07=9/0 - - - - -
fish 6 F03 > 1 | m8,8,8,2 f0 t20 h2 s0 [] food01:D02+D01=4/0 food00:=0/0 ride00:=0/0 ride00:=0/0 shop00:=0/0 - shop10:D07+F03=14/0 - - - - -
fish 6 F02 > 0 | m8,8,8,2 f0 t20 h2 s0 [] food01:D02+D01=4/0 food00:=0/0 ride00:=0/0 ride00:=0/0 shop00:=0/0 - shop10:D07+F03=14/0 - - - - -
# 升級看蓋在第幾館
give 400 9000 > 1 | m4,0,0,0 f402 t9020 h1 s0 [] food00:D02+D01=5/0 - - - - -
open > 1 | m0,0,0,0 f386 t8870 h2 s0 [] food00:D02+D01=5/0 - - - - - - - - - - -
build 6 ride > 1 | m0,0,0,0 f380 t8820 h2 s0 [] food00:D02+D01=5/0 - - - - - ride10:=0/0 - - - - -
up 6 > 1 | m0,0,0,0 f372 t8670 h2 s0 [] food00:D02+D01=5/0 - - - - - ride11:=0/0 - - - - -
move 6 1 > 1 | m0,0,0,0 f372 t8670 h2 s0 [] food00:D02+D01=5/0 ride11:=0/0 - - - - - - - - - -
up 1 > 1 | m0,0,0,0 f358 t8070 h2 s0 [] food00:D02+D01=5/0 ride12:=0/0 - - - - - - - - - -
up 1 > 0 | m0,0,0,0 f358 t8070 h2 s0 [] food00:D02+D01=5/0 ride12:=0/0 - - - - - - - - - -
move 0 11 > 1 | m0,0,0,0 f358 t8070 h2 s11 [] - ride12:=0/0 - - - - - - - - - food00:D02+D01=5/0
up 11 > 1 | m0,0,0,0 f350 t8020 h2 s11 [] - ride12:=0/0 - - - - - - - - - food01:D02+D01=5/0
up 11 > 1 | m0,0,0,0 f336 t7720 h2 s11 [] - ride12:=0/0 - - - - - - - - - food02:D02+D01=5/0
up 11 > 0 | m0,0,0,0 f336 t7720 h2 s11 [] - ride12:=0/0 - - - - - - - - - food02:D02+D01=5/0
up 3 > 0 | m0,0,0,0 f336 t7720 h2 s11 [] - ride12:=0/0 - - - - - - - - - food02:D02+D01=5/0
open > 1 | m0,0,0,0 f306 t6720 h3 s11 [] - ride12:=0/0 - - - - - - - - - food02:D02+D01=5/0 - - - - - -
build 12 fun > 1 | m0,0,0,0 f300 t6420 h3 s11 [] - ride12:=0/0 - - - - - - - - - food02:D02+D01=5/0 fun20:=0/0 - - - - -
move 12 2 > 1 | m0,0,0,0 f300 t6420 h3 s11 [] - ride12:=0/0 fun20:=0/0 - - - - - - - - food02:D02+D01=5/0 - - - - - -
up 2 > 1 | m0,0,0,0 f292 t6020 h3 s11 [] - ride12:=0/0 fun21:=0/0 - - - - - - - - food02:D02+D01=5/0 - - - - - -
up 2 > 1 | m0,0,0,0 f278 t4520 h3 s11 [] - ride12:=0/0 fun22:=0/0 - - - - - - - - food02:D02+D01=5/0 - - - - - -
build 12 shop > 1 | m0,0,0,0 f272 t4220 h3 s11 [] - ride12:=0/0 fun22:=0/0 - - - - - - - - food02:D02+D01=5/0 shop20:=0/0 - - - - -
up 12 > 1 | m0,0,0,0 f264 t3820 h3 s11 [] - ride12:=0/0 fun22:=0/0 - - - - - - - - food02:D02+D01=5/0 shop21:=0/0 - - - - -
fish 1 V03 > 1 | m0,0,0,0 f264 t3520 h3 s11 [] - ride12:V03=10/0 fun22:=0/0 - - - - - - - - food02:D02+D01=5/0 shop21:=0/0 - - - - -
fish 1 D12 > 1 | m0,0,0,0 f264 t3440 h3 s11 [] - ride12:V03+D12=19/0 fun22:=0/0 - - - - - - - - food02:D02+D01=5/0 shop21:=0/0 - - - - -
fish 1 D10 > 1 | m0,0,0,0 f264 t3430 h3 s11 [] - ride12:V03+D12+D10=22/0 fun22:=0/0 - - - - - - - - food02:D02+D01=5/0 shop21:=0/0 - - - - -
fish 1 D05 > 1 | m0,0,0,0 f264 t3420 h3 s11 [] - ride12:V03+D12+D10+D05=24/0 fun22:=0/0 - - - - - - - - food02:D02+D01=5/0 shop21:=0/0 - - - - -
fish 1 D05 > 1 | m0,0,0,0 f264 t3410 h3 s11 [] - ride12:V03+D12+D10+D05+D05=27/0 fun22:=0/0 - - - - - - - - food02:D02+D01=5/0 shop21:=0/0 - - - - -
fish 1 D01 > 0 | m0,0,0,0 f264 t3410 h3 s11 [] - ride12:V03+D12+D10+D05+D05=27/0 fun22:=0/0 - - - - - - - - food02:D02+D01=5/0 shop21:=0/0 - - - - -
take 1 0 > 1 | m0,0,0,0 f264 t3410 h3 s11 [V03] - ride12:D12+D10+D05+D05=15/0 fun22:=0/0 - - - - - - - - food02:D02+D01=5/0 shop21:=0/0 - - - - -
fish 2 V03 > 1 | m0,0,0,0 f264 t3410 h3 s11 [] - ride12:D12+D10+D05+D05=15/0 fun22:V03=10/0 - - - - - - - - food02:D02+D01=5/0 shop21:=0/0 - - - - -
take 2 0 > 1 | m0,0,0,0 f264 t3410 h3 s11 [V03] - ride12:D12+D10+D05+D05=15/0 fun22:=0/0 - - - - - - - - food02:D02+D01=5/0 shop21:=0/0 - - - - -
fish 12 V03 > 1 | m0,0,0,0 f264 t3410 h3 s11 [] - ride12:D12+D10+D05+D05=15/0 fun22:=0/0 - - - - - - - - food02:D02+D01=5/0 shop21:V03=9/0 - - - - -
star 1 > 1 | m0,0,0,0 f264 t3410 h3 s1 [] - ride12:D12+D10+D05+D05=15/0 fun22:=0/0 - - - - - - - - food02:D02+D01=5/0 shop21:V03=9/0 - - - - -
move 1 17 > 1 | m0,0,0,0 f264 t3410 h3 s17 [] - - fun22:=0/0 - - - - - - - - food02:D02+D01=5/0 shop21:V03=9/0 - - - - ride12:D12+D10+D05+D05=14/0
rec any > 2 | m0,0,0,0 f266 t3410 h3 s17 [] - - fun22:=0/0 - - - - - - - - food02:D02+D01=5/0 shop21:V03=9/0 - - - - ride12:D12+D10+D05+D05=14/0
next class > 42 | m0,0,0,0 f266 t3410 h3 s17 [] - - fun22:=0/0 - - - - - - - - food02:D02+D01=5/5 shop21:V03=9/9 - - - - ride12:D12+D10+D05+D05=14/28
collect > 42 | m0,0,0,0 f266 t3452 h3 s17 [] - - fun22:=0/0 - - - - - - - - food02:D02+D01=5/0 shop21:V03=9/0 - - - - ride12:D12+D10+D05+D05=14/0
# 招牌對上三種客人
give 60 2000 > 1 | m4,0,0,0 f62 t2020 h1 s0 [] food00:D02+D01=5/0 - - - - -
build 1 fun > 1 | m4,0,0,0 f56 t2010 h1 s0 [] food00:D02+D01=5/0 fun00:=0/0 - - - -
build 2 food > 1 | m0,0,0,0 f54 t2000 h1 s0 [] food00:D02+D01=5/0 fun00:=0/0 food00:=0/0 - - -
fish 1 D11 > 1 | m0,0,0,0 f54 t1700 h1 s0 [] food00:D02+D01=5/0 fun00:D11=11/0 food00:=0/0 - - -
fish 2 D01 > 1 | m0,0,0,0 f54 t1690 h1 s0 [] food00:D02+D01=5/0 fun00:D11=11/0 food00:D01=2/0 - - -
ship 2 > 1 | m0,0,0,0 f54 t1630 h1 s0 [] food00:D02+D01=5/0 fun00:D11=11/0 food00*:D01=2/0 - - -
star 1 > 1 | m0,0,0,0 f54 t1630 h1 s1 [] food00:D02+D01=5/0 fun00:D11=11/0 food00*:D01=2/0 - - -
star 5 > 0 | m0,0,0,0 f54 t1630 h1 s1 [] food00:D02+D01=5/0 fun00:D11=11/0 food00*:D01=2/0 - - -
rec food > 2 | m2,0,0,0 f54 t1630 h1 s1 [] food00:D02+D01=5/0 fun00:D11=11/0 food00*:D01=2/0 - - -
next class > 18 | m2,0,0,0 f54 t1630 h1 s1 [] food00:D02+D01=5/5 fun00:D11=11/11 food00*:D01=2/2 - - -
rec food > 2 | m4,0,0,0 f54 t1630 h1 s1 [] food00:D02+D01=5/5 fun00:D11=11/11 food00*:D01=2/2 - - -
next class > 18 | m4,0,0,0 f54 t1630 h1 s1 [] food00:D02+D01=5/10 fun00:D11=11/22 food00*:D01=2/4 - - -
rec ride > 2 | m4,2,0,0 f54 t1630 h1 s1 [] food00:D02+D01=5/10 fun00:D11=11/22 food00*:D01=2/4 - - -
next class > 18 | m4,2,0,0 f54 t1630 h1 s1 [] food00:D02+D01=5/15 fun00:D11=11/33 food00*:D01=2/6 - - -
rec fun > 2 | m4,2,2,0 f54 t1630 h1 s1 [] food00:D02+D01=5/15 fun00:D11=11/33 food00*:D01=2/6 - - -
next photo > 29 | m4,2,2,0 f54 t1630 h1 s1 [] food00:D02+D01=5/20 fun00:D11=11/55 food00*:D01=2/8 - - -
star 2 > 1 | m4,2,2,0 f54 t1630 h1 s2 [] food00:D02+D01=5/20 fun00:D11=11/55 food00*:D01=2/8 - - -
rec shop > 2 | m4,2,2,2 f54 t1630 h1 s2 [] food00:D02+D01=5/20 fun00:D11=11/55 food00*:D01=2/8 - - -
next date > 20 | m4,2,2,2 f54 t1630 h1 s2 [] food00:D02+D01=5/25 fun00:D11=11/66 food00*:D01=2/12 - - -
rec any > 2 | m4,2,2,2 f56 t1630 h1 s2 [] food00:D02+D01=5/25 fun00:D11=11/66 food00*:D01=2/12 - - -
next class > 18 | m4,2,2,2 f56 t1630 h1 s2 [] food00:D02+D01=5/30 fun00:D11=11/77 food00*:D01=2/14 - - -
rec food > 2 | m6,2,2,2 f56 t1630 h1 s2 [] food00:D02+D01=5/30 fun00:D11=11/77 food00*:D01=2/14 - - -
next date > 20 | m6,2,2,2 f56 t1630 h1 s2 [] food00:D02+D01=5/35 fun00:D11=11/88 food00*:D01=2/18 - - -
rec food > 2 | m8,2,2,2 f56 t1630 h1 s2 [] food00:D02+D01=5/35 fun00:D11=11/88 food00*:D01=2/18 - - -
next date > 20 | m8,2,2,2 f56 t1630 h1 s2 [] food00:D02+D01=5/40 fun00:D11=11/99 food00*:D01=2/22 - - -
next class > 0 | m8,2,2,2 f56 t1630 h1 s2 [] food00:D02+D01=5/40 fun00:D11=11/99 food00*:D01=2/22 - - -
check > 5 | m8,2,2,2 f61 t1630 h1 s2 [] food00:D02+D01=5/40 fun00:D11=11/99 food00*:D01=2/22 - - -
none > 4 | m8,2,2,2 f65 t1630 h1 s2 [] food00:D02+D01=5/40 fun00:D11=11/99 food00*:D01=2/22 - - -
next photo > 18 | m8,2,2,2 f65 t1630 h1 s2 [] food00:D02+D01=5/45 fun00:D11=11/110 food00*:D01=2/24 - - -
collect > 179 | m8,2,2,2 f65 t1809 h1 s2 [] food00:D02+D01=5/0 fun00:D11=11/0 food00*:D01=2/0 - - -
up 0 > 1 | m0,2,2,2 f65 t1759 h1 s2 [] food01:D02+D01=5/0 fun00:D11=11/0 food00*:D01=2/0 - - -
fish 0 V01 > 1 | m0,2,2,2 f65 t1679 h1 s2 [] food01:D02+D01+V01=12/0 fun00:D11=11/0 food00*:D01=2/0 - - -
star 0 > 1 | m0,2,2,2 f65 t1679 h1 s0 [] food01:D02+D01+V01=12/0 fun00:D11=11/0 food00*:D01=2/0 - - -
rec food > 2 | m2,2,2,2 f65 t1679 h1 s0 [] food01:D02+D01+V01=12/0 fun00:D11=11/0 food00*:D01=2/0 - - -
next date > 25 | m2,2,2,2 f65 t1679 h1 s0 [] food01:D02+D01+V01=12/12 fun00:D11=11/11 food00*:D01=2/2 - - -
rec food > 2 | m4,2,2,2 f65 t1679 h1 s0 [] food01:D02+D01+V01=12/12 fun00:D11=11/11 food00*:D01=2/2 - - -
next photo > 25 | m4,2,2,2 f65 t1679 h1 s0 [] food01:D02+D01+V01=12/24 fun00:D11=11/22 food00*:D01=2/4 - - -
rec food > 2 | m6,2,2,2 f65 t1679 h1 s0 [] food01:D02+D01+V01=12/24 fun00:D11=11/22 food00*:D01=2/4 - - -
next photo > 25 | m6,2,2,2 f65 t1679 h1 s0 [] food01:D02+D01+V01=12/36 fun00:D11=11/33 food00*:D01=2/6 - - -
rec food > 2 | m8,2,2,2 f65 t1679 h1 s0 [] food01:D02+D01+V01=12/36 fun00:D11=11/33 food00*:D01=2/6 - - -
next photo > 25 | m8,2,2,2 f65 t1679 h1 s0 [] food01:D02+D01+V01=12/48 fun00:D11=11/44 food00*:D01=2/8 - - -
star 1 > 1 | m8,2,2,2 f65 t1679 h1 s1 [] food01:D02+D01+V01=12/48 fun00:D11=11/44 food00*:D01=2/8 - - -
move 1 0 > 1 | m8,2,2,2 f65 t1679 h1 s0 [] fun00:D11=10/44 food01:D02+D01+V01=10/48 food00*:D01=2/8 - - -
rec food > 2 | m10,2,2,2 f65 t1679 h1 s0 [] fun00:D11=10/44 food01:D02+D01+V01=10/48 food00*:D01=2/8 - - -
next class > 22 | m10,2,2,2 f65 t1679 h1 s0 [] fun00:D11=10/54 food01:D02+D01+V01=10/58 food00*:D01=2/10 - - -
rec food > 2 | m12,2,2,2 f65 t1679 h1 s0 [] fun00:D11=10/54 food01:D02+D01+V01=10/58 food00*:D01=2/10 - - -
next date > 22 | m12,2,2,2 f65 t1679 h1 s0 [] fun00:D11=10/64 food01:D02+D01+V01=10/68 food00*:D01=2/12 - - -
rec food > 2 | m14,2,2,2 f65 t1679 h1 s0 [] fun00:D11=10/64 food01:D02+D01+V01=10/68 food00*:D01=2/12 - - -
next class > 22 | m14,2,2,2 f65 t1679 h1 s0 [] fun00:D11=10/74 food01:D02+D01+V01=10/78 food00*:D01=2/14 - - -
rec food > 2 | m16,2,2,2 f65 t1679 h1 s0 [] fun00:D11=10/74 food01:D02+D01+V01=10/78 food00*:D01=2/14 - - -
next date > 22 | m16,2,2,2 f65 t1679 h1 s0 [] fun00:D11=10/84 food01:D02+D01+V01=10/88 food00*:D01=2/16 - - -
check > 5 | m16,2,2,2 f70 t1679 h1 s0 [] fun00:D11=10/84 food01:D02+D01+V01=10/88 food00*:D01=2/16 - - -
collect > 188 | m16,2,2,2 f70 t1867 h1 s0 [] fun00:D11=10/0 food01:D02+D01+V01=10/0 food00*:D01=2/0 - - -
# 開到第五館
give 600 60000 > 1 | m4,0,0,0 f602 t60020 h1 s0 [] food00:D02+D01=5/0 - - - - -
ship 0 > 1 | m4,0,0,0 f602 t59960 h1 s0 [] food00*:D02+D01=5/0 - - - - -
build 1 ride > 1 | m4,0,0,0 f596 t59950 h1 s0 [] food00*:D02+D01=5/0 ride00:=0/0 - - - -
build 2 ride > 1 | m4,0,0,0 f590 t59940 h1 s0 [] food00*:D02+D01=5/0 ride00:=0/0 ride00:=0/0 - - -
build 5 shop > 1 | m4,0,0,0 f584 t59930 h1 s0 [] food00*:D02+D01=5/0 ride00:=0/0 ride00:=0/0 - - shop00:=0/0
up 1 > 1 | m4,0,0,0 f576 t59880 h1 s0 [] food00*:D02+D01=5/0 ride01:=0/0 ride00:=0/0 - - shop00:=0/0
up 1 > 1 | m4,0,0,0 f562 t59580 h1 s0 [] food00*:D02+D01=5/0 ride02:=0/0 ride00:=0/0 - - shop00:=0/0
up 1 > 0 | m4,0,0,0 f562 t59580 h1 s0 [] food00*:D02+D01=5/0 ride02:=0/0 ride00:=0/0 - - shop00:=0/0
fish 1 D01 > 1 | m4,0,0,0 f562 t59570 h1 s0 [] food00*:D02+D01=5/0 ride02:D01=2/0 ride00:=0/0 - - shop00:=0/0
fish 5 D04 > 1 | m4,0,0,0 f562 t59270 h1 s0 [] food00*:D02+D01=5/0 ride02:D01=2/0 ride00:=0/0 - - shop00:D04=9/0
open > 1 | m0,0,0,0 f546 t59120 h2 s0 [] food00*:D02+D01=5/0 ride02:D01=2/0 ride00:=0/0 - - shop00:D04=9/0 - - - - - -
build 7 fun > 1 | m0,0,0,0 f540 t59070 h2 s0 [] food00*:D02+D01=5/0 ride02:D01=2/0 ride00:=0/0 - - shop00:D04=9/0 - fun10:=0/0 - - - -
build 8 fun > 1 | m0,0,0,0 f534 t59020 h2 s0 [] food00*:D02+D01=5/0 ride02:D01=2/0 ride00:=0/0 - - shop00:D04=9/0 - fun10:=0/0 fun10:=0/0 - - -
build 11 food > 1 | m0,0,0,0 f528 t58970 h2 s0 [] food00*:D02+D01=5/0 ride02:D01=2/0 ride00:=0/0 - - shop00:D04=9/0 - fun10:=0/0 fun10:=0/0 - - food10:=0/0
up 7 > 1 | m0,0,0,0 f520 t58820 h2 s0 [] food00*:D02+D01=5/0 ride02:D01=2/0 ride00:=0/0 - - shop00:D04=9/0 - fun11:=0/0 fun10:=0/0 - - food10:=0/0
up 7 > 1 | m0,0,0,0 f506 t58220 h2 s0 [] food00*:D02+D01=5/0 ride02:D01=2/0 ride00:=0/0 - - shop00:D04=9/0 - fun12:=0/0 fun10:=0/0 - - food10:=0/0
up 7 > 0 | m0,0,0,0 f506 t58220 h2 s0 [] food00*:D02+D01=5/0 ride02:D01=2/0 ride00:=0/0 - - shop00:D04=9/0 - fun12:=0/0 fun10:=0/0 - - food10:=0/0
fish 7 D05 > 1 | m0,0,0,0 f506 t58210 h2 s0 [] food00*:D02+D01=5/0 ride02:D01=2/0 ride00:=0/0 - - shop00:D04=9/0 - fun12:D05=2/0 fun10:=0/0 - - food10:=0/0
fish 11 D06 > 1 | m0,0,0,0 f506 t58130 h2 s0 [] food00*:D02+D01=5/0 ride02:D01=2/0 ride00:=0/0 - - shop00:D04=9/0 - fun12:D05=2/0 fun10:=0/0 - - food10:D06=5/0
open > 1 | m0,0,0,0 f476 t57130 h3 s0 [] food00*:D02+D01=5/0 ride02:D01=2/0 ride00:=0/0 - - shop00:D04=9/0 - fun12:D05=2/0 fun10:=0/0 - - food10:D06=5/0 - - - - - -
build 13 shop > 1 | m0,0,0,0 f470 t56830 h3 s0 [] food00*:D02+D01=5/0 ride02:D01=2/0 ride00:=0/0 - - shop00:D04=9/0 - fun12:D05=2/0 fun10:=0/0 - - food10:D06=5/0 - shop20:=0/0 - - - -
build 14 shop > 1 | m0,0,0,0 f464 t56530 h3 s0 [] food00*:D02+D01=5/0 ride02:D01=2/0 ride00:=0/0 - - shop00:D04=9/0 - fun12:D05=2/0 fun10:=0/0 - - food10:D06=5/0 - shop20:=0/0 shop20:=0/0 - - -
build 17 ride > 1 | m0,0,0,0 f458 t56230 h3 s0 [] food00*:D02+D01=5/0 ride02:D01=2/0 ride00:=0/0 - - shop00:D04=9/0 - fun12:D05=2/0 fun10:=0/0 - - food10:D06=5/0 - shop20:=0/0 shop20:=0/0 - - ride20:=0/0
up 13 > 1 | m0,0,0,0 f450 t55830 h3 s0 [] food00*:D02+D01=5/0 ride02:D01=2/0 ride00:=0/0 - - shop00:D04=9/0 - fun12:D05=2/0 fun10:=0/0 - - food10:D06=5/0 - shop21:=0/0 shop20:=0/0 - - ride20:=0/0
up 13 > 1 | m0,0,0,0 f436 t54330 h3 s0 [] food00*:D02+D01=5/0 ride02:D01=2/0 ride00:=0/0 - - shop00:D04=9/0 - fun12:D05=2/0 fun10:=0/0 - - food10:D06=5/0 - shop22:=0/0 shop20:=0/0 - - ride20:=0/0
up 13 > 0 | m0,0,0,0 f436 t54330 h3 s0 [] food00*:D02+D01=5/0 ride02:D01=2/0 ride00:=0/0 - - shop00:D04=9/0 - fun12:D05=2/0 fun10:=0/0 - - food10:D06=5/0 - shop22:=0/0 shop20:=0/0 - - ride20:=0/0
fish 13 D06 > 1 | m0,0,0,0 f436 t54250 h3 s0 [] food00*:D02+D01=5/0 ride02:D01=2/0 ride00:=0/0 - - shop00:D04=9/0 - fun12:D05=2/0 fun10:=0/0 - - food10:D06=5/0 - shop22:D06=4/0 shop20:=0/0 - - ride20:=0/0
fish 17 D02 > 1 | m0,0,0,0 f436 t54240 h3 s0 [] food00*:D02+D01=5/0 ride02:D01=2/0 ride00:=0/0 - - shop00:D04=9/0 - fun12:D05=2/0 fun10:=0/0 - - food10:D06=5/0 - shop22:D06=4/0 shop20:=0/0 - - ride20:D02=2/0
open > 1 | m0,0,0,0 f396 t50240 h4 s0 [] food00*:D02+D01=5/0 ride02:D01=2/0 ride00:=0/0 - - shop00:D04=9/0 - fun12:D05=2/0 fun10:=0/0 - - food10:D06=5/0 - shop22:D06=4/0 shop20:=0/0 - - ride20:D02=2/0 - - - - - -
build 19 food > 1 | m0,0,0,0 f390 t49240 h4 s0 [] food00*:D02+D01=5/0 ride02:D01=2/0 ride00:=0/0 - - shop00:D04=9/0 - fun12:D05=2/0 fun10:=0/0 - - food10:D06=5/0 - shop22:D06=4/0 shop20:=0/0 - - ride20:D02=2/0 - food30:=0/0 - - - -
build 20 food > 1 | m0,0,0,0 f384 t48240 h4 s0 [] food00*:D02+D01=5/0 ride02:D01=2/0 ride00:=0/0 - - shop00:D04=9/0 - fun12:D05=2/0 fun10:=0/0 - - food10:D06=5/0 - shop22:D06=4/0 shop20:=0/0 - - ride20:D02=2/0 - food30:=0/0 food30:=0/0 - - -
build 23 fun > 1 | m0,0,0,0 f378 t47240 h4 s0 [] food00*:D02+D01=5/0 ride02:D01=2/0 ride00:=0/0 - - shop00:D04=9/0 - fun12:D05=2/0 fun10:=0/0 - - food10:D06=5/0 - shop22:D06=4/0 shop20:=0/0 - - ride20:D02=2/0 - food30:=0/0 food30:=0/0 - - fun30:=0/0
up 19 > 1 | m0,0,0,0 f370 t46240 h4 s0 [] food00*:D02+D01=5/0 ride02:D01=2/0 ride00:=0/0 - - shop00:D04=9/0 - fun12:D05=2/0 fun10:=0/0 - - food10:D06=5/0 - shop22:D06=4/0 shop20:=0/0 - - ride20:D02=2/0 - food31:=0/0 food30:=0/0 - - fun30:=0/0
up 19 > 1 | m0,0,0,0 f356 t42740 h4 s0 [] food00*:D02+D01=5/0 ride02:D01=2/0 ride00:=0/0 - - shop00:D04=9/0 - fun12:D05=2/0 fun10:=0/0 - - food10:D06=5/0 - shop22:D06=4/0 shop20:=0/0 - - ride20:D02=2/0 - food32:=0/0 food30:=0/0 - - fun30:=0/0
up 19 > 0 | m0,0,0,0 f356 t42740 h4 s0 [] food00*:D02+D01=5/0 ride02:D01=2/0 ride00:=0/0 - - shop00:D04=9/0 - fun12:D05=2/0 fun10:=0/0 - - food10:D06=5/0 - shop22:D06=4/0 shop20:=0/0 - - ride20:D02=2/0 - food32:=0/0 food30:=0/0 - - fun30:=0/0
fish 19 D07 > 1 | m0,0,0,0 f356 t42440 h4 s0 [] food00*:D02+D01=5/0 ride02:D01=2/0 ride00:=0/0 - - shop00:D04=9/0 - fun12:D05=2/0 fun10:=0/0 - - food10:D06=5/0 - shop22:D06=4/0 shop20:=0/0 - - ride20:D02=2/0 - food32:D07=7/0 food30:=0/0 - - fun30:=0/0
fish 23 V02 > 1 | m0,0,0,0 f356 t42430 h4 s0 [] food00*:D02+D01=5/0 ride02:D01=2/0 ride00:=0/0 - - shop00:D04=9/0 - fun12:D05=2/0 fun10:=0/0 - - food10:D06=5/0 - shop22:D06=4/0 shop20:=0/0 - - ride20:D02=2/0 - food32:D07=7/0 food30:=0/0 - - fun30:V02=2/0
open > 1 | m0,0,0,0 f306 t33430 h5 s0 [] food00*:D02+D01=5/0 ride02:D01=2/0 ride00:=0/0 - - shop00:D04=9/0 - fun12:D05=2/0 fun10:=0/0 - - food10:D06=5/0 - shop22:D06=4/0 shop20:=0/0 - - ride20:D02=2/0 - food32:D07=7/0 food30:=0/0 - - fun30:V02=2/0 - - - - - -
build 25 ride > 1 | m0,0,0,0 f300 t30930 h5 s0 [] food00*:D02+D01=5/0 ride02:D01=2/0 ride00:=0/0 - - shop00:D04=9/0 - fun12:D05=2/0 fun10:=0/0 - - food10:D06=5/0 - shop22:D06=4/0 shop20:=0/0 - - ride20:D02=2/0 - food32:D07=7/0 food30:=0/0 - - fun30:V02=2/0 - ride40:=0/0 - - - -
build 26 ride > 1 | m0,0,0,0 f294 t28430 h5 s0 [] food00*:D02+D01=5/0 ride02:D01=2/0 ride00:=0/0 - - shop00:D04=9/0 - fun12:D05=2/0 fun10:=0/0 - - food10:D06=5/0 - shop22:D06=4/0 shop20:=0/0 - - ride20:D02=2/0 - food32:D07=7/0 food30:=0/0 - - fun30:V02=2/0 - ride40:=0/0 ride40:=0/0 - - -
build 29 shop > 1 | m0,0,0,0 f288 t25930 h5 s0 [] food00*:D02+D01=5/0 ride02:D01=2/0 ride00:=0/0 - - shop00:D04=9/0 - fun12:D05=2/0 fun10:=0/0 - - food10:D06=5/0 - shop22:D06=4/0 shop20:=0/0 - - ride20:D02=2/0 - food32:D07=7/0 food30:=0/0 - - fun30:V02=2/0 - ride40:=0/0 ride40:=0/0 - - shop40:=0/0
up 25 > 1 | m0,0,0,0 f280 t23930 h5 s0 [] food00*:D02+D01=5/0 ride02:D01=2/0 ride00:=0/0 - - shop00:D04=9/0 - fun12:D05=2/0 fun10:=0/0 - - food10:D06=5/0 - shop22:D06=4/0 shop20:=0/0 - - ride20:D02=2/0 - food32:D07=7/0 food30:=0/0 - - fun30:V02=2/0 - ride41:=0/0 ride40:=0/0 - - shop40:=0/0
up 25 > 1 | m0,0,0,0 f266 t17930 h5 s0 [] food00*:D02+D01=5/0 ride02:D01=2/0 ride00:=0/0 - - shop00:D04=9/0 - fun12:D05=2/0 fun10:=0/0 - - food10:D06=5/0 - shop22:D06=4/0 shop20:=0/0 - - ride20:D02=2/0 - food32:D07=7/0 food30:=0/0 - - fun30:V02=2/0 - ride42:=0/0 ride40:=0/0 - - shop40:=0/0
up 25 > 0 | m0,0,0,0 f266 t17930 h5 s0 [] food00*:D02+D01=5/0 ride02:D01=2/0 ride00:=0/0 - - shop00:D04=9/0 - fun12:D05=2/0 fun10:=0/0 - - food10:D06=5/0 - shop22:D06=4/0 shop20:=0/0 - - ride20:D02=2/0 - food32:D07=7/0 food30:=0/0 - - fun30:V02=2/0 - ride42:=0/0 ride40:=0/0 - - shop40:=0/0
fish 25 D10 > 1 | m0,0,0,0 f266 t17920 h5 s0 [] food00*:D02+D01=5/0 ride02:D01=2/0 ride00:=0/0 - - shop00:D04=9/0 - fun12:D05=2/0 fun10:=0/0 - - food10:D06=5/0 - shop22:D06=4/0 shop20:=0/0 - - ride20:D02=2/0 - food32:D07=7/0 food30:=0/0 - - fun30:V02=2/0 - ride42:D10=2/0 ride40:=0/0 - - shop40:=0/0
fish 29 D07 > 1 | m0,0,0,0 f266 t17620 h5 s0 [] food00*:D02+D01=5/0 ride02:D01=2/0 ride00:=0/0 - - shop00:D04=9/0 - fun12:D05=2/0 fun10:=0/0 - - food10:D06=5/0 - shop22:D06=4/0 shop20:=0/0 - - ride20:D02=2/0 - food32:D07=7/0 food30:=0/0 - - fun30:V02=2/0 - ride42:D10=2/0 ride40:=0/0 - - shop40:D07=9/0
open > 0 | m0,0,0,0 f266 t17620 h5 s0 [] food00*:D02+D01=5/0 ride02:D01=2/0 ride00:=0/0 - - shop00:D04=9/0 - fun12:D05=2/0 fun10:=0/0 - - food10:D06=5/0 - shop22:D06=4/0 shop20:=0/0 - - ride20:D02=2/0 - food32:D07=7/0 food30:=0/0 - - fun30:V02=2/0 - ride42:D10=2/0 ride40:=0/0 - - shop40:D07=9/0
rec shop > 2 | m0,0,0,2 f266 t17620 h5 s0 [] food00*:D02+D01=5/0 ride02:D01=2/0 ride00:=0/0 - - shop00:D04=9/0 - fun12:D05=2/0 fun10:=0/0 - - food10:D06=5/0 - shop22:D06=4/0 shop20:=0/0 - - ride20:D02=2/0 - food32:D07=7/0 food30:=0/0 - - fun30:V02=2/0 - ride42:D10=2/0 ride40:=0/0 - - shop40:D07=9/0
next class > 49 | m0,0,0,2 f266 t17620 h5 s0 [] food00*:D02+D01=5/5 ride02:D01=2/2 ride00:=0/0 - - shop00:D04=9/9 - fun12:D05=2/2 fun10:=0/0 - - food10:D06=5/5 - shop22:D06=4/4 shop20:=0/0 - - ride20:D02=2/2 - food32:D07=7/7 food30:=0/0 - - fun30:V02=2/2 - ride42:D10=2/2 ride40:=0/0 - - shop40:D07=9/9
collect > 49 | m0,0,0,2 f266 t17669 h5 s0 [] food00*:D02+D01=5/0 ride02:D01=2/0 ride00:=0/0 - - shop00:D04=9/0 - fun12:D05=2/0 fun10:=0/0 - - food10:D06=5/0 - shop22:D06=4/0 shop20:=0/0 - - ride20:D02=2/0 - food32:D07=7/0 food30:=0/0 - - fun30:V02=2/0 - ride42:D10=2/0 ride40:=0/0 - - shop40:D07=9/0
# 亂按
give 6 465 > 1 | m4,0,0,0 f8 t485 h1 s0 [] food00:D02+D01=5/0 - - - - -
build 0 shop > 0 | m4,0,0,0 f8 t485 h1 s0 [] food00:D02+D01=5/0 - - - - -
ship 1 > 0 | m4,0,0,0 f8 t485 h1 s0 [] food00:D02+D01=5/0 - - - - -
build 3 fun > 1 | m4,0,0,0 f2 t475 h1 s0 [] food00:D02+D01=5/0 - - fun00:=0/0 - -
build 0 ride > 0 | m4,0,0,0 f2 t475 h1 s0 [] food00:D02+D01=5/0 - - fun00:=0/0 - -
star 4 > 0 | m4,0,0,0 f2 t475 h1 s0 [] food00:D02+D01=5/0 - - fun00:=0/0 - -
none > 4 | m4,0,0,0 f6 t475 h1 s0 [] food00:D02+D01=5/0 - - fun00:=0/0 - -
next class > 5 | m4,0,0,0 f6 t475 h1 s0 [] food00:D02+D01=5/5 - - fun00:=0/0 - -
take 2 1 > 0 | m4,0,0,0 f6 t475 h1 s0 [] food00:D02+D01=5/5 - - fun00:=0/0 - -
fish 3 V01 > 1 | m4,0,0,0 f6 t395 h1 s0 [] food00:D02+D01=5/5 - - fun00:V01=5/0 - -
rec fun > 2 | m4,0,2,0 f6 t395 h1 s0 [] food00:D02+D01=5/5 - - fun00:V01=5/0 - -
rec shop > 1 | m4,0,2,1 f6 t395 h1 s0 [] food00:D02+D01=5/5 - - fun00:V01=5/0 - -
next class > 10 | m4,0,2,1 f6 t395 h1 s0 [] food00:D02+D01=5/10 - - fun00:V01=5/5 - -
fish 1 D10 > 0 | m4,0,2,1 f6 t395 h1 s0 [] food00:D02+D01=5/10 - - fun00:V01=5/5 - -
rec any > 2 | m4,0,2,1 f8 t395 h1 s0 [] food00:D02+D01=5/10 - - fun00:V01=5/5 - -
rec ride > 1 | m4,1,2,1 f8 t395 h1 s0 [] food00:D02+D01=5/10 - - fun00:V01=5/5 - -
build 3 ride > 0 | m4,1,2,1 f8 t395 h1 s0 [] food00:D02+D01=5/10 - - fun00:V01=5/5 - -
collect > 15 | m4,1,2,1 f8 t410 h1 s0 [] food00:D02+D01=5/0 - - fun00:V01=5/0 - -
check > 5 | m4,1,2,1 f13 t410 h1 s0 [] food00:D02+D01=5/0 - - fun00:V01=5/0 - -
fish 2 D12 > 0 | m4,1,2,1 f13 t410 h1 s0 [] food00:D02+D01=5/0 - - fun00:V01=5/0 - -
up 2 > 0 | m4,1,2,1 f13 t410 h1 s0 [] food00:D02+D01=5/0 - - fun00:V01=5/0 - -
collect > 0 | m4,1,2,1 f13 t410 h1 s0 [] food00:D02+D01=5/0 - - fun00:V01=5/0 - -
rec shop > 1 | m4,1,2,2 f13 t410 h1 s0 [] food00:D02+D01=5/0 - - fun00:V01=5/0 - -
rec ride > 0 | m4,1,2,2 f13 t410 h1 s0 [] food00:D02+D01=5/0 - - fun00:V01=5/0 - -
collect > 0 | m4,1,2,2 f13 t410 h1 s0 [] food00:D02+D01=5/0 - - fun00:V01=5/0 - -
next class > 10 | m4,1,2,2 f13 t410 h1 s0 [] food00:D02+D01=5/5 - - fun00:V01=5/5 - -
ship 0 > 1 | m4,1,2,2 f13 t350 h1 s0 [] food00*:D02+D01=5/5 - - fun00:V01=5/5 - -
rec ride > 2 | m4,3,2,2 f13 t350 h1 s0 [] food00*:D02+D01=5/5 - - fun00:V01=5/5 - -
rec any > 1 | m4,3,2,2 f14 t350 h1 s0 [] food00*:D02+D01=5/5 - - fun00:V01=5/5 - -
build 3 fun > 0 | m4,3,2,2 f14 t350 h1 s0 [] food00*:D02+D01=5/5 - - fun00:V01=5/5 - -
next photo > 10 | m4,3,2,2 f14 t350 h1 s0 [] food00*:D02+D01=5/10 - - fun00:V01=5/10 - -
build 0 ride > 0 | m4,3,2,2 f14 t350 h1 s0 [] food00*:D02+D01=5/10 - - fun00:V01=5/10 - -
next date > 0 | m4,3,2,2 f14 t350 h1 s0 [] food00*:D02+D01=5/10 - - fun00:V01=5/10 - -
check > 5 | m4,3,2,2 f19 t350 h1 s0 [] food00*:D02+D01=5/10 - - fun00:V01=5/10 - -
fish 2 F02 > 0 | m4,3,2,2 f19 t350 h1 s0 [] food00*:D02+D01=5/10 - - fun00:V01=5/10 - -
rec ride > 2 | m4,5,2,2 f19 t350 h1 s0 [] food00*:D02+D01=5/10 - - fun00:V01=5/10 - -
fish 4 D05 > 0 | m4,5,2,2 f19 t350 h1 s0 [] food00*:D02+D01=5/10 - - fun00:V01=5/10 - -
fish 3 D06 > 1 | m4,5,2,2 f19 t270 h1 s0 [] food00*:D02+D01=5/10 - - fun00:V01+D06=10/10 - -
build 3 shop > 0 | m4,5,2,2 f19 t270 h1 s0 [] food00*:D02+D01=5/10 - - fun00:V01+D06=10/10 - -
star 3 > 1 | m4,5,2,2 f19 t270 h1 s3 [] food00*:D02+D01=5/10 - - fun00:V01+D06=10/10 - -
give 6 599 > 1 | m4,5,2,2 f25 t869 h1 s3 [] food00*:D02+D01=5/10 - - fun00:V01+D06=10/10 - -
fish 5 D07 > 0 | m4,5,2,2 f25 t869 h1 s3 [] food00*:D02+D01=5/10 - - fun00:V01+D06=10/10 - -
collect > 20 | m4,5,2,2 f25 t889 h1 s3 [] food00*:D02+D01=5/0 - - fun00:V01+D06=10/0 - -
rec food > 1 | m5,5,2,2 f25 t889 h1 s3 [] food00*:D02+D01=5/0 - - fun00:V01+D06=10/0 - -
fish 3 D06 > 0 | m5,5,2,2 f25 t889 h1 s3 [] food00*:D02+D01=5/0 - - fun00:V01+D06=10/0 - -
build 5 shop > 1 | m5,5,2,0 f21 t879 h1 s3 [] food00*:D02+D01=5/0 - - fun00:V01+D06=10/0 - shop00:=0/0
rec any > 1 | m5,5,2,0 f22 t879 h1 s3 [] food00*:D02+D01=5/0 - - fun00:V01+D06=10/0 - shop00:=0/0
fish 0 D04 > 0 | m5,5,2,0 f22 t879 h1 s3 [] food00*:D02+D01=5/0 - - fun00:V01+D06=10/0 - shop00:=0/0
star 3 > 1 | m5,5,2,0 f22 t879 h1 s3 [] food00*:D02+D01=5/0 - - fun00:V01+D06=10/0 - shop00:=0/0
star 1 > 0 | m5,5,2,0 f22 t879 h1 s3 [] food00*:D02+D01=5/0 - - fun00:V01+D06=10/0 - shop00:=0/0
build 3 ride > 0 | m5,5,2,0 f22 t879 h1 s3 [] food00*:D02+D01=5/0 - - fun00:V01+D06=10/0 - shop00:=0/0
build 2 food > 1 | m0,5,2,0 f21 t869 h1 s3 [] food00*:D02+D01=5/0 - food00:=0/0 fun00:V01+D06=11/0 - shop00:=0/0
take 5 0 > 0 | m0,5,2,0 f21 t869 h1 s3 [] food00*:D02+D01=5/0 - food00:=0/0 fun00:V01+D06=11/0 - shop00:=0/0
rec food > 0 | m0,5,2,0 f21 t869 h1 s3 [] food00*:D02+D01=5/0 - food00:=0/0 fun00:V01+D06=11/0 - shop00:=0/0
open > 1 | m0,0,0,0 f8 t719 h2 s3 [] food00*:D02+D01=5/0 - food00:=0/0 fun00:V01+D06=11/0 - shop00:=0/0 - - - - - -
rec fun > 0 | m0,0,0,0 f8 t719 h2 s3 [] food00*:D02+D01=5/0 - food00:=0/0 fun00:V01+D06=11/0 - shop00:=0/0 - - - - - -
build 5 food > 0 | m0,0,0,0 f8 t719 h2 s3 [] food00*:D02+D01=5/0 - food00:=0/0 fun00:V01+D06=11/0 - shop00:=0/0 - - - - - -
fish 0 D04 > 0 | m0,0,0,0 f8 t719 h2 s3 [] food00*:D02+D01=5/0 - food00:=0/0 fun00:V01+D06=11/0 - shop00:=0/0 - - - - - -
build 0 ride > 0 | m0,0,0,0 f8 t719 h2 s3 [] food00*:D02+D01=5/0 - food00:=0/0 fun00:V01+D06=11/0 - shop00:=0/0 - - - - - -
rec any > 0 | m0,0,0,0 f8 t719 h2 s3 [] food00*:D02+D01=5/0 - food00:=0/0 fun00:V01+D06=11/0 - shop00:=0/0 - - - - - -
build 7 food > 1 | m0,0,0,0 f2 t669 h2 s3 [] food00*:D02+D01=5/0 - food00:=0/0 fun00:V01+D06=11/0 - shop00:=0/0 - food10:=0/0 - - - -
next class > 16 | m0,0,0,0 f2 t669 h2 s3 [] food00*:D02+D01=5/5 - food00:=0/0 fun00:V01+D06=11/11 - shop00:=0/0 - food10:=0/0 - - - -
take 6 0 > 0 | m0,0,0,0 f2 t669 h2 s3 [] food00*:D02+D01=5/5 - food00:=0/0 fun00:V01+D06=11/11 - shop00:=0/0 - food10:=0/0 - - - -
none > 4 | m0,0,0,0 f6 t669 h2 s3 [] food00*:D02+D01=5/5 - food00:=0/0 fun00:V01+D06=11/11 - shop00:=0/0 - food10:=0/0 - - - -
up 5 > 0 | m0,0,0,0 f6 t669 h2 s3 [] food00*:D02+D01=5/5 - food00:=0/0 fun00:V01+D06=11/11 - shop00:=0/0 - food10:=0/0 - - - -
fish 5 D10 > 1 | m0,0,0,0 f6 t659 h2 s3 [] food00*:D02+D01=5/5 - food00:=0/0 fun00:V01+D06=11/11 - shop00:D10=2/0 - food10:=0/0 - - - -
rec food > 0 | m0,0,0,0 f6 t659 h2 s3 [] food00*:D02+D01=5/5 - food00:=0/0 fun00:V01+D06=11/11 - shop00:D10=2/0 - food10:=0/0 - - - -
fish 3 F03 > 0 | m0,0,0,0 f6 t659 h2 s3 [] food00*:D02+D01=5/5 - food00:=0/0 fun00:V01+D06=11/11 - shop00:D10=2/0 - food10:=0/0 - - - -
next date > 18 | m0,0,0,0 f6 t659 h2 s3 [] food00*:D02+D01=5/10 - food00:=0/0 fun00:V01+D06=11/22 - shop00:D10=2/2 - food10:=0/0 - - - -
next date > 0 | m0,0,0,0 f6 t659 h2 s3 [] food00*:D02+D01=5/10 - food00:=0/0 fun00:V01+D06=11/22 - shop00:D10=2/2 - food10:=0/0 - - - -
build 3 fun > 0 | m0,0,0,0 f6 t659 h2 s3 [] food00*:D02+D01=5/10 - food00:=0/0 fun00:V01+D06=11/22 - shop00:D10=2/2 - food10:=0/0 - - - -
fish 5 D06 > 1 | m0,0,0,0 f6 t579 h2 s3 [] food00*:D02+D01=5/10 - food00:=0/0 fun00:V01+D06=11/22 - shop00:D10+D06=7/2 - food10:=0/0 - - - -
next class > 0 | m0,0,0,0 f6 t579 h2 s3 [] food00*:D02+D01=5/10 - food00:=0/0 fun00:V01+D06=11/22 - shop00:D10+D06=7/2 - food10:=0/0 - - - -
rec fun > 2 | m0,0,2,0 f6 t579 h2 s3 [] food00*:D02+D01=5/10 - food00:=0/0 fun00:V01+D06=11/22 - shop00:D10+D06=7/2 - food10:=0/0 - - - -
fish 0 D07 > 0 | m0,0,2,0 f6 t579 h2 s3 [] food00*:D02+D01=5/10 - food00:=0/0 fun00:V01+D06=11/22 - shop00:D10+D06=7/2 - food10:=0/0 - - - -
fish 4 V03 > 0 | m0,0,2,0 f6 t579 h2 s3 [] food00*:D02+D01=5/10 - food00:=0/0 fun00:V01+D06=11/22 - shop00:D10+D06=7/2 - food10:=0/0 - - - -
next photo > 23 | m0,0,2,0 f6 t579 h2 s3 [] food00*:D02+D01=5/15 - food00:=0/0 fun00:V01+D06=11/33 - shop00:D10+D06=7/9 - food10:=0/0 - - - -
build 0 shop > 0 | m0,0,2,0 f6 t579 h2 s3 [] food00*:D02+D01=5/15 - food00:=0/0 fun00:V01+D06=11/33 - shop00:D10+D06=7/9 - food10:=0/0 - - - -
up 1 > 0 | m0,0,2,0 f6 t579 h2 s3 [] food00*:D02+D01=5/15 - food00:=0/0 fun00:V01+D06=11/33 - shop00:D10+D06=7/9 - food10:=0/0 - - - -
rec shop > 2 | m0,0,2,2 f6 t579 h2 s3 [] food00*:D02+D01=5/15 - food00:=0/0 fun00:V01+D06=11/33 - shop00:D10+D06=7/9 - food10:=0/0 - - - -
give 2 2345 > 1 | m0,0,2,2 f8 t2924 h2 s3 [] food00*:D02+D01=5/15 - food00:=0/0 fun00:V01+D06=11/33 - shop00:D10+D06=7/9 - food10:=0/0 - - - -
build 10 food > 1 | m0,0,2,2 f2 t2874 h2 s3 [] food00*:D02+D01=5/15 - food00:=0/0 fun00:V01+D06=11/33 - shop00:D10+D06=7/9 - food10:=0/0 - - food10:=0/0 -
build 2 food > 0 | m0,0,2,2 f2 t2874 h2 s3 [] food00*:D02+D01=5/15 - food00:=0/0 fun00:V01+D06=11/33 - shop00:D10+D06=7/9 - food10:=0/0 - - food10:=0/0 -
rec any > 1 | m0,0,2,2 f3 t2874 h2 s3 [] food00*:D02+D01=5/15 - food00:=0/0 fun00:V01+D06=11/33 - shop00:D10+D06=7/9 - food10:=0/0 - - food10:=0/0 -
build 7 fun > 0 | m0,0,2,2 f3 t2874 h2 s3 [] food00*:D02+D01=5/15 - food00:=0/0 fun00:V01+D06=11/33 - shop00:D10+D06=7/9 - food10:=0/0 - - food10:=0/0 -
up 4 > 0 | m0,0,2,2 f3 t2874 h2 s3 [] food00*:D02+D01=5/15 - food00:=0/0 fun00:V01+D06=11/33 - shop00:D10+D06=7/9 - food10:=0/0 - - food10:=0/0 -
build 6 shop > 1 | m0,0,0,0 f0 t2824 h2 s3 [] food00*:D02+D01=5/15 - food00:=0/0 fun00:V01+D06=11/33 - shop00:D10+D06=7/9 shop10:=0/0 food10:=0/0 - - food10:=0/0 -
fish 11 D07 > 0 | m0,0,0,0 f0 t2824 h2 s3 [] food00*:D02+D01=5/15 - food00:=0/0 fun00:V01+D06=11/33 - shop00:D10+D06=7/9 shop10:=0/0 food10:=0/0 - - food10:=0/0 -
build 8 ride > 0 | m0,0,0,0 f0 t2824 h2 s3 [] food00*:D02+D01=5/15 - food00:=0/0 fun00:V01+D06=11/33 - shop00:D10+D06=7/9 shop10:=0/0 food10:=0/0 - - food10:=0/0 -
fish 11 D12 > 0 | m0,0,0,0 f0 t2824 h2 s3 [] food00*:D02+D01=5/15 - food00:=0/0 fun00:V01+D06=11/33 - shop00:D10+D06=7/9 shop10:=0/0 food10:=0/0 - - food10:=0/0 -
ship 8 > 0 | m0,0,0,0 f0 t2824 h2 s3 [] food00*:D02+D01=5/15 - food00:=0/0 fun00:V01+D06=11/33 - shop00:D10+D06=7/9 shop10:=0/0 food10:=0/0 - - food10:=0/0 -
collect > 57 | m0,0,0,0 f0 t2881 h2 s3 [] food00*:D02+D01=5/0 - food00:=0/0 fun00:V01+D06=11/0 - shop00:D10+D06=7/0 shop10:=0/0 food10:=0/0 - - food10:=0/0 -
none > 0 | m0,0,0,0 f0 t2881 h2 s3 [] food00*:D02+D01=5/0 - food00:=0/0 fun00:V01+D06=11/0 - shop00:D10+D06=7/0 shop10:=0/0 food10:=0/0 - - food10:=0/0 -
none > 0 | m0,0,0,0 f0 t2881 h2 s3 [] food00*:D02+D01=5/0 - food00:=0/0 fun00:V01+D06=11/0 - shop00:D10+D06=7/0 shop10:=0/0 food10:=0/0 - - food10:=0/0 -
next date > 23 | m0,0,0,0 f0 t2881 h2 s3 [] food00*:D02+D01=5/5 - food00:=0/0 fun00:V01+D06=11/11 - shop00:D10+D06=7/7 shop10:=0/0 food10:=0/0 - - food10:=0/0 -
next photo > 0 | m0,0,0,0 f0 t2881 h2 s3 [] food00*:D02+D01=5/5 - food00:=0/0 fun00:V01+D06=11/11 - shop00:D10+D06=7/7 shop10:=0/0 food10:=0/0 - - food10:=0/0 -
ship 6 > 1 | m0,0,0,0 f0 t2821 h2 s3 [] food00*:D02+D01=5/5 - food00:=0/0 fun00:V01+D06=11/11 - shop00:D10+D06=7/7 shop10*:=0/0 food10:=0/0 - - food10:=0/0 -
up 9 > 0 | m0,0,0,0 f0 t2821 h2 s3 [] food00*:D02+D01=5/5 - food00:=0/0 fun00:V01+D06=11/11 - shop00:D10+D06=7/7 shop10*:=0/0 food10:=0/0 - - food10:=0/0 -
star 4 > 0 | m0,0,0,0 f0 t2821 h2 s3 [] food00*:D02+D01=5/5 - food00:=0/0 fun00:V01+D06=11/11 - shop00:D10+D06=7/7 shop10*:=0/0 food10:=0/0 - - food10:=0/0 -
fish 1 D06 > 0 | m0,0,0,0 f0 t2821 h2 s3 [] food00*:D02+D01=5/5 - food00:=0/0 fun00:V01+D06=11/11 - shop00:D10+D06=7/7 shop10*:=0/0 food10:=0/0 - - food10:=0/0 -
next photo > 0 | m0,0,0,0 f0 t2821 h2 s3 [] food00*:D02+D01=5/5 - food00:=0/0 fun00:V01+D06=11/11 - shop00:D10+D06=7/7 shop10*:=0/0 food10:=0/0 - - food10:=0/0 -
build 8 shop > 0 | m0,0,0,0 f0 t2821 h2 s3 [] food00*:D02+D01=5/5 - food00:=0/0 fun00:V01+D06=11/11 - shop00:D10+D06=7/7 shop10*:=0/0 food10:=0/0 - - food10:=0/0 -
rec ride > 2 | m0,2,0,0 f0 t2821 h2 s3 [] food00*:D02+D01=5/5 - food00:=0/0 fun00:V01+D06=11/11 - shop00:D10+D06=7/7 shop10*:=0/0 food10:=0/0 - - food10:=0/0 -
rec fun > 1 | m0,2,1,0 f0 t2821 h2 s3 [] food00*:D02+D01=5/5 - food00:=0/0 fun00:V01+D06=11/11 - shop00:D10+D06=7/7 shop10*:=0/0 food10:=0/0 - - food10:=0/0 -
up 11 > 0 | m0,2,1,0 f0 t2821 h2 s3 [] food00*:D02+D01=5/5 - food00:=0/0 fun00:V01+D06=11/11 - shop00:D10+D06=7/7 shop10*:=0/0 food10:=0/0 - - food10:=0/0 -
rec any > 1 | m0,2,1,0 f1 t2821 h2 s3 [] food00*:D02+D01=5/5 - food00:=0/0 fun00:V01+D06=11/11 - shop00:D10+D06=7/7 shop10*:=0/0 food10:=0/0 - - food10:=0/0 -
fish 3 F02 > 0 | m0,2,1,0 f1 t2821 h2 s3 [] food00*:D02+D01=5/5 - food00:=0/0 fun00:V01+D06=11/11 - shop00:D10+D06=7/7 shop10*:=0/0 food10:=0/0 - - food10:=0/0 -
build 5 food > 0 | m0,2,1,0 f1 t2821 h2 s3 [] food00*:D02+D01=5/5 - food00:=0/0 fun00:V01+D06=11/11 - shop00:D10+D06=7/7 shop10*:=0/0 food10:=0/0 - - food10:=0/0 -
rec shop > 0 | m0,2,1,0 f1 t2821 h2 s3 [] food00*:D02+D01=5/5 - food00:=0/0 fun00:V01+D06=11/11 - shop00:D10+D06=7/7 shop10*:=0/0 food10:=0/0 - - food10:=0/0 -
rec fun > 0 | m0,2,1,0 f1 t2821 h2 s3 [] food00*:D02+D01=5/5 - food00:=0/0 fun00:V01+D06=11/11 - shop00:D10+D06=7/7 shop10*:=0/0 food10:=0/0 - - food10:=0/0 -
build 6 fun > 0 | m0,2,1,0 f1 t2821 h2 s3 [] food00*:D02+D01=5/5 - food00:=0/0 fun00:V01+D06=11/11 - shop00:D10+D06=7/7 shop10*:=0/0 food10:=0/0 - - food10:=0/0 -
rec ride > 0 | m0,2,1,0 f1 t2821 h2 s3 [] food00*:D02+D01=5/5 - food00:=0/0 fun00:V01+D06=11/11 - shop00:D10+D06=7/7 shop10*:=0/0 food10:=0/0 - - food10:=0/0 -
move 8 5 > 1 | m0,2,1,0 f1 t2821 h2 s3 [] food00*:D02+D01=5/5 - food00:=0/0 fun00:V01+D06=11/11 - - shop10*:=0/0 food10:=0/0 shop00:D10+D06=8/7 - food10:=0/0 -
next photo > 24 | m0,2,1,0 f1 t2821 h2 s3 [] food00*:D02+D01=5/10 - food00:=0/0 fun00:V01+D06=11/22 - - shop10*:=0/0 food10:=0/0 shop00:D10+D06=8/15 - food10:=0/0 -
ship 9 > 0 | m0,2,1,0 f1 t2821 h2 s3 [] food00*:D02+D01=5/10 - food00:=0/0 fun00:V01+D06=11/22 - - shop10*:=0/0 food10:=0/0 shop00:D10+D06=8/15 - food10:=0/0 -
collect > 47 | m0,2,1,0 f1 t2868 h2 s3 [] food00*:D02+D01=5/0 - food00:=0/0 fun00:V01+D06=11/0 - - shop10*:=0/0 food10:=0/0 shop00:D10+D06=8/0 - food10:=0/0 -
next class > 0 | m0,2,1,0 f1 t2868 h2 s3 [] food00*:D02+D01=5/0 - food00:=0/0 fun00:V01+D06=11/0 - - shop10*:=0/0 food10:=0/0 shop00:D10+D06=8/0 - food10:=0/0 -
build 7 shop > 0 | m0,2,1,0 f1 t2868 h2 s3 [] food00*:D02+D01=5/0 - food00:=0/0 fun00:V01+D06=11/0 - - shop10*:=0/0 food10:=0/0 shop00:D10+D06=8/0 - food10:=0/0 -
move 8 8 > 1 | m0,2,1,0 f1 t2868 h2 s3 [] food00*:D02+D01=5/0 - food00:=0/0 fun00:V01+D06=11/0 - - shop10*:=0/0 food10:=0/0 shop00:D10+D06=8/0 - food10:=0/0 -
collect > 0 | m0,2,1,0 f1 t2868 h2 s3 [] food00*:D02+D01=5/0 - food00:=0/0 fun00:V01+D06=11/0 - - shop10*:=0/0 food10:=0/0 shop00:D10+D06=8/0 - food10:=0/0 -
give 7 1428 > 1 | m0,2,1,0 f8 t4296 h2 s3 [] food00*:D02+D01=5/0 - food00:=0/0 fun00:V01+D06=11/0 - - shop10*:=0/0 food10:=0/0 shop00:D10+D06=8/0 - food10:=0/0 -
up 0 > 1 | m0,2,1,0 f0 t4246 h2 s3 [] food01*:D02+D01=5/0 - food00:=0/0 fun00:V01+D06=11/0 - - shop10*:=0/0 food10:=0/0 shop00:D10+D06=8/0 - food10:=0/0 -
collect > 0 | m0,2,1,0 f0 t4246 h2 s3 [] food01*:D02+D01=5/0 - food00:=0/0 fun00:V01+D06=11/0 - - shop10*:=0/0 food10:=0/0 shop00:D10+D06=8/0 - food10:=0/0 -
rec fun > 2 | m0,2,3,0 f0 t4246 h2 s3 [] food01*:D02+D01=5/0 - food00:=0/0 fun00:V01+D06=11/0 - - shop10*:=0/0 food10:=0/0 shop00:D10+D06=8/0 - food10:=0/0 -
star 3 > 1 | m0,2,3,0 f0 t4246 h2 s3 [] food01*:D02+D01=5/0 - food00:=0/0 fun00:V01+D06=11/0 - - shop10*:=0/0 food10:=0/0 shop00:D10+D06=8/0 - food10:=0/0 -
up 4 > 0 | m0,2,3,0 f0 t4246 h2 s3 [] food01*:D02+D01=5/0 - food00:=0/0 fun00:V01+D06=11/0 - - shop10*:=0/0 food10:=0/0 shop00:D10+D06=8/0 - food10:=0/0 -
rec any > 1 | m0,2,3,0 f1 t4246 h2 s3 [] food01*:D02+D01=5/0 - food00:=0/0 fun00:V01+D06=11/0 - - shop10*:=0/0 food10:=0/0 shop00:D10+D06=8/0 - food10:=0/0 -
build 0 ride > 0 | m0,2,3,0 f1 t4246 h2 s3 [] food01*:D02+D01=5/0 - food00:=0/0 fun00:V01+D06=11/0 - - shop10*:=0/0 food10:=0/0 shop00:D10+D06=8/0 - food10:=0/0 -
star 4 > 0 | m0,2,3,0 f1 t4246 h2 s3 [] food01*:D02+D01=5/0 - food00:=0/0 fun00:V01+D06=11/0 - - shop10*:=0/0 food10:=0/0 shop00:D10+D06=8/0 - food10:=0/0 -
rec fun > 1 | m0,2,4,0 f1 t4246 h2 s3 [] food01*:D02+D01=5/0 - food00:=0/0 fun00:V01+D06=11/0 - - shop10*:=0/0 food10:=0/0 shop00:D10+D06=8/0 - food10:=0/0 -
star 0 > 1 | m0,2,4,0 f1 t4246 h2 s0 [] food01*:D02+D01=5/0 - food00:=0/0 fun00:V01+D06=11/0 - - shop10*:=0/0 food10:=0/0 shop00:D10+D06=8/0 - food10:=0/0 -
rec food > 0 | m0,2,4,0 f1 t4246 h2 s0 [] food01*:D02+D01=5/0 - food00:=0/0 fun00:V01+D06=11/0 - - shop10*:=0/0 food10:=0/0 shop00:D10+D06=8/0 - food10:=0/0 -
fish 5 D05 > 0 | m0,2,4,0 f1 t4246 h2 s0 [] food01*:D02+D01=5/0 - food00:=0/0 fun00:V01+D06=11/0 - - shop10*:=0/0 food10:=0/0 shop00:D10+D06=8/0 - food10:=0/0 -
fish 2 D06 > 1 | m0,2,4,0 f1 t4166 h2 s0 [] food01*:D02+D01=5/0 - food00:D06=6/0 fun00:V01+D06=11/0 - - shop10*:=0/0 food10:=0/0 shop00:D10+D06=8/0 - food10:=0/0 -
rec food > 0 | m0,2,4,0 f1 t4166 h2 s0 [] food01*:D02+D01=5/0 - food00:D06=6/0 fun00:V01+D06=11/0 - - shop10*:=0/0 food10:=0/0 shop00:D10+D06=8/0 - food10:=0/0 -
build 9 shop > 0 | m0,2,4,0 f1 t4166 h2 s0 [] food01*:D02+D01=5/0 - food00:D06=6/0 fun00:V01+D06=11/0 - - shop10*:=0/0 food10:=0/0 shop00:D10+D06=8/0 - food10:=0/0 -
take 6 2 > 0 | m0,2,4,0 f1 t4166 h2 s0 [] food01*:D02+D01=5/0 - food00:D06=6/0 fun00:V01+D06=11/0 - - shop10*:=0/0 food10:=0/0 shop00:D10+D06=8/0 - food10:=0/0 -
move 7 11 > 1 | m0,2,4,0 f1 t4166 h2 s0 [] food01*:D02+D01=5/0 - food00:D06=6/0 fun00:V01+D06=11/0 - - shop10*:=0/0 - shop00:D10+D06=7/0 - food10:=0/0 food10:=0/0
next date > 34 | m0,2,4,0 f1 t4166 h2 s0 [] food01*:D02+D01=5/10 - food00:D06=6/6 fun00:V01+D06=11/11 - - shop10*:=0/0 - shop00:D10+D06=7/7 - food10:=0/0 food10:=0/0
fish 10 D02 > 1 | m0,2,4,0 f1 t4156 h2 s0 [] food01*:D02+D01=5/10 - food00:D06=6/6 fun00:V01+D06=11/11 - - shop10*:=0/0 - shop00:D10+D06=7/7 - food10:D02=2/0 food10:=0/0
next class > 0 | m0,2,4,0 f1 t4156 h2 s0 [] food01*:D02+D01=5/10 - food00:D06=6/6 fun00:V01+D06=11/11 - - shop10*:=0/0 - shop00:D10+D06=7/7 - food10:D02=2/0 food10:=0/0
rec food > 2 | m2,2,4,0 f1 t4156 h2 s0 [] food01*:D02+D01=5/10 - food00:D06=6/6 fun00:V01+D06=11/11 - - shop10*:=0/0 - shop00:D10+D06=7/7 - food10:D02=2/0 food10:=0/0
take 4 2 > 0 | m2,2,4,0 f1 t4156 h2 s0 [] food01*:D02+D01=5/10 - food00:D06=6/6 fun00:V01+D06=11/11 - - shop10*:=0/0 - shop00:D10+D06=7/7 - food10:D02=2/0 food10:=0/0
move 7 2 > 1 | m2,2,4,0 f1 t4156 h2 s0 [] food01*:D02+D01=5/10 - - fun00:V01+D06=10/11 - - shop10*:=0/0 food00:D06=6/6 shop00:D10+D06=8/7 - food10:D02=2/0 food10:=0/0
check > 5 | m2,2,4,0 f6 t4156 h2 s0 [] food01*:D02+D01=5/10 - - fun00:V01+D06=10/11 - - shop10*:=0/0 food00:D06=6/6 shop00:D10+D06=8/7 - food10:D02=2/0 food10:=0/0
rec any > 1 | m2,2,4,0 f7 t4156 h2 s0 [] food01*:D02+D01=5/10 - - fun00:V01+D06=10/11 - - shop10*:=0/0 food00:D06=6/6 shop00:D10+D06=8/7 - food10:D02=2/0 food10:=0/0
up 9 > 0 | m2,2,4,0 f7 t4156 h2 s0 [] food01*:D02+D01=5/10 - - fun00:V01+D06=10/11 - - shop10*:=0/0 food00:D06=6/6 shop00:D10+D06=8/7 - food10:D02=2/0 food10:=0/0
build 0 food > 0 | m2,2,4,0 f7 t4156 h2 s0 [] food01*:D02+D01=5/10 - - fun00:V01+D06=10/11 - - shop10*:=0/0 food00:D06=6/6 shop00:D10+D06=8/7 - food10:D02=2/0 food10:=0/0
fish 3 D06 > 0 | m2,2,4,0 f7 t4156 h2 s0 [] food01*:D02+D01=5/10 - - fun00:V01+D06=10/11 - - shop10*:=0/0 food00:D06=6/6 shop00:D10+D06=8/7 - food10:D02=2/0 food10:=0/0
rec shop > 1 | m2,2,4,1 f7 t4156 h2 s0 [] food01*:D02+D01=5/10 - - fun00:V01+D06=10/11 - - shop10*:=0/0 food00:D06=6/6 shop00:D10+D06=8/7 - food10:D02=2/0 food10:=0/0
next date > 36 | m2,2,4,1 f7 t4156 h2 s0 [] food01*:D02+D01=5/20 - - fun00:V01+D06=10/21 - - shop10*:=0/0 food00:D06=6/12 shop00:D10+D06=8/15 - food10:D02=2/2 food10:=0/0
open > 0 | m2,2,4,1 f7 t4156 h2 s0 [] food01*:D02+D01=5/20 - - fun00:V01+D06=10/21 - - shop10*:=0/0 food00:D06=6/12 shop00:D10+D06=8/15 - food10:D02=2/2 food10:=0/0
move 3 3 > 1 | m2,2,4,1 f7 t4156 h2 s0 [] food01*:D02+D01=5/20 - - fun00:V01+D06=10/21 - - shop10*:=0/0 food00:D06=6/12 shop00:D10+D06=8/15 - food10:D02=2/2 food10:=0/0
next class > 0 | m2,2,4,1 f7 t4156 h2 s0 [] food01*:D02+D01=5/20 - - fun00:V01+D06=10/21 - - shop10*:=0/0 food00:D06=6/12 shop00:D10+D06=8/15 - food10:D02=2/2 food10:=0/0
ship 4 > 0 | m2,2,4,1 f7 t4156 h2 s0 [] food01*:D02+D01=5/20 - - fun00:V01+D06=10/21 - - shop10*:=0/0 food00:D06=6/12 shop00:D10+D06=8/15 - food10:D02=2/2 food10:=0/0
rec any > 2 | m2,2,4,1 f9 t4156 h2 s0 [] food01*:D02+D01=5/20 - - fun00:V01+D06=10/21 - - shop10*:=0/0 food00:D06=6/12 shop00:D10+D06=8/15 - food10:D02=2/2 food10:=0/0
open > 0 | m2,2,4,1 f9 t4156 h2 s0 [] food01*:D02+D01=5/20 - - fun00:V01+D06=10/21 - - shop10*:=0/0 food00:D06=6/12 shop00:D10+D06=8/15 - food10:D02=2/2 food10:=0/0
rec food > 1 | m3,2,4,1 f9 t4156 h2 s0 [] food01*:D02+D01=5/20 - - fun00:V01+D06=10/21 - - shop10*:=0/0 food00:D06=6/12 shop00:D10+D06=8/15 - food10:D02=2/2 food10:=0/0
move 11 8 > 1 | m3,2,4,1 f9 t4156 h2 s0 [] food01*:D02+D01=5/20 - - fun00:V01+D06=10/21 - - shop10*:=0/0 food00:D06=5/12 food10:=0/0 - food10:D02=2/2 shop00:D10+D06=8/15
build 2 ride > 1 | m3,0,4,1 f5 t4146 h2 s0 [] food01*:D02+D01=5/20 - ride00:=0/0 fun00:V01+D06=11/21 - - shop10*:=0/0 food00:D06=5/12 food10:=0/0 - food10:D02=2/2 shop00:D10+D06=8/15
give 23 1596 > 1 | m3,0,4,1 f28 t5742 h2 s0 [] food01*:D02+D01=5/20 - ride00:=0/0 fun00:V01+D06=11/21 - - shop10*:=0/0 food00:D06=5/12 food10:=0/0 - food10:D02=2/2 shop00:D10+D06=8/15
star 0 > 1 | m3,0,4,1 f28 t5742 h2 s0 [] food01*:D02+D01=5/20 - ride00:=0/0 fun00:V01+D06=11/21 - - shop10*:=0/0 food00:D06=5/12 food10:=0/0 - food10:D02=2/2 shop00:D10+D06=8/15
fish 6 D08 > 1 | m3,0,4,1 f28 t5662 h2 s0 [] food01*:D02+D01=5/20 - ride00:=0/0 fun00:V01+D06=11/21 - - shop10*:D08=6/0 food00:D06=5/12 food10:=0/0 - food10:D02=2/2 shop00:D10+D06=8/15
rec food > 1 | m4,0,4,1 f28 t5662 h2 s0 [] food01*:D02+D01=5/20 - ride00:=0/0 fun00:V01+D06=11/21 - - shop10*:D08=6/0 food00:D06=5/12 food10:=0/0 - food10:D02=2/2 shop00:D10+D06=8/15
rec fun > 0 | m4,0,4,1 f28 t5662 h2 s0 [] food01*:D02+D01=5/20 - ride00:=0/0 fun00:V01+D06=11/21 - - shop10*:D08=6/0 food00:D06=5/12 food10:=0/0 - food10:D02=2/2 shop00:D10+D06=8/15
build 7 shop > 0 | m4,0,4,1 f28 t5662 h2 s0 [] food01*:D02+D01=5/20 - ride00:=0/0 fun00:V01+D06=11/21 - - shop10*:D08=6/0 food00:D06=5/12 food10:=0/0 - food10:D02=2/2 shop00:D10+D06=8/15
fish 1 D04 > 0 | m4,0,4,1 f28 t5662 h2 s0 [] food01*:D02+D01=5/20 - ride00:=0/0 fun00:V01+D06=11/21 - - shop10*:D08=6/0 food00:D06=5/12 food10:=0/0 - food10:D02=2/2 shop00:D10+D06=8/15
take 1 0 > 0 | m4,0,4,1 f28 t5662 h2 s0 [] food01*:D02+D01=5/20 - ride00:=0/0 fun00:V01+D06=11/21 - - shop10*:D08=6/0 food00:D06=5/12 food10:=0/0 - food10:D02=2/2 shop00:D10+D06=8/15
next photo > 37 | m4,0,4,1 f28 t5662 h2 s0 [] food01*:D02+D01=5/25 - ride00:=0/0 fun00:V01+D06=11/32 - - shop10*:D08=6/6 food00:D06=5/17 food10:=0/0 - food10:D02=2/4 shop00:D10+D06=8/23
fish 10 D01 > 1 | m4,0,4,1 f28 t5652 h2 s0 [] food01*:D02+D01=5/25 - ride00:=0/0 fun00:V01+D06=11/32 - - shop10*:D08=6/6 food00:D06=5/17 food10:=0/0 - food10:D02+D01=5/4 shop00:D10+D06=8/23
move 7 3 > 1 | m4,0,4,1 f28 t5652 h2 s0 [] food01*:D02+D01=5/25 - ride00:=0/0 food00:D06=6/17 - - shop10*:D08=6/6 fun00:V01+D06=12/32 food10:=0/0 - food10:D02+D01=5/4 shop00:D10+D06=8/23
rec shop > 2 | m4,0,4,3 f28 t5652 h2 s0 [] food01*:D02+D01=5/25 - ride00:=0/0 food00:D06=6/17 - - shop10*:D08=6/6 fun00:V01+D06=12/32 food10:=0/0 - food10:D02+D01=5/4 shop00:D10+D06=8/23
build 10 ride > 0 | m4,0,4,3 f28 t5652 h2 s0 [] food01*:D02+D01=5/25 - ride00:=0/0 food00:D06=6/17 - - shop10*:D08=6/6 fun00:V01+D06=12/32 food10:=0/0 - food10:D02+D01=5/4 shop00:D10+D06=8/23
fish 0 D08 > 1 | m4,0,4,3 f28 t5572 h2 s0 [] food01*:D02+D01+D08=11/25 - ride00:=0/0 food00:D06=6/17 - - shop10*:D08=6/6 fun00:V01+D06=12/32 food10:=0/0 - food10:D02+D01=5/4 shop00:D10+D06=8/23
star 10 > 1 | m4,0,4,3 f28 t5572 h2 s10 [] food01*:D02+D01+D08=11/25 - ride00:=0/0 food00:D06=6/17 - - shop10*:D08=6/6 fun00:V01+D06=12/32 food10:=0/0 - food10:D02+D01=5/4 shop00:D10+D06=8/23
star 7 > 1 | m4,0,4,3 f28 t5572 h2 s7 [] food01*:D02+D01+D08=11/25 - ride00:=0/0 food00:D06=6/17 - - shop10*:D08=6/6 fun00:V01+D06=12/32 food10:=0/0 - food10:D02+D01=5/4 shop00:D10+D06=8/23
move 11 5 > 1 | m4,0,4,3 f28 t5572 h2 s7 [] food01*:D02+D01+D08=11/25 - ride00:=0/0 food00:D06=6/17 - shop00:D10+D06=7/23 shop10*:D08=6/6 fun00:V01+D06=12/32 food10:=0/0 - food10:D02+D01=5/4 -
collect > 107 | m4,0,4,3 f28 t5679 h2 s7 [] food01*:D02+D01+D08=11/0 - ride00:=0/0 food00:D06=6/0 - shop00:D10+D06=7/0 shop10*:D08=6/0 fun00:V01+D06=12/0 food10:=0/0 - food10:D02+D01=5/0 -
fish 4 D12 > 0 | m4,0,4,3 f28 t5679 h2 s7 [] food01*:D02+D01+D08=11/0 - ride00:=0/0 food00:D06=6/0 - shop00:D10+D06=7/0 shop10*:D08=6/0 fun00:V01+D06=12/0 food10:=0/0 - food10:D02+D01=5/0 -
check > 5 | m4,0,4,3 f33 t5679 h2 s7 [] food01*:D02+D01+D08=11/0 - ride00:=0/0 food00:D06=6/0 - shop00:D10+D06=7/0 shop10*:D08=6/0 fun00:V01+D06=12/0 food10:=0/0 - food10:D02+D01=5/0 -
build 1 ride > 1 | m4,0,4,3 f27 t5669 h2 s7 [] food01*:D02+D01+D08=12/0 ride00:=0/0 ride00:=0/0 food00:D06=6/0 - shop00:D10+D06=7/0 shop10*:D08=6/0 fun00:V01+D06=12/0 food10:=0/0 - food10:D02+D01=5/0 -
fish 3 D08 > 1 | m4,0,4,3 f27 t5589 h2 s7 [] food01*:D02+D01+D08=12/0 ride00:=0/0 ride00:=0/0 food00:D06+D08=11/0 - shop00:D10+D06=7/0 shop10*:D08=6/0 fun00:V01+D06=12/0 food10:=0/0 - food10:D02+D01=5/0 -
rec shop > 1 | m4,0,4,4 f27 t5589 h2 s7 [] food01*:D02+D01+D08=12/0 ride00:=0/0 ride00:=0/0 food00:D06+D08=11/0 - shop00:D10+D06=7/0 shop10*:D08=6/0 fun00:V01+D06=12/0 food10:=0/0 - food10:D02+D01=5/0 -
fish 8 F02 > 1 | m4,0,4,4 f27 t5579 h2 s7 [] food01*:D02+D01+D08=12/0 ride00:=0/0 ride00:=0/0 food00:D06+D08=11/0 - shop00:D10+D06=7/0 shop10*:D08=6/0 fun00:V01+D06=12/0 food10:F02=2/0 - food10:D02+D01=5/0 -
build 4 fun > 1 | m4,0,0,4 f25 t5569 h2 s7 [] food01*:D02+D01+D08=12/0 ride00:=0/0 ride00:=0/0 food00:D06+D08=12/0 fun00:=0/0 shop00:D10+D06=8/0 shop10*:D08=6/0 fun00:V01+D06=12/0 food10:F02=2/0 - food10:D02+D01=5/0 -
collect > 0 | m4,0,0,4 f25 t5569 h2 s7 [] food01*:D02+D01+D08=12/0 ride00:=0/0 ride00:=0/0 food00:D06+D08=12/0 fun00:=0/0 shop00:D10+D06=8/0 shop10*:D08=6/0 fun00:V01+D06=12/0 food10:F02=2/0 - food10:D02+D01=5/0 -
up 2 > 1 | m4,0,0,4 f17 t5519 h2 s7 [] food01*:D02+D01+D08=12/0 ride00:=0/0 ride01:=0/0 food00:D06+D08=12/0 fun00:=0/0 shop00:D10+D06=8/0 shop10*:D08=6/0 fun00:V01+D06=12/0 food10:F02=2/0 - food10:D02+D01=5/0 -
up 4 > 1 | m4,0,0,4 f9 t5469 h2 s7 [] food01*:D02+D01+D08=12/0 ride00:=0/0 ride01:=0/0 food00:D06+D08=12/0 fun01:=0/0 shop00:D10+D06=8/0 shop10*:D08=6/0 fun00:V01+D06=12/0 food10:F02=2/0 - food10:D02+D01=5/0 -
rec shop > 1 | m4,0,0,5 f9 t5469 h2 s7 [] food01*:D02+D01+D08=12/0 ride00:=0/0 ride01:=0/0 food00:D06+D08=12/0 fun01:=0/0 shop00:D10+D06=8/0 shop10*:D08=6/0 fun00:V01+D06=12/0 food10:F02=2/0 - food10:D02+D01=5/0 -
next photo > 57 | m4,0,0,5 f9 t5469 h2 s7 [] food01*:D02+D01+D08=12/12 ride00:=0/0 ride01:=0/0 food00:D06+D08=12/12 fun01:=0/0 shop00:D10+D06=8/8 shop10*:D08=6/6 fun00:V01+D06=12/12 food10:F02=2/2 - food10:D02+D01=5/5 -
rec ride > 2 | m4,2,0,5 f9 t5469 h2 s7 [] food01*:D02+D01+D08=12/12 ride00:=0/0 ride01:=0/0 food00:D06+D08=12/12 fun01:=0/0 shop00:D10+D06=8/8 shop10*:D08=6/6 fun00:V01+D06=12/12 food10:F02=2/2 - food10:D02+D01=5/5 -
next photo > 57 | m4,2,0,5 f9 t5469 h2 s7 [] food01*:D02+D01+D08=12/24 ride00:=0/0 ride01:=0/0 food00:D06+D08=12/24 fun01:=0/0 shop00:D10+D06=8/16 shop10*:D08=6/12 fun00:V01+D06=12/24 food10:F02=2/4 - food10:D02+D01=5/10 -
check > 0 | m4,2,0,5 f9 t5469 h2 s7 [] food01*:D02+D01+D08=12/24 ride00:=0/0 ride01:=0/0 food00:D06+D08=12/24 fun01:=0/0 shop00:D10+D06=8/16 shop10*:D08=6/12 fun00:V01+D06=12/24 food10:F02=2/4 - food10:D02+D01=5/10 -
rec any > 2 | m4,2,0,5 f11 t5469 h2 s7 [] food01*:D02+D01+D08=12/24 ride00:=0/0 ride01:=0/0 food00:D06+D08=12/24 fun01:=0/0 shop00:D10+D06=8/16 shop10*:D08=6/12 fun00:V01+D06=12/24 food10:F02=2/4 - food10:D02+D01=5/10 -
fish 0 D07 > 0 | m4,2,0,5 f11 t5469 h2 s7 [] food01*:D02+D01+D08=12/24 ride00:=0/0 ride01:=0/0 food00:D06+D08=12/24 fun01:=0/0 shop00:D10+D06=8/16 shop10*:D08=6/12 fun00:V01+D06=12/24 food10:F02=2/4 - food10:D02+D01=5/10 -
rec shop > 1 | m4,2,0,6 f11 t5469 h2 s7 [] food01*:D02+D01+D08=12/24 ride00:=0/0 ride01:=0/0 food00:D06+D08=12/24 fun01:=0/0 shop00:D10+D06=8/16 shop10*:D08=6/12 fun00:V01+D06=12/24 food10:F02=2/4 - food10:D02+D01=5/10 -
star 5 > 1 | m4,2,0,6 f11 t5469 h2 s5 [] food01*:D02+D01+D08=12/24 ride00:=0/0 ride01:=0/0 food00:D06+D08=12/24 fun01:=0/0 shop00:D10+D06=8/16 shop10*:D08=6/12 fun00:V01+D06=12/24 food10:F02=2/4 - food10:D02+D01=5/10 -
rec food > 1 | m5,2,0,6 f11 t5469 h2 s5 [] food01*:D02+D01+D08=12/24 ride00:=0/0 ride01:=0/0 food00:D06+D08=12/24 fun01:=0/0 shop00:D10+D06=8/16 shop10*:D08=6/12 fun00:V01+D06=12/24 food10:F02=2/4 - food10:D02+D01=5/10 -
move 3 7 > 1 | m5,2,0,6 f11 t5469 h2 s5 [] food01*:D02+D01+D08=12/24 ride00:=0/0 ride01:=0/0 fun00:V01+D06=9/24 fun01:=0/0 shop00:D10+D06=8/16 shop10*:D08=6/12 food00:D06+D08=9/24 food10:F02=2/4 - food10:D02+D01=5/10 -
fish 1 D12 > 1 | m5,2,0,6 f11 t5389 h2 s5 [] food01*:D02+D01+D08=12/24 ride00:D12=5/0 ride01:=0/0 fun00:V01+D06=9/24 fun01:=0/0 shop00:D10+D06=8/16 shop10*:D08=6/12 food00:D06+D08=9/24 food10:F02=2/4 - food10:D02+D01=5/10 -
give 5 2364 > 1 | m5,2,0,6 f16 t7753 h2 s5 [] food01*:D02+D01+D08=12/24 ride00:D12=5/0 ride01:=0/0 fun00:V01+D06=9/24 fun01:=0/0 shop00:D10+D06=8/16 shop10*:D08=6/12 food00:D06+D08=9/24 food10:F02=2/4 - food10:D02+D01=5/10 -
take 3 2 > 0 | m5,2,0,6 f16 t7753 h2 s5 [] food01*:D02+D01+D08=12/24 ride00:D12=5/0 ride01:=0/0 fun00:V01+D06=9/24 fun01:=0/0 shop00:D10+D06=8/16 shop10*:D08=6/12 food00:D06+D08=9/24 food10:F02=2/4 - food10:D02+D01=5/10 -
build 3 fun > 0 | m5,2,0,6 f16 t7753 h2 s5 [] food01*:D02+D01+D08=12/24 ride00:D12=5/0 ride01:=0/0 fun00:V01+D06=9/24 fun01:=0/0 shop00:D10+D06=8/16 shop10*:D08=6/12 food00:D06+D08=9/24 food10:F02=2/4 - food10:D02+D01=5/10 -
next date > 56 | m5,2,0,6 f16 t7753 h2 s5 [] food01*:D02+D01+D08=12/36 ride00:D12=5/5 ride01:=0/0 fun00:V01+D06=9/33 fun01:=0/0 shop00:D10+D06=8/24 shop10*:D08=6/18 food00:D06+D08=9/33 food10:F02=2/6 - food10:D02+D01=5/15 -
next photo > 0 | m5,2,0,6 f16 t7753 h2 s5 [] food01*:D02+D01+D08=12/36 ride00:D12=5/5 ride01:=0/0 fun00:V01+D06=9/33 fun01:=0/0 shop00:D10+D06=8/24 shop10*:D08=6/18 food00:D06+D08=9/33 food10:F02=2/6 - food10:D02+D01=5/15 -
check > 0 | m5,2,0,6 f16 t7753 h2 s5 [] food01*:D02+D01+D08=12/36 ride00:D12=5/5 ride01:=0/0 fun00:V01+D06=9/33 fun01:=0/0 shop00:D10+D06=8/24 shop10*:D08=6/18 food00:D06+D08=9/33 food10:F02=2/6 - food10:D02+D01=5/15 -
fish 11 D12 > 0 | m5,2,0,6 f16 t7753 h2 s5 [] food01*:D02+D01+D08=12/36 ride00:D12=5/5 ride01:=0/0 fun00:V01+D06=9/33 fun01:=0/0 shop00:D10+D06=8/24 shop10*:D08=6/18 food00:D06+D08=9/33 food10:F02=2/6 - food10:D02+D01=5/15 -
rec ride > 2 | m5,4,0,6 f16 t7753 h2 s5 [] food01*:D02+D01+D08=12/36 ride00:D12=5/5 ride01:=0/0 fun00:V01+D06=9/33 fun01:=0/0 shop00:D10+D06=8/24 shop10*:D08=6/18 food00:D06+D08=9/33 food10:F02=2/6 - food10:D02+D01=5/15 -
next photo > 56 | m5,4,0,6 f16 t7753 h2 s5 [] food01*:D02+D01+D08=12/48 ride00:D12=5/10 ride01:=0/0 fun00:V01+D06=9/42 fun01:=0/0 shop00:D10+D06=8/32 shop10*:D08=6/24 food00:D06+D08=9/42 food10:F02=2/8 - food10:D02+D01=5/20 -
rec any > 2 | m5,4,0,6 f18 t7753 h2 s5 [] food01*:D02+D01+D08=12/48 ride00:D12=5/10 ride01:=0/0 fun00:V01+D06=9/42 fun01:=0/0 shop00:D10+D06=8/32 shop10*:D08=6/24 food00:D06+D08=9/42 food10:F02=2/8 - food10:D02+D01=5/20 -
up 0 > 1 | m0,4,0,6 f9 t7453 h2 s5 [] food02*:D02+D01+D08=12/48 ride00:D12=5/10 ride01:=0/0 fun00:V01+D06=9/42 fun01:=0/0 shop00:D10+D06=8/32 shop10*:D08=6/24 food00:D06+D08=9/42 food10:F02=2/8 - food10:D02+D01=5/20 -
fish 6 V03 > 0 | m0,4,0,6 f9 t7453 h2 s5 [] food02*:D02+D01+D08=12/48 ride00:D12=5/10 ride01:=0/0 fun00:V01+D06=9/42 fun01:=0/0 shop00:D10+D06=8/32 shop10*:D08=6/24 food00:D06+D08=9/42 food10:F02=2/8 - food10:D02+D01=5/20 -
check > 0 | m0,4,0,6 f9 t7453 h2 s5 [] food02*:D02+D01+D08=12/48 ride00:D12=5/10 ride01:=0/0 fun00:V01+D06=9/42 fun01:=0/0 shop00:D10+D06=8/32 shop10*:D08=6/24 food00:D06+D08=9/42 food10:F02=2/8 - food10:D02+D01=5/20 -
build 10 fun > 0 | m0,4,0,6 f9 t7453 h2 s5 [] food02*:D02+D01+D08=12/48 ride00:D12=5/10 ride01:=0/0 fun00:V01+D06=9/42 fun01:=0/0 shop00:D10+D06=8/32 shop10*:D08=6/24 food00:D06+D08=9/42 food10:F02=2/8 - food10:D02+D01=5/20 -
next class > 56 | m0,4,0,6 f9 t7453 h2 s5 [] food02*:D02+D01+D08=12/60 ride00:D12=5/15 ride01:=0/0 fun00:V01+D06=9/51 fun01:=0/0 shop00:D10+D06=8/40 shop10*:D08=6/30 food00:D06+D08=9/51 food10:F02=2/10 - food10:D02+D01=5/25 -
rec ride > 2 | m0,6,0,6 f9 t7453 h2 s5 [] food02*:D02+D01+D08=12/60 ride00:D12=5/15 ride01:=0/0 fun00:V01+D06=9/51 fun01:=0/0 shop00:D10+D06=8/40 shop10*:D08=6/30 food00:D06+D08=9/51 food10:F02=2/10 - food10:D02+D01=5/25 -
next photo > 56 | m0,6,0,6 f9 t7453 h2 s5 [] food02*:D02+D01+D08=12/72 ride00:D12=5/20 ride01:=0/0 fun00:V01+D06=9/60 fun01:=0/0 shop00:D10+D06=8/48 shop10*:D08=6/36 food00:D06+D08=9/60 food10:F02=2/12 - food10:D02+D01=5/30 -
fish 8 D07 > 1 | m0,6,0,6 f9 t7153 h2 s5 [] food02*:D02+D01+D08=12/72 ride00:D12=5/20 ride01:=0/0 fun00:V01+D06=9/60 fun01:=0/0 shop00:D10+D06=8/48 shop10*:D08=6/36 food00:D06+D08=9/60 food10:F02+D07=9/12 - food10:D02+D01=5/30 -
fish 11 D07 > 0 | m0,6,0,6 f9 t7153 h2 s5 [] food02*:D02+D01+D08=12/72 ride00:D12=5/20 ride01:=0/0 fun00:V01+D06=9/60 fun01:=0/0 shop00:D10+D06=8/48 shop10*:D08=6/36 food00:D06+D08=9/60 food10:F02+D07=9/12 - food10:D02+D01=5/30 -
build 7 shop > 0 | m0,6,0,6 f9 t7153 h2 s5 [] food02*:D02+D01+D08=12/72 ride00:D12=5/20 ride01:=0/0 fun00:V01+D06=9/60 fun01:=0/0 shop00:D10+D06=8/48 shop10*:D08=6/36 food00:D06+D08=9/60 food10:F02+D07=9/12 - food10:D02+D01=5/30 -
build 4 food > 0 | m0,6,0,6 f9 t7153 h2 s5 [] food02*:D02+D01+D08=12/72 ride00:D12=5/20 ride01:=0/0 fun00:V01+D06=9/60 fun01:=0/0 shop00:D10+D06=8/48 shop10*:D08=6/36 food00:D06+D08=9/60 food10:F02+D07=9/12 - food10:D02+D01=5/30 -
collect > 338 | m0,6,0,6 f9 t7491 h2 s5 [] food02*:D02+D01+D08=12/0 ride00:D12=5/0 ride01:=0/0 fun00:V01+D06=9/0 fun01:=0/0 shop00:D10+D06=8/0 shop10*:D08=6/0 food00:D06+D08=9/0 food10:F02+D07=9/0 - food10:D02+D01=5/0 -
rec any > 2 | m0,6,0,6 f11 t7491 h2 s5 [] food02*:D02+D01+D08=12/0 ride00:D12=5/0 ride01:=0/0 fun00:V01+D06=9/0 fun01:=0/0 shop00:D10+D06=8/0 shop10*:D08=6/0 food00:D06+D08=9/0 food10:F02+D07=9/0 - food10:D02+D01=5/0 -
fish 3 D01 > 0 | m0,6,0,6 f11 t7491 h2 s5 [] food02*:D02+D01+D08=12/0 ride00:D12=5/0 ride01:=0/0 fun00:V01+D06=9/0 fun01:=0/0 shop00:D10+D06=8/0 shop10*:D08=6/0 food00:D06+D08=9/0 food10:F02+D07=9/0 - food10:D02+D01=5/0 -
open > 0 | m0,6,0,6 f11 t7491 h2 s5 [] food02*:D02+D01+D08=12/0 ride00:D12=5/0 ride01:=0/0 fun00:V01+D06=9/0 fun01:=0/0 shop00:D10+D06=8/0 shop10*:D08=6/0 food00:D06+D08=9/0 food10:F02+D07=9/0 - food10:D02+D01=5/0 -
rec ride > 1 | m0,7,0,6 f11 t7491 h2 s5 [] food02*:D02+D01+D08=12/0 ride00:D12=5/0 ride01:=0/0 fun00:V01+D06=9/0 fun01:=0/0 shop00:D10+D06=8/0 shop10*:D08=6/0 food00:D06+D08=9/0 food10:F02+D07=9/0 - food10:D02+D01=5/0 -
rec food > 1 | m1,7,0,6 f11 t7491 h2 s5 [] food02*:D02+D01+D08=12/0 ride00:D12=5/0 ride01:=0/0 fun00:V01+D06=9/0 fun01:=0/0 shop00:D10+D06=8/0 shop10*:D08=6/0 food00:D06+D08=9/0 food10:F02+D07=9/0 - food10:D02+D01=5/0 -
rec food > 0 | m1,7,0,6 f11 t7491 h2 s5 [] food02*:D02+D01+D08=12/0 ride00:D12=5/0 ride01:=0/0 fun00:V01+D06=9/0 fun01:=0/0 shop00:D10+D06=8/0 shop10*:D08=6/0 food00:D06+D08=9/0 food10:F02+D07=9/0 - food10:D02+D01=5/0 -
rec fun > 0 | m1,7,0,6 f11 t7491 h2 s5 [] food02*:D02+D01+D08=12/0 ride00:D12=5/0 ride01:=0/0 fun00:V01+D06=9/0 fun01:=0/0 shop00:D10+D06=8/0 shop10*:D08=6/0 food00:D06+D08=9/0 food10:F02+D07=9/0 - food10:D02+D01=5/0 -
rec shop > 0 | m1,7,0,6 f11 t7491 h2 s5 [] food02*:D02+D01+D08=12/0 ride00:D12=5/0 ride01:=0/0 fun00:V01+D06=9/0 fun01:=0/0 shop00:D10+D06=8/0 shop10*:D08=6/0 food00:D06+D08=9/0 food10:F02+D07=9/0 - food10:D02+D01=5/0 -
next photo > 63 | m1,7,0,6 f11 t7491 h2 s5 [] food02*:D02+D01+D08=12/12 ride00:D12=5/5 ride01:=0/0 fun00:V01+D06=9/9 fun01:=0/0 shop00:D10+D06=8/8 shop10*:D08=6/6 food00:D06+D08=9/9 food10:F02+D07=9/9 - food10:D02+D01=5/5 -
build 11 fun > 1 | m1,7,0,6 f5 t7441 h2 s5 [] food02*:D02+D01+D08=12/12 ride00:D12=5/5 ride01:=0/0 fun00:V01+D06=9/9 fun01:=0/0 shop00:D10+D06=8/8 shop10*:D08=6/6 food00:D06+D08=9/9 food10:F02+D07=9/9 - food10:D02+D01=5/5 fun10:=0/0
build 7 ride > 0 | m1,7,0,6 f5 t7441 h2 s5 [] food02*:D02+D01+D08=12/12 ride00:D12=5/5 ride01:=0/0 fun00:V01+D06=9/9 fun01:=0/0 shop00:D10+D06=8/8 shop10*:D08=6/6 food00:D06+D08=9/9 food10:F02+D07=9/9 - food10:D02+D01=5/5 fun10:=0/0
rec any > 2 | m1,7,0,6 f7 t7441 h2 s5 [] food02*:D02+D01+D08=12/12 ride00:D12=5/5 ride01:=0/0 fun00:V01+D06=9/9 fun01:=0/0 shop00:D10+D06=8/8 shop10*:D08=6/6 food00:D06+D08=9/9 food10:F02+D07=9/9 - food10:D02+D01=5/5 fun10:=0/0
none > 0 | m1,7,0,6 f7 t7441 h2 s5 [] food02*:D02+D01+D08=12/12 ride00:D12=5/5 ride01:=0/0 fun00:V01+D06=9/9 fun01:=0/0 shop00:D10+D06=8/8 shop10*:D08=6/6 food00:D06+D08=9/9 food10:F02+D07=9/9 - food10:D02+D01=5/5 fun10:=0/0
build 0 food > 0 | m1,7,0,6 f7 t7441 h2 s5 [] food02*:D02+D01+D08=12/12 ride00:D12=5/5 ride01:=0/0 fun00:V01+D06=9/9 fun01:=0/0 shop00:D10+D06=8/8 shop10*:D08=6/6 food00:D06+D08=9/9 food10:F02+D07=9/9 - food10:D02+D01=5/5 fun10:=0/0
next class > 63 | m1,7,0,6 f7 t7441 h2 s5 [] food02*:D02+D01+D08=12/24 ride00:D12=5/10 ride01:=0/0 fun00:V01+D06=9/18 fun01:=0/0 shop00:D10+D06=8/16 shop10*:D08=6/12 food00:D06+D08=9/18 food10:F02+D07=9/18 - food10:D02+D01=5/10 fun10:=0/0
fish 5 F02 > 1 | m1,7,0,6 f7 t7431 h2 s5 [] food02*:D02+D01+D08=12/24 ride00:D12=5/10 ride01:=0/0 fun00:V01+D06=9/18 fun01:=0/0 shop00:D10+D06+F02=10/16 shop10*:D08=6/12 food00:D06+D08=9/18 food10:F02+D07=9/18 - food10:D02+D01=5/10 fun10:=0/0
fish 1 D05 > 1 | m1,7,0,6 f7 t7421 h2 s5 [] food02*:D02+D01+D08=12/24 ride00:D12+D05=8/10 ride01:=0/0 fun00:V01+D06=9/18 fun01:=0/0 shop00:D10+D06+F02=10/16 shop10*:D08=6/12 food00:D06+D08=9/18 food10:F02+D07=9/18 - food10:D02+D01=5/10 fun10:=0/0
build 10 shop > 0 | m1,7,0,6 f7 t7421 h2 s5 [] food02*:D02+D01+D08=12/24 ride00:D12+D05=8/10 ride01:=0/0 fun00:V01+D06=9/18 fun01:=0/0 shop00:D10+D06+F02=10/16 shop10*:D08=6/12 food00:D06+D08=9/18 food10:F02+D07=9/18 - food10:D02+D01=5/10 fun10:=0/0
give 21 411 > 1 | m1,7,0,6 f28 t7832 h2 s5 [] food02*:D02+D01+D08=12/24 ride00:D12+D05=8/10 ride01:=0/0 fun00:V01+D06=9/18 fun01:=0/0 shop00:D10+D06+F02=10/16 shop10*:D08=6/12 food00:D06+D08=9/18 food10:F02+D07=9/18 - food10:D02+D01=5/10 fun10:=0/0
next date > 0 | m1,7,0,6 f28 t7832 h2 s5 [] food02*:D02+D01+D08=12/24 ride00:D12+D05=8/10 ride01:=0/0 fun00:V01+D06=9/18 fun01:=0/0 shop00:D10+D06+F02=10/16 shop10*:D08=6/12 food00:D06+D08=9/18 food10:F02+D07=9/18 - food10:D02+D01=5/10 fun10:=0/0
rec fun > 2 | m1,7,2,6 f28 t7832 h2 s5 [] food02*:D02+D01+D08=12/24 ride00:D12+D05=8/10 ride01:=0/0 fun00:V01+D06=9/18 fun01:=0/0 shop00:D10+D06+F02=10/16 shop10*:D08=6/12 food00:D06+D08=9/18 food10:F02+D07=9/18 - food10:D02+D01=5/10 fun10:=0/0
next photo > 68 | m1,7,2,6 f28 t7832 h2 s5 [] food02*:D02+D01+D08=12/36 ride00:D12+D05=8/18 ride01:=0/0 fun00:V01+D06=9/27 fun01:=0/0 shop00:D10+D06+F02=10/26 shop10*:D08=6/18 food00:D06+D08=9/27 food10:F02+D07=9/27 - food10:D02+D01=5/15 fun10:=0/0
build 7 fun > 0 | m1,7,2,6 f28 t7832 h2 s5 [] food02*:D02+D01+D08=12/36 ride00:D12+D05=8/18 ride01:=0/0 fun00:V01+D06=9/27 fun01:=0/0 shop00:D10+D06+F02=10/26 shop10*:D08=6/18 food00:D06+D08=9/27 food10:F02+D07=9/27 - food10:D02+D01=5/15 fun10:=0/0
check > 5 | m1,7,2,6 f33 t7832 h2 s5 [] food02*:D02+D01+D08=12/36 ride00:D12+D05=8/18 ride01:=0/0 fun00:V01+D06=9/27 fun01:=0/0 shop00:D10+D06+F02=10/26 shop10*:D08=6/18 food00:D06+D08=9/27 food10:F02+D07=9/27 - food10:D02+D01=5/15 fun10:=0/0
fish 9 D03 > 0 | m1,7,2,6 f33 t7832 h2 s5 [] food02*:D02+D01+D08=12/36 ride00:D12+D05=8/18 ride01:=0/0 fun00:V01+D06=9/27 fun01:=0/0 shop00:D10+D06+F02=10/26 shop10*:D08=6/18 food00:D06+D08=9/27 food10:F02+D07=9/27 - food10:D02+D01=5/15 fun10:=0/0
next date > 0 | m1,7,2,6 f33 t7832 h2 s5 [] food02*:D02+D01+D08=12/36 ride00:D12+D05=8/18 ride01:=0/0 fun00:V01+D06=9/27 fun01:=0/0 shop00:D10+D06+F02=10/26 shop10*:D08=6/18 food00:D06+D08=9/27 food10:F02+D07=9/27 - food10:D02+D01=5/15 fun10:=0/0
next class > 0 | m1,7,2,6 f33 t7832 h2 s5 [] food02*:D02+D01+D08=12/36 ride00:D12+D05=8/18 ride01:=0/0 fun00:V01+D06=9/27 fun01:=0/0 shop00:D10+D06+F02=10/26 shop10*:D08=6/18 food00:D06+D08=9/27 food10:F02+D07=9/27 - food10:D02+D01=5/15 fun10:=0/0
up 9 > 0 | m1,7,2,6 f33 t7832 h2 s5 [] food02*:D02+D01+D08=12/36 ride00:D12+D05=8/18 ride01:=0/0 fun00:V01+D06=9/27 fun01:=0/0 shop00:D10+D06+F02=10/26 shop10*:D08=6/18 food00:D06+D08=9/27 food10:F02+D07=9/27 - food10:D02+D01=5/15 fun10:=0/0
rec food > 2 | m3,7,2,6 f33 t7832 h2 s5 [] food02*:D02+D01+D08=12/36 ride00:D12+D05=8/18 ride01:=0/0 fun00:V01+D06=9/27 fun01:=0/0 shop00:D10+D06+F02=10/26 shop10*:D08=6/18 food00:D06+D08=9/27 food10:F02+D07=9/27 - food10:D02+D01=5/15 fun10:=0/0
take 8 1 > 1 | m3,7,2,6 f33 t7832 h2 s5 [D07] food02*:D02+D01+D08=12/36 ride00:D12+D05=8/18 ride01:=0/0 fun00:V01+D06=9/27 fun01:=0/0 shop00:D10+D06+F02=10/26 shop10*:D08=6/18 food00:D06+D08=9/27 food10:F02=2/27 - food10:D02+D01=5/15 fun10:=0/0
collect > 194 | m3,7,2,6 f33 t8026 h2 s5 [D07] food02*:D02+D01+D08=12/0 ride00:D12+D05=8/0 ride01:=0/0 fun00:V01+D06=9/0 fun01:=0/0 shop00:D10+D06+F02=10/0 shop10*:D08=6/0 food00:D06+D08=9/0 food10:F02=2/0 - food10:D02+D01=5/0 fun10:=0/0
next class > 71 | m3,7,2,6 f33 t8026 h2 s5 [D07] food02*:D02+D01+D08=12/12 ride00:D12+D05=8/8 ride01:=0/0 fun00:V01+D06=9/9 fun01:=0/0 shop00:D10+D06+F02=10/20 shop10*:D08=6/6 food00:D06+D08=9/9 food10:F02=2/2 - food10:D02+D01=5/5 fun10:=0/0
rec food > 2 | m5,7,2,6 f33 t8026 h2 s5 [D07] food02*:D02+D01+D08=12/12 ride00:D12+D05=8/8 ride01:=0/0 fun00:V01+D06=9/9 fun01:=0/0 shop00:D10+D06+F02=10/20 shop10*:D08=6/6 food00:D06+D08=9/9 food10:F02=2/2 - food10:D02+D01=5/5 fun10:=0/0
collect > 71 | m5,7,2,6 f33 t8097 h2 s5 [D07] food02*:D02+D01+D08=12/0 ride00:D12+D05=8/0 ride01:=0/0 fun00:V01+D06=9/0 fun01:=0/0 shop00:D10+D06+F02=10/0 shop10*:D08=6/0 food00:D06+D08=9/0 food10:F02=2/0 - food10:D02+D01=5/0 fun10:=0/0
check > 5 | m5,7,2,6 f38 t8097 h2 s5 [D07] food02*:D02+D01+D08=12/0 ride00:D12+D05=8/0 ride01:=0/0 fun00:V01+D06=9/0 fun01:=0/0 shop00:D10+D06+F02=10/0 shop10*:D08=6/0 food00:D06+D08=9/0 food10:F02=2/0 - food10:D02+D01=5/0 fun10:=0/0
up 6 > 1 | m5,7,2,0 f36 t7947 h2 s5 [D07] food02*:D02+D01+D08=12/0 ride00:D12+D05=8/0 ride01:=0/0 fun00:V01+D06=9/0 fun01:=0/0 shop00:D10+D06+F02=10/0 shop11*:D08=6/0 food00:D06+D08=9/0 food10:F02=2/0 - food10:D02+D01=5/0 fun10:=0/0
next photo > 61 | m5,7,2,0 f36 t7947 h2 s5 [D07] food02*:D02+D01+D08=12/12 ride00:D12+D05=8/8 ride01:=0/0 fun00:V01+D06=9/9 fun01:=0/0 shop00:D10+D06+F02=10/10 shop11*:D08=6/6 food00:D06+D08=9/9 food10:F02=2/2 - food10:D02+D01=5/5 fun10:=0/0
star 0 > 1 | m5,7,2,0 f36 t7947 h2 s0 [D07] food02*:D02+D01+D08=12/12 ride00:D12+D05=8/8 ride01:=0/0 fun00:V01+D06=9/9 fun01:=0/0 shop00:D10+D06+F02=10/10 shop11*:D08=6/6 food00:D06+D08=9/9 food10:F02=2/2 - food10:D02+D01=5/5 fun10:=0/0
"""
// GOLDEN-END

// 四種人各玩 365 天的結果，MuseumSimTests 用。
// SIM-BEGIN（golden.js 產生）
let museumGoldenSims = """
# 週二天
1 開館59,96,203 滿級0 剩21,45,56 人氣159,373 門票6937
2 開館46,106,222 滿級0 剩14,30,52 人氣148,381 門票4508
# 週五天
1 開館20,41,80,151 滿級0 剩14,14,12 人氣292,779 門票18397
2 開館26,50,86,156 滿級0 剩18,17,10 人氣244,758 門票24706
# 每天
1 開館19,33,63,132 滿級277 剩26,12,409 人氣380,799 門票72826
2 開館21,38,63,128 滿級270 剩28,4,460 人氣402,804 門票79482
# 週五天隨便擺
1 開館39,72,128,227 滿級0 剩29,55,196 人氣211,545 門票2257
2 開館46,65,143,252 滿級0 剩17,16,154 人氣194,535 門票269
"""
// SIM-END
