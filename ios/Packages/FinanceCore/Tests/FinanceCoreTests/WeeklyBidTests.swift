@testable import FinanceCore
import XCTest

// 每週喊價：哪些紀錄要算、能喊哪一組、平常多少、喊、改喊、揭曉、存檔。一年模擬在 WeeklyBidSimTests。
// 2026-12-21 是週一。

private let days = Days.taipei
private let mainLedger = Ledger.mainID
private let trip = UUID()
private let epoch = Date(timeIntervalSince1970: 0)
private let thisWeek = "2026-12-21"

private func noon(_ day: String) -> Date {
    days.date(of: day) ?? epoch
}

private func plus(_ count: Int, _ day: String) -> String {
    days.adding(days: count, to: day)
}

/// 一筆手動記的。
private func row(
    _ amount: Int, on day: String, _ category: String = "飲食", ledger: UUID? = nil, oneOff: Bool = false,
    estimate: DayRange? = nil
) -> Txn {
    let c = Categories.named(category)
    let fields = TxnFields(type: c.kind, amount: amount, occurredOn: day, categoryId: c.id, isOneOff: oneOff)
    return Txn(fields: fields, createdAt: noon(day), timeZone: "Asia/Taipei", estimate: estimate, ledgerId: ledger)
}

/// 固定支出自動記的一筆。
private func posted(_ amount: Int, on day: String, _ category: String = "飲食") -> Txn {
    let c = Categories.named(category)
    return Txn(
        fields: TxnFields(type: .expense, amount: amount, occurredOn: day, categoryId: c.id),
        createdAt: noon(day), timeZone: "Asia/Taipei",
        fixed: FixedOrigin(itemId: UUID(), period: String(day.prefix(7)), isYearly: false)
    )
}

private func deleted(_ item: Txn) -> Txn {
    var copy = item
    copy.deletedAt = noon(item.occurredOn)
    return copy
}

/// 從週一起連續 count 天有記帳的一週：每天一筆日用（不屬於四組），spend 的那幾類都記在週一。
private func week(
    _ monday: String, _ spend: [String: Int] = [:], recorded count: Int = 4, ledger: UUID? = nil
) -> [Txn] {
    var rows: [Txn] = []
    for index in 0..<count {
        rows.append(row(10, on: plus(index, monday), "日用", ledger: ledger))
    }
    for (category, amount) in spend {
        rows.append(row(amount, on: monday, category, ledger: ledger))
    }
    return rows
}

/// 好幾個記完整的週，各花多少吃喝。
private func foodWeeks(_ list: [(monday: String, amount: Int)], ledger: UUID? = nil) -> [Txn] {
    var rows: [Txn] = []
    for item in list {
        rows.append(contentsOf: week(item.monday, ["飲食": item.amount], ledger: ledger))
    }
    return rows
}

/// 12/21 之前四個記完整的週，吃喝 2,000、2,200、2,400、2,600：平常 2,300，三級 2,190、1,890、1,610。
private func fourWeeks(ledger: UUID? = nil) -> [Txn] {
    foodWeeks([
        ("2026-11-23", 2000), ("2026-11-30", 2200), ("2026-12-07", 2400), ("2026-12-14", 2600),
    ], ledger: ledger)
}

private func input(_ rows: [Txn], _ today: String, ledger: UUID = mainLedger) -> WeeklyBidInput {
    WeeklyBidInput(transactions: rows, ledger: ledger, book: CategoryBook(), days: days, today: today)
}

private func bid(
    _ monday: String, _ group: WeeklyBidGroup = .food, level: WeeklyBidLevel = .medium, usual: Int = 2300,
    ledger: UUID = mainLedger
) -> WeeklyBid {
    WeeklyBid(
        weekStart: monday, group: group, ledgerId: ledger, usual: usual,
        limits: WeeklyBidRules.limits(usual: usual), level: level, placedOn: monday
    )
}

/// 一筆揭曉過的結果。
private func result(_ item: WeeklyBid, _ outcome: WeeklyBidOutcome = .kept) -> WeeklyBidResult {
    WeeklyBidResult(
        bid: item, outcome: outcome, spent: 0, recordedDays: 7, fish: nil, bonusFish: nil,
        bringsHermitCrab: false, revealedOn: plus(7, item.weekStart)
    )
}

private func running(_ item: WeeklyBid) -> WeeklyBidState {
    var state = WeeklyBidState()
    state.current = item
    return state
}

/// 喊一週吃喝中級（1,890），花 spend，下週一揭曉。
private func settle(
    _ state: inout WeeklyBidState, _ monday: String, spend: Int, recorded: Int = 4
) -> WeeklyBidResult? {
    state.current = bid(monday)
    let rows = week(monday, ["飲食": spend], recorded: recorded)
    return WeeklyBidRules.reveal(&state, input(rows, plus(7, monday)))
}

// MARK: - 哪些要算、記完整的週

final class WeeklyBidCountingTests: XCTestCase {
    func testGroupsMatchTheCatalog() {
        let names = Set(Categories.groups(.expense).map { $0.name })
        for group in WeeklyBidGroup.allCases {
            XCTAssertTrue(names.contains(group.categoryGroup), group.categoryGroup)
        }
        XCTAssertEqual(WeeklyBidGroup.of(Categories.named("飲食")), .food)
        XCTAssertEqual(WeeklyBidGroup.of(Categories.named("早餐")), .food)
        XCTAssertEqual(WeeklyBidGroup.of(Categories.named("計程車")), .transport)
        XCTAssertEqual(WeeklyBidGroup.of(Categories.named("電影")), .fun)
        XCTAssertEqual(WeeklyBidGroup.of(Categories.named("衣服")), .shopping)
        XCTAssertNil(WeeklyBidGroup.of(Categories.named("日用")))
        XCTAssertNil(WeeklyBidGroup.of(Categories.named("薪水")))
    }

    func testFishByGroupAndLevel() {
        var ids: [String] = []
        for group in WeeklyBidGroup.allCases {
            for level in WeeklyBidLevel.allCases { ids.append(group.fish(level)) }
        }
        let expected = ["B01", "B02", "B03", "B04", "B05", "B06", "B07", "B08", "B09", "B10", "B11", "B12"]
        XCTAssertEqual(ids, expected)
        XCTAssertEqual(WeeklyBidParams.standard.bonusFish, "B13")
    }

    /// 只算那本帳、那一週、那一組、自己花的。
    func testSpentCountsOnlyWhatMatters() {
        let rows = [
            row(100, on: "2026-12-21"), row(20, on: "2026-12-27", "咖啡"),
            row(1000, on: "2026-12-20"), row(1000, on: "2026-12-28"),
            row(1000, on: "2026-12-22", "交通"), row(1000, on: "2026-12-22", "薪水"),
            row(1000, on: "2026-12-22", oneOff: true), row(1000, on: "2026-12-22", ledger: trip),
            posted(1000, on: "2026-12-22"), deleted(row(1000, on: "2026-12-22")),
        ]
        XCTAssertEqual(WeeklyBidRules.spent(for: bid(thisWeek), input(rows, "2026-12-27")), 120)
    }

    /// 自己改過名字的內建分類還是算在原本那一組；自己新增的不屬於任何一組。
    func testRenamedAndCustomCategories() {
        var book = CategoryBook()
        let own = UUID()
        XCTAssertTrue(book.add("手搖", icon: "star.fill", kind: .expense, id: own, at: epoch))
        XCTAssertTrue(book.edit(Categories.named("飲食").id, name: "吃飯", icon: "star.fill"))
        let custom = Txn(
            fields: TxnFields(type: .expense, amount: 50, occurredOn: thisWeek, categoryId: own),
            createdAt: epoch, timeZone: "Asia/Taipei"
        )
        let data = WeeklyBidInput(
            transactions: [row(100, on: thisWeek), custom], ledger: mainLedger, book: book, days: days, today: thisWeek
        )
        XCTAssertEqual(WeeklyBidRules.spent(for: bid(thisWeek), data), 100)
    }

    private func full(_ rows: [Txn], today: String = thisWeek) -> [String] {
        let data = input(rows, today)
        return WeeklyBidWeeks(data).full(before: data.week, params: .standard)
    }

    func testFullWeekNeedsFourDays() {
        XCTAssertEqual(full(week("2026-12-14", recorded: 4)), ["2026-12-14"])
        XCTAssertEqual(full(week("2026-12-14", recorded: 3)), [])
        // 同一天記很多筆還是一天。
        XCTAssertEqual(full(week("2026-12-14", recorded: 3) + week("2026-12-14", recorded: 3)), [])
    }

    func testWhatCountsAsARecordedDay() {
        let three = week("2026-12-14", recorded: 3)
        XCTAssertEqual(full(three + [posted(100, on: "2026-12-18")]), [], "固定支出自動記的不算")
        XCTAssertEqual(full(three + [deleted(row(100, on: "2026-12-18"))]), [])
        XCTAssertEqual(full(three + [row(100, on: "2026-12-18", ledger: trip)]), [], "別本帳的不算")
        XCTAssertEqual(full(three + [row(100, on: "2026-12-18", "薪水")]), ["2026-12-14"], "收入也是有記帳")
        XCTAssertEqual(full(three + [row(100, on: "2026-12-18", oneOff: true)]), ["2026-12-14"])
    }

    func testWeekMustBeOver() {
        let rows = week("2026-12-07") + week("2026-12-14")
        XCTAssertEqual(full(rows, today: "2026-12-20"), ["2026-12-07"], "週日還沒過完")
        XCTAssertEqual(full(rows, today: "2026-12-21"), ["2026-12-14", "2026-12-07"])
    }

    /// 補的大概碰到的每一週都不算記完整。
    func testEstimateSpoilsEveryWeekItTouches() {
        let rows = week("2026-11-30") + week("2026-12-07") + week("2026-12-14")
        let range = DayRange(from: "2026-12-06", to: "2026-12-07")
        let estimate = row(500, on: "2026-12-07", "其他", estimate: range)
        XCTAssertEqual(full(rows + [estimate]), ["2026-12-14"])
        XCTAssertEqual(full(rows + [deleted(estimate)]).count, 3, "刪掉就不影響")
    }
}

// MARK: - 能喊哪一組、平常多少

final class WeeklyBidOfferTests: XCTestCase {
    private func offers(_ rows: [Txn], _ state: WeeklyBidState = WeeklyBidState()) -> [WeeklyBidOffer] {
        WeeklyBidRules.offers(state: state, input(rows, thisWeek))
    }

    private func usual(_ rows: [Txn], _ state: WeeklyBidState = WeeklyBidState()) -> Int? {
        WeeklyBidRules.usual(.food, state: state, input(rows, thisWeek))
    }

    func testNeedsThreeFullWeeks() {
        let empty = WeeklyBidState()
        let two = foodWeeks([("2026-12-07", 2000), ("2026-12-14", 2000)])
        XCTAssertEqual(WeeklyBidRules.stage(state: empty, input([], thisWeek)), .unavailable(weeksShort: 3))
        XCTAssertEqual(WeeklyBidRules.stage(state: empty, input(two, thisWeek)), .unavailable(weeksShort: 1))
        XCTAssertEqual(
            WeeklyBidRules.problem(.food, state: empty, input(two, thisWeek)), .notEnoughWeeks(short: 1)
        )
        let three = two + foodWeeks([("2026-11-30", 2000)])
        XCTAssertEqual(offers(three).map { $0.group }, [.food])
        XCTAssertNil(WeeklyBidRules.problem(.food, state: empty, input(three, thisWeek)))
    }

    /// 最近 4 個記完整的週裡，至少 3 週有花到。
    func testGroupMustBeRegular() {
        let empty = WeeklyBidState()
        var base: [Txn] = []
        for monday in ["2026-11-23", "2026-11-30", "2026-12-07", "2026-12-14"] {
            base.append(contentsOf: week(monday))
        }
        let two = base + [row(300, on: "2026-12-07", "電影"), row(300, on: "2026-12-14", "電影")]
        XCTAssertEqual(WeeklyBidRules.problem(.fun, state: empty, input(two, thisWeek)), .notRegular)
        XCTAssertEqual(WeeklyBidRules.stage(state: empty, input(two, thisWeek)), .unavailable(weeksShort: 0))
        let three = two + [row(300, on: "2026-11-30", "電影")]
        XCTAssertEqual(offers(three).map { $0.group }, [.fun])
        // 更早的第 5 週有花到不算。
        let older = two + week("2026-11-16", ["電影": 300])
        XCTAssertEqual(WeeklyBidRules.problem(.fun, state: empty, input(older, thisWeek)), .notRegular)
    }

    func testUsualIsTheMiddle() {
        XCTAssertEqual(usual(fourWeeks()), 2300, "四週取中間兩個平均")
        XCTAssertEqual(usual(fourWeeks() + foodWeeks([("2026-11-16", 9000)])), 2300, "只看最近 4 週")
        let three = foodWeeks([("2026-11-30", 1000), ("2026-12-07", 5000), ("2026-12-14", 2004)])
        XCTAssertEqual(usual(three), 2000, "三週取中間，取到十元")
        XCTAssertEqual(usual(three + [row(1, on: "2026-12-15")]), 2010, "2,005 進位")
        // 沒記完整的那一週跳過，拿更早的補。
        let older = foodWeeks([
            ("2026-11-16", 2000), ("2026-11-23", 2200), ("2026-11-30", 2400), ("2026-12-07", 2600),
        ])
        XCTAssertEqual(usual(older + week("2026-12-14", ["飲食": 9000], recorded: 3)), 2300)
    }

    func testLimitsRoundToTen() {
        XCTAssertEqual(WeeklyBidRules.limits(usual: 2300), WeeklyBidLimits(small: 2190, medium: 1890, large: 1610))
        XCTAssertEqual(WeeklyBidRules.limits(usual: 660), WeeklyBidLimits(small: 630, medium: 540, large: 460))
        XCTAssertEqual(WeeklyBidRules.limits(usual: 1000), WeeklyBidLimits(small: 950, medium: 820, large: 700))
    }

    /// 喊過這一組的週不拿來算這一組的平常，才不會越守越低。
    func testBidWeeksDoNotLowerUsual() {
        let rows = foodWeeks([
            ("2026-11-16", 2400), ("2026-11-23", 2000), ("2026-11-30", 2200), ("2026-12-07", 2400),
            ("2026-12-14", 800),
        ])
        XCTAssertEqual(usual(rows), 2100, "沒喊過：800、2,200、2,000、2,400 的中間")
        var state = WeeklyBidState()
        state.history = [result(bid("2026-12-14", .shopping))]
        XCTAssertEqual(usual(rows, state), 2100, "那一週喊的是別組，照算")
        state.history = [result(bid("2026-12-14", ledger: trip))]
        XCTAssertEqual(usual(rows, state), 2100, "別本帳喊的，照算")
        state.history = [result(bid("2026-12-14"))]
        XCTAssertEqual(usual(rows, state), 2300, "跳過 800，補上更早的 2,400")
        state.history.append(result(bid("2026-11-16")))
        XCTAssertEqual(usual(rows, state), 2200, "剩三週取中間")
    }

    /// 往回最多 12 週（到 9/28 那一週）；不到 3 個就沿用上次的平常。
    func testFallsBackToLastUsualAfterTwelveWeeks() {
        var state = WeeklyBidState()
        for monday in ["2026-11-23", "2026-11-30", "2026-12-07", "2026-12-14"] {
            state.history.append(result(bid(monday, usual: monday == "2026-12-14" ? 2500 : 2300)))
        }
        let rows = fourWeeks() + foodWeeks([
            ("2026-09-14", 1000), ("2026-09-21", 1000), ("2026-09-28", 3000), ("2026-10-05", 3000),
        ])
        XCTAssertEqual(usual(rows, state), 2500, "範圍內只有兩週，用最後一次喊價的平常")
        XCTAssertEqual(offers(rows, state).first?.usual, 2500)
        XCTAssertEqual(usual(rows + foodWeeks([("2026-10-12", 3000)]), state), 3000, "剛好三週就重算")
    }

    /// 停用很久才回來：以前的週太舊，沒喊過就要重新記三週。
    func testOldWeeksAloneAreNotEnough() {
        let rows = foodWeeks([("2026-06-01", 2000), ("2026-06-08", 2000), ("2026-06-15", 2000)])
        var state = WeeklyBidState()
        XCTAssertNil(usual(rows))
        XCTAssertEqual(WeeklyBidRules.stage(state: state, input(rows, thisWeek)), .unavailable(weeksShort: 3))
        let oneNew = rows + foodWeeks([("2026-12-14", 2000)])
        XCTAssertEqual(WeeklyBidRules.stage(state: state, input(oneNew, thisWeek)), .unavailable(weeksShort: 2))
        state.history = [result(bid("2026-06-22", ledger: trip))]
        XCTAssertNil(usual(rows, state), "別本帳的平常不能拿來用")
        state.history = [result(bid("2026-06-22"))]
        XCTAssertEqual(offers(rows, state).first?.usual, 2300)
    }

    func testRecommendsBiggestExceptLastWeeks() {
        var rows = fourWeeks()
        for monday in ["2026-11-23", "2026-11-30", "2026-12-07", "2026-12-14"] {
            rows.append(row(500, on: monday, "交通"))
            rows.append(row(900, on: monday, "購物"))
        }
        let fresh = offers(rows)
        XCTAssertEqual(fresh.map { $0.group }, [.food, .shopping, .transport])
        XCTAssertEqual(fresh.map { $0.usual }, [2300, 900, 500])
        XCTAssertEqual(fresh.first?.lastWeekSpent, 2600)
        XCTAssertEqual(fresh.first?.wasLastWeek, false)

        var state = WeeklyBidState()
        state.history = [result(bid("2026-12-14"))]
        XCTAssertEqual(offers(rows, state).map { $0.group }, [.shopping, .transport, .food])
        // 上上週喊的不影響。
        state.history = [result(bid("2026-12-07"))]
        XCTAssertEqual(offers(rows, state).first?.group, .food)
    }

    /// 只有一組能喊，可以連著喊。
    func testOnlyGroupCanRepeat() {
        var state = WeeklyBidState()
        state.history = [result(bid("2026-12-14"))]
        let list = offers(fourWeeks(), state)
        XCTAssertEqual(list.map { $0.group }, [.food])
        XCTAssertEqual(list.first?.wasLastWeek, true)
        XCTAssertTrue(WeeklyBidRules.place(.food, level: .small, state: &state, input(fourWeeks(), thisWeek)))
    }
}

// MARK: - 喊、改喊

final class WeeklyBidPlaceTests: XCTestCase {
    func testOnlyMondayAndTuesday() {
        for index in 0..<7 {
            let data = input(fourWeeks(), plus(index, thisWeek))
            var state = WeeklyBidState()
            let stage = WeeklyBidRules.stage(state: state, data)
            let placed = WeeklyBidRules.place(.food, level: .large, state: &state, data)
            XCTAssertEqual(placed, index <= 1, data.today)
            if index <= 1 {
                guard case .canBid(let list) = stage else {
                    XCTFail("\(data.today) 要可以喊")
                    continue
                }
                XCTAssertEqual(list.map { $0.group }, [.food])
            } else {
                XCTAssertEqual(stage, .nothing, data.today)
                XCTAssertNil(state.current)
            }
        }
    }

    func testPlaceStoresEverything() throws {
        var state = WeeklyBidState()
        XCTAssertTrue(WeeklyBidRules.place(.food, level: .large, state: &state, input(fourWeeks(), "2026-12-22")))
        let saved = try XCTUnwrap(state.current)
        XCTAssertEqual(saved.weekStart, thisWeek)
        XCTAssertEqual(saved.group, .food)
        XCTAssertEqual(saved.ledgerId, mainLedger)
        XCTAssertEqual(saved.usual, 2300)
        XCTAssertEqual(saved.limits, WeeklyBidLimits(small: 2190, medium: 1890, large: 1610))
        XCTAssertEqual(saved.level, .large)
        XCTAssertEqual(saved.limit, 1610)
        XCTAssertEqual(saved.placedOn, "2026-12-22")
        XCTAssertFalse(saved.isChanged)
    }

    func testOncePerWeek() {
        let data = input(fourWeeks(), thisWeek)
        var state = WeeklyBidState()
        XCTAssertTrue(WeeklyBidRules.place(.food, level: .small, state: &state, data))
        let before = state
        XCTAssertFalse(WeeklyBidRules.place(.food, level: .large, state: &state, data))
        XCTAssertEqual(state, before)
        // 這一週已經有結果了（日期倒退才會發生）也不能再喊。
        state = WeeklyBidState()
        state.history = [result(bid(thisWeek))]
        XCTAssertFalse(WeeklyBidRules.place(.food, level: .small, state: &state, data))
        XCTAssertEqual(WeeklyBidRules.stage(state: state, data), .nothing)
    }

    func testCannotPlaceAGroupThatIsNotOffered() {
        var state = WeeklyBidState()
        XCTAssertFalse(WeeklyBidRules.place(.fun, level: .small, state: &state, input(fourWeeks(), thisWeek)))
        XCTAssertNil(state.current)
    }

    /// 上週的還沒揭曉，不能喊這週的；揭曉完就可以。
    func testMustRevealFirst() {
        let last = bid("2026-12-14")
        var state = running(last)
        let data = input(fourWeeks(), thisWeek)
        XCTAssertEqual(WeeklyBidRules.stage(state: state, data), .waitingReveal(last))
        XCTAssertFalse(WeeklyBidRules.place(.food, level: .small, state: &state, data))
        XCTAssertNotNil(WeeklyBidRules.reveal(&state, data))
        XCTAssertTrue(WeeklyBidRules.place(.food, level: .small, state: &state, data))
    }

    /// 週三不能改，週四、週五可以，週末不行。
    func testChangeOnlyOnThursdayAndFriday() {
        for index in 0..<7 {
            let data = input([row(100, on: thisWeek)], plus(index, thisWeek))
            var state = running(bid(thisWeek))
            let isOpen = index == 3 || index == 4
            let levels: [WeeklyBidLevel] = isOpen ? [.small, .large] : []
            XCTAssertEqual(WeeklyBidRules.changeLevels(state: state, data), levels, data.today)
            let progress = WeeklyBidProgress(bid: bid(thisWeek), spent: 100, daysLeft: 7 - index)
            let expected: WeeklyBidStage = isOpen
                ? .canChange(progress, levels: levels) : .running(progress)
            XCTAssertEqual(WeeklyBidRules.stage(state: state, data), expected, data.today)
            XCTAssertEqual(WeeklyBidRules.change(to: .large, state: &state, data), isOpen, data.today)
        }
    }

    func testChangeOnlyOnce() {
        let data = input([row(100, on: thisWeek)], "2026-12-24")
        var state = running(bid(thisWeek))
        XCTAssertFalse(WeeklyBidRules.change(to: .medium, state: &state, data), "同一級不算改")
        XCTAssertTrue(WeeklyBidRules.change(to: .large, state: &state, data))
        XCTAssertEqual(state.current?.level, .large)
        XCTAssertEqual(state.current?.limit, 1610)
        XCTAssertEqual(state.current?.changedFrom, .medium)
        XCTAssertEqual(state.current?.changedOn, "2026-12-24")
        XCTAssertFalse(WeeklyBidRules.change(to: .small, state: &state, data))
        let friday = input([row(100, on: thisWeek)], "2026-12-25")
        XCTAssertEqual(WeeklyBidRules.changeLevels(state: state, friday), [])
        XCTAssertEqual(state.current?.level, .large)
    }

    /// 選了照原本的就不再問，也不能再改；平日不能選；舊存檔沒有這一欄也讀得出來。
    func testKeepStopsAsking() throws {
        let rows = [row(100, on: thisWeek)]
        var state = running(bid(thisWeek))
        XCTAssertFalse(WeeklyBidRules.keep(state: &state, input(rows, "2026-12-23")), "週三還沒問")
        XCTAssertNil(state.current?.keptOn)

        let old = try JSONDecoder().decode(WeeklyBidState.self, from: JSONEncoder().encode(state))
        XCTAssertEqual(old, state)

        let thursday = input(rows, "2026-12-24")
        XCTAssertTrue(WeeklyBidRules.keep(state: &state, thursday))
        XCTAssertEqual(state.current?.keptOn, "2026-12-24")
        XCTAssertEqual(state.current?.level, .medium)
        XCTAssertFalse(WeeklyBidRules.keep(state: &state, thursday))
        for day in ["2026-12-24", "2026-12-25"] {
            guard case .running = WeeklyBidRules.stage(state: state, input(rows, day)) else {
                return XCTFail("選過照原本的，\(day) 不該再問")
            }
            XCTAssertFalse(WeeklyBidRules.change(to: .large, state: &state, input(rows, day)))
        }
        let saved = try JSONDecoder().decode(WeeklyBidState.self, from: JSONEncoder().encode(state))
        XCTAssertEqual(saved, state)
    }

    /// 目前花費剛好等於那一級可以改，多一元就不行。
    func testChangeOnlyToLevelsNotPassed() {
        func levels(_ level: WeeklyBidLevel, spent: Int) -> [WeeklyBidLevel] {
            let data = input([row(spent, on: thisWeek)], "2026-12-24")
            return WeeklyBidRules.changeLevels(state: running(bid(thisWeek, level: level)), data)
        }
        XCTAssertEqual(levels(.small, spent: 1610), [.medium, .large])
        XCTAssertEqual(levels(.small, spent: 1611), [.medium])
        XCTAssertEqual(levels(.small, spent: 1890), [.medium])
        XCTAssertEqual(levels(.small, spent: 1891), [])
        XCTAssertEqual(levels(.large, spent: 1700), [.small, .medium], "超過了可以往上退")
        XCTAssertEqual(levels(.large, spent: 2191), [])
        let data = input([row(1891, on: thisWeek)], "2026-12-24")
        var state = running(bid(thisWeek, level: .small))
        XCTAssertFalse(WeeklyBidRules.change(to: .medium, state: &state, data))
        guard case .running = WeeklyBidRules.stage(state: state, data) else {
            return XCTFail("沒有可以改的級，就照平常顯示")
        }
    }

    func testNothingWithoutABid() {
        var state = WeeklyBidState()
        let data = input(fourWeeks(), "2026-12-24")
        XCTAssertNil(WeeklyBidRules.progress(state: state, data))
        XCTAssertEqual(WeeklyBidRules.changeLevels(state: state, data), [])
        XCTAssertFalse(WeeklyBidRules.change(to: .small, state: &state, data))
        XCTAssertNil(WeeklyBidRules.reveal(&state, data))
        XCTAssertEqual(state, WeeklyBidState())
    }

    func testProgressLeftAndDays() throws {
        let state = running(bid(thisWeek))
        let monday = try XCTUnwrap(WeeklyBidRules.progress(state: state, input([], thisWeek)))
        XCTAssertEqual(monday.left, 1890)
        XCTAssertEqual(monday.daysLeft, 7)
        let sunday = try XCTUnwrap(
            WeeklyBidRules.progress(state: state, input([row(2000, on: thisWeek)], "2026-12-27"))
        )
        XCTAssertEqual(sunday.left, 0)
        XCTAssertEqual(sunday.over, 110)
        XCTAssertEqual(sunday.daysLeft, 1)
    }

    /// 切到別本帳，看到的還是喊的時候那一本。
    func testBidStaysWithItsLedger() {
        var state = WeeklyBidState()
        let rows = fourWeeks(ledger: trip)
        XCTAssertFalse(WeeklyBidRules.place(.food, level: .small, state: &state, input(rows, thisWeek)))
        XCTAssertTrue(WeeklyBidRules.place(.food, level: .small, state: &state, input(rows, thisWeek, ledger: trip)))
        let more = rows + [row(300, on: thisWeek, ledger: trip), row(999, on: thisWeek)]
        XCTAssertEqual(WeeklyBidRules.progress(state: state, input(more, "2026-12-23"))?.spent, 300)
    }
}

// MARK: - 揭曉

final class WeeklyBidRevealTests: XCTestCase {
    /// 週日還不行，下週一就可以，晚幾週才打開也可以。
    func testRevealFromNextMonday() {
        let rows = week(thisWeek, ["飲食": 100])
        var state = running(bid(thisWeek))
        XCTAssertNil(WeeklyBidRules.reveal(&state, input(rows, "2026-12-27")))
        XCTAssertNotNil(state.current)
        var late = state
        XCTAssertEqual(WeeklyBidRules.reveal(&state, input(rows, "2026-12-28"))?.outcome, .kept)
        XCTAssertNil(state.current)
        XCTAssertEqual(state.history.count, 1)
        XCTAssertNil(WeeklyBidRules.reveal(&state, input(rows, "2026-12-28")), "不會揭曉第二次")
        XCTAssertEqual(WeeklyBidRules.reveal(&late, input(rows, "2027-01-20"))?.outcome, .kept)
    }

    /// 剛好等於喊的金額是守住，多一元就沒守住。
    func testExactAmountIsKept() throws {
        var state = WeeklyBidState()
        let kept = try XCTUnwrap(settle(&state, "2026-12-07", spend: 1890))
        XCTAssertEqual(kept.outcome, .kept)
        XCTAssertEqual(kept.spent, 1890)
        XCTAssertEqual(kept.recordedDays, 4)
        XCTAssertEqual(kept.fish, "B02")
        XCTAssertEqual(kept.revealedOn, "2026-12-14")
        XCTAssertEqual(state.fishCounts, ["B02": 1])
        let missed = try XCTUnwrap(settle(&state, "2026-12-14", spend: 1891))
        XCTAssertEqual(missed.outcome, .missed)
        XCTAssertNil(missed.fish)
        XCTAssertEqual(state.fishCounts, ["B02": 1])
    }

    /// 揭曉之後再補記，結果不變。
    func testResultIsFinal() {
        var state = running(bid(thisWeek))
        let rows = week(thisWeek, ["飲食": 100])
        _ = WeeklyBidRules.reveal(&state, input(rows, "2026-12-28"))
        let before = state
        let more = input(rows + [row(9000, on: "2026-12-23")], "2026-12-29")
        XCTAssertNil(WeeklyBidRules.reveal(&state, more))
        _ = WeeklyBidRules.stage(state: state, more)
        XCTAssertEqual(state, before)
    }

    /// 改喊過的照改過的那一級算。
    func testChangedLevelDecides() {
        let rows = week(thisWeek, ["飲食": 1700])
        var state = running(bid(thisWeek, level: .large))
        XCTAssertTrue(WeeklyBidRules.change(to: .small, state: &state, input(rows, "2026-12-25")))
        let item = WeeklyBidRules.reveal(&state, input(rows, "2026-12-28"))
        XCTAssertEqual(item?.outcome, .kept)
        XCTAssertEqual(item?.fish, "B01")
        XCTAssertEqual(item?.bid.changedFrom, .large)
    }

    func testTooFewRecords() {
        var state = WeeklyBidState()
        XCTAssertEqual(settle(&state, "2026-12-07", spend: 100, recorded: 3)?.outcome, .tooFewRecords)
        let over = settle(&state, "2026-12-14", spend: 9000, recorded: 3)
        XCTAssertEqual(over?.outcome, .tooFewRecords, "花超過也一樣，記得太少就不算")
        XCTAssertEqual(over?.bringsHermitCrab, false)
        XCTAssertEqual(state.fishCounts, [:])
        XCTAssertEqual(state.history.count, 2)
    }

    /// 按過今天沒花錢的日子補得進來；同一天已經有記、別週按的都不多算。
    func testNoSpendDaysCount() {
        let rows = week(thisWeek, ["飲食": 100], recorded: 3)
        func outcome(_ marks: [String]) -> WeeklyBidOutcome? {
            var state = running(bid(thisWeek))
            for day in marks { WeeklyBidRules.markNoSpend(&state, on: day) }
            return WeeklyBidRules.reveal(&state, input(rows, "2026-12-28"))?.outcome
        }
        XCTAssertEqual(outcome(["2026-12-27"]), .kept)
        XCTAssertEqual(outcome([thisWeek]), .tooFewRecords)
        XCTAssertEqual(outcome(["2026-12-20", "2026-12-28"]), .tooFewRecords)
        var state = WeeklyBidState()
        WeeklyBidRules.markNoSpend(&state, on: thisWeek)
        WeeklyBidRules.markNoSpend(&state, on: thisWeek)
        XCTAssertEqual(state.noSpendDays, [thisWeek])
    }

    func testHermitCrabOnlyOnFirstMiss() {
        var state = WeeklyBidState()
        XCTAssertEqual(settle(&state, "2026-11-30", spend: 100)?.bringsHermitCrab, false)
        XCTAssertEqual(settle(&state, "2026-12-07", spend: 9000, recorded: 3)?.bringsHermitCrab, false)
        XCTAssertEqual(settle(&state, "2026-12-14", spend: 9000)?.bringsHermitCrab, true)
        XCTAssertEqual(settle(&state, "2026-12-21", spend: 9000)?.bringsHermitCrab, false)
    }

    /// 同一個月守住第 3 週多一條，第 4 週不再給；中間沒守住不影響。
    func testBonusOncePerMonth() {
        var state = WeeklyBidState()
        XCTAssertNil(settle(&state, "2026-12-07", spend: 100)?.bonusFish)
        XCTAssertNil(settle(&state, "2026-12-14", spend: 100)?.bonusFish)
        XCTAssertEqual(settle(&state, "2026-12-21", spend: 100)?.bonusFish, "B13")
        XCTAssertNil(settle(&state, "2026-12-28", spend: 100)?.bonusFish)
        XCTAssertEqual(state.fishCounts, ["B02": 4, "B13": 1])

        var gap = WeeklyBidState()
        XCTAssertNil(settle(&gap, "2026-12-07", spend: 100)?.bonusFish)
        XCTAssertNil(settle(&gap, "2026-12-14", spend: 9000)?.bonusFish)
        XCTAssertNil(settle(&gap, "2026-12-21", spend: 100)?.bonusFish)
        XCTAssertEqual(settle(&gap, "2026-12-28", spend: 100)?.bonusFish, "B13")
    }

    /// 一週算在它的週一那個月：11/30 那週算 11 月，12/28 那週隔年才揭曉也算 12 月。
    func testWeekBelongsToTheMonthOfItsMonday() {
        var state = WeeklyBidState()
        XCTAssertNil(settle(&state, "2026-11-16", spend: 100)?.bonusFish)
        XCTAssertNil(settle(&state, "2026-11-23", spend: 100)?.bonusFish)
        XCTAssertEqual(settle(&state, "2026-11-30", spend: 100)?.bonusFish, "B13")
        XCTAssertNil(settle(&state, "2026-12-14", spend: 100)?.bonusFish)
        XCTAssertNil(settle(&state, "2026-12-21", spend: 100)?.bonusFish)
        let last = settle(&state, "2026-12-28", spend: 100)
        XCTAssertEqual(last?.revealedOn, "2027-01-04")
        XCTAssertEqual(last?.bonusFish, "B13")
        XCTAssertNil(settle(&state, "2027-01-04", spend: 100)?.bonusFish, "1 月重新算")
    }

    /// 跨年的那一週（12/28 到 1/3）從喊到揭曉。
    func testWeekAcrossNewYear() {
        var state = WeeklyBidState()
        var rows = fourWeeks() + foodWeeks([("2026-12-21", 2300)])
        XCTAssertTrue(WeeklyBidRules.place(.food, level: .medium, state: &state, input(rows, "2026-12-29")))
        XCTAssertEqual(state.current?.weekStart, "2026-12-28")
        // 2,200、2,400、2,600、2,300 的中間：2,350。
        XCTAssertEqual(state.current?.usual, 2350)
        rows += [
            row(100, on: "2026-12-28"), row(100, on: "2026-12-31"), row(100, on: "2027-01-01"),
            row(100, on: "2027-01-03"), row(5000, on: "2027-01-04"),
        ]
        let friday = input(rows, "2027-01-01")
        XCTAssertEqual(WeeklyBidRules.progress(state: state, friday)?.daysLeft, 3)
        XCTAssertEqual(WeeklyBidRules.changeLevels(state: state, friday), [.small, .large])
        XCTAssertNil(WeeklyBidRules.reveal(&state, input(rows, "2027-01-03")))
        let item = WeeklyBidRules.reveal(&state, input(rows, "2027-01-04"))
        XCTAssertEqual(item?.spent, 400)
        XCTAssertEqual(item?.recordedDays, 4)
        XCTAssertEqual(item?.outcome, .kept)
    }
}

// MARK: - 存檔

final class WeeklyBidStateTests: XCTestCase {
    private func decode(_ json: String) throws -> WeeklyBidState {
        try JSONDecoder().decode(WeeklyBidState.self, from: Data(json.utf8))
    }

    private let bidJSON = """
    {"weekStart":"2026-12-14","group":"food","ledgerId":"BA1CA100-0000-4000-8000-000000000001","usual":2300,
    "limits":{"small":2190,"medium":1890,"large":1610},"level":"medium","placedOn":"2026-12-14"}
    """

    func testRoundTrip() throws {
        var state = WeeklyBidState()
        _ = settle(&state, "2026-12-07", spend: 100)
        _ = settle(&state, "2026-12-14", spend: 9000)
        state.current = bid(thisWeek)
        XCTAssertTrue(WeeklyBidRules.change(to: .small, state: &state, input([], "2026-12-24")))
        WeeklyBidRules.markNoSpend(&state, on: "2026-12-24")
        let data = try JSONEncoder().encode(state)
        XCTAssertEqual(try JSONDecoder().decode(WeeklyBidState.self, from: data), state)
    }

    /// 舊存檔少幾欄也讀得出來。
    func testMissingFieldsUseDefaults() throws {
        XCTAssertEqual(try decode("{}"), WeeklyBidState())
        let state = try decode("{\"noSpendDays\":[\"2026-12-24\"],\"history\":[{\"bid\":\(bidJSON),\"outcome\":\"kept\"}]}")
        XCTAssertEqual(state.noSpendDays, ["2026-12-24"])
        XCTAssertNil(state.current)
        XCTAssertEqual(state.fishCounts, [:])
        let item = try XCTUnwrap(state.history.first)
        XCTAssertEqual(item.bid, bid("2026-12-14"))
        XCTAssertEqual(item.outcome, .kept)
        XCTAssertEqual(item.spent, 0)
        XCTAssertNil(item.fish)
        XCTAssertFalse(item.bringsHermitCrab)
    }

    /// 比這一版新、讀不懂的那一筆丟掉，其他照留。
    func testUnknownValuesDoNotLoseTheRest() throws {
        let good = "{\"bid\":\(bidJSON),\"outcome\":\"missed\"}"
        let strange = "{\"bid\":\(bidJSON),\"outcome\":\"somethingNew\"}"
        let state = try decode(
            "{\"current\":{\"group\":\"pets\"},\"history\":[\(strange),\(good)],\"fishCounts\":{\"B02\":2}}"
        )
        XCTAssertNil(state.current)
        XCTAssertEqual(state.history.map { $0.outcome }, [.missed])
        XCTAssertEqual(state.fishCounts, ["B02": 2])
    }
}
