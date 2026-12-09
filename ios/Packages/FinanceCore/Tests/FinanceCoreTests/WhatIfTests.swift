import XCTest
@testable import FinanceCore

// 如果少花一點：平常每月花多少、加減的邊界、每月少花與一年、存錢那一句、存成多少預算。

private let days = Days.taipei
private let epoch = Date(timeIntervalSince1970: 0)
private let today = "2026-11-25"

private func tx(
    _ amount: Int, _ day: String, _ category: String = "飲食", oneOff: Bool = false, fixed: FixedOrigin? = nil,
    deleted: Bool = false
) -> Txn {
    let c = Categories.named(category)
    var row = Txn(
        fields: TxnFields(type: c.kind, amount: amount, occurredOn: day, categoryId: c.id, isOneOff: oneOff),
        createdAt: epoch, timeZone: "Asia/Taipei", fixed: fixed
    )
    if deleted { row.deletedAt = Date(timeIntervalSince1970: 1) }
    return row
}

private func fixedItem(
    _ amount: Int, _ note: String, _ schedule: FixedSchedule, category: String = "居住", order: TimeInterval = 0
) -> FixedExpense {
    FixedExpense(
        fields: FixedFields(amount: amount, categoryId: Categories.named(category).id, note: note, schedule: schedule),
        startsOn: "2026-11-01", createdAt: epoch.addingTimeInterval(order)
    )
}

private func base(
    _ rows: [Txn], budget: Int? = nil, fixed: [FixedExpense] = [], savings: SavingsProgress? = nil
) -> WhatIfBase? {
    WhatIf.base(
        today: today, transactions: rows,
        budgets: budget.map { [Budget(month: "2026-01-01", amount: $0, createdAt: epoch)] } ?? [],
        fixed: fixed, book: CategoryBook(), days: days, savings: savings
    )
}

/// 線框上的數字：飲食平常 8,200、購物 4,600，健身房 1,200、停車月租 1,500，另外一筆一年一次的車險。
private let sampleRows = [tx(8200, "2026-10-10"), tx(4600, "2026-10-12", "購物")]
private let sampleFixed = [
    fixedItem(1200, "健身房", .monthly(day: 28), category: "運動", order: 2),
    fixedItem(1500, "停車月租", .monthly(day: 3), category: "停車", order: 1),
    fixedItem(12000, "車險", .yearly(month: 3, day: 15), category: "保險", order: 3),
]

/// 飲食減三下、購物減兩下、健身房關掉：每月少花 3,700。
private func sampleChoice(_ start: WhatIfBase) -> WhatIfChoice {
    var choice = WhatIfChoice()
    for _ in 0..<3 { choice.lower(start.categories[0]) }
    for _ in 0..<2 { choice.lower(start.categories[1]) }
    if let gym = start.fixed.first(where: { $0.title == "健身房" }) { choice.setPaying(false, gym) }
    return choice
}

final class WhatIfTests: XCTestCase {
    // MARK: - 平常每月

    func testUsualIsTheMonthlyAverageOfTheLastThreeFullMonths() throws {
        let rows = [
            tx(7777, "2026-11-03"),  // 這個月還沒過完，不算
            tx(3000, "2026-10-02"), tx(1000, "2026-10-20"), tx(900, "2026-10-21", "交通"),
            tx(5000, "2026-09-15"),
            tx(4100, "2026-08-31"),
            tx(99999, "2026-07-10"),  // 第四個月，不拿
        ]
        let start = try XCTUnwrap(base(rows))
        XCTAssertEqual(start.months, 3)
        XCTAssertEqual(start.categories.map(\.name), ["飲食", "交通"])
        XCTAssertEqual(start.categories.map(\.usual), [4400, 300], "13,100 分三個月是 4,366.7；900 分三個月是 300")
        XCTAssertEqual(start.usualTotal, 4700)
        XCTAssertNil(start.budget)
        XCTAssertNil(start.savingsRemaining)
        XCTAssertTrue(start.fixed.isEmpty)
    }

    func testMonthsWithoutRecordsAreSkipped() throws {
        // 十月沒記，往前拿九月和八月。
        let start = try XCTUnwrap(base([tx(2000, "2026-09-05"), tx(4000, "2026-08-05")]))
        XCTAssertEqual(start.months, 2)
        XCTAssertEqual(start.categories.map(\.usual), [3000])
        XCTAssertEqual(
            WhatIf.usualMonths(before: today, transactions: [tx(1, "2026-09-05"), tx(1, "2026-08-05")], days: days),
            ["2026-09", "2026-08"]
        )
    }

    func testOneOffFixedDeletedAndIncomeAreNotUsual() throws {
        let rent = FixedOrigin(itemId: UUID(), period: "2026-10", isYearly: false)
        let rows = [
            tx(2000, "2026-10-03"),
            tx(4650, "2026-10-18", "交通", oneOff: true),
            tx(12000, "2026-10-05", "居住", fixed: rent),
            tx(999, "2026-10-09", "購物", deleted: true),
            tx(42000, "2026-10-05", "薪水"),
        ]
        let start = try XCTUnwrap(base(rows))
        XCTAssertEqual(start.categories.map(\.name), ["飲食"])
        XCTAssertEqual(start.categories.map(\.usual), [2000])
        XCTAssertEqual(start.usualTotal, 2000)
        XCTAssertEqual(start.monthlyKeep, 42000 - 2000 - 4650 - 12000, "留多少看全部的收入和支出，刪掉的不算")
    }

    func testNilWithoutOneFullMonth() {
        XCTAssertNil(base([]))
        XCTAssertNil(base([tx(500, "2026-11-01"), tx(800, "2026-11-24")]), "紀錄都在這個月")
        XCTAssertNil(base([tx(500, "2026-10-10", deleted: true)]), "刪掉的不算有紀錄")
        let rent = FixedOrigin(itemId: UUID(), period: "2026-10", isYearly: false)
        XCTAssertNil(base([tx(12000, "2026-10-05", "居住", fixed: rent)]), "整個月都是自動記的，不算有在記")
        XCTAssertNil(base([tx(500, "2026-04-10")]), "太久以前的不拿")
        XCTAssertNil(base([tx(4650, "2026-10-18", "交通", oneOff: true)]), "沒有東西可以調")
        XCTAssertNotNil(base([tx(500, "2026-10-10")]))
        XCTAssertNotNil(
            base([tx(4650, "2026-10-18", "交通", oneOff: true)], fixed: sampleFixed), "分類沒得調，還有固定支出可以關"
        )
    }

    func testRoundsToTheNearestHundred() throws {
        XCTAssertEqual(WhatIf.rounded(1149, over: 1), 1100)
        XCTAssertEqual(WhatIf.rounded(1150, over: 1), 1200)
        XCTAssertEqual(WhatIf.rounded(15090, over: 3), 5000)
        XCTAssertEqual(WhatIf.rounded(1170, over: 3), 400)
        XCTAssertEqual(WhatIf.rounded(150, over: 3), 100)
        XCTAssertEqual(WhatIf.rounded(149, over: 3), 0)
        XCTAssertEqual(WhatIf.rounded(100, over: 0), 0)
        // 四捨五入後是 0 的不列。
        let start = try XCTUnwrap(base([tx(1234, "2026-10-10"), tx(40, "2026-10-11", "交通")]))
        XCTAssertEqual(start.categories.map(\.name), ["飲食"])
        XCTAssertEqual(start.categories.map(\.usual), [1200])
    }

    func testListsTheTopFiveCategories() throws {
        let rows = [
            tx(300, "2026-10-01", "娛樂"), tx(400, "2026-10-02", "訂閱"), tx(1100, "2026-10-03", "購物"),
            tx(1100, "2026-10-04", "交通"), tx(1200, "2026-10-05", "日用"), tx(5000, "2026-10-06"),
            tx(9000, "2026-10-07", "居住"),
        ]
        let start = try XCTUnwrap(base(rows))
        XCTAssertEqual(start.categories.map(\.name), ["居住", "飲食", "日用", "交通", "購物"], "一樣多照名字排")
        XCTAssertEqual(start.usualTotal, 18100, "合計是全部的分類，不是列出來的五類而已")
    }

    func testDemoDataGivesTheNumbersTheScreenTestExpects() throws {
        let demo = DemoData.planned
        let start = try XCTUnwrap(WhatIf.base(
            today: today, transactions: demo.transactions(today: today, days: days),
            budgets: demo.budgets(today: today, days: days), fixed: demo.fixed(today: today, days: days),
            book: CategoryBook(), days: days
        ))
        XCTAssertEqual(start.categories.map(\.name), ["居住", "飲食", "日用", "交通", "購物"])
        XCTAssertEqual(start.categories.map(\.usual), [9000, 5000, 1200, 1100, 1100])
        XCTAssertEqual(start.fixed.map(\.title), ["停車月租", "健身房", "網路"])
        XCTAssertEqual(start.fixed.map(\.amount), [1500, 1200, 699])
        XCTAssertEqual(start.budget, 36000)
        XCTAssertNil(WhatIf.base(
            today: today, transactions: DemoData.fresh.transactions(today: today, days: days), budgets: [], fixed: [],
            book: CategoryBook(), days: days
        ))
    }

    // MARK: - 固定支出

    func testListsActiveMonthlyFixedOnly() throws {
        let ended = fixedItem(800, "舊的", .monthly(day: 1), order: 4).ended(on: "2026-11-10")
        let unnamed = fixedItem(699, "", .monthly(day: 30), category: "網路", order: 5)
        let start = try XCTUnwrap(base(sampleRows, fixed: sampleFixed + [ended, unnamed]))
        XCTAssertEqual(start.fixed.map(\.title), ["停車月租", "健身房", "網路"], "照幾號排；每年一次的、刪掉的不列；沒名稱用分類名")
        XCTAssertEqual(start.fixed.map(\.amount), [1500, 1200, 699])
        XCTAssertEqual(start.fixedTotal, 3399)
        XCTAssertEqual(WhatIfText.fixedAmount(start.fixed[1]), "每月 NT$1,200")
    }

    // MARK: - 加減

    func testStepsStopAtZeroAndAtUsual() throws {
        XCTAssertEqual(WhatIf.lowered(700), 200)
        XCTAssertEqual(WhatIf.lowered(200), 0)
        XCTAssertEqual(WhatIf.lowered(0), 0)
        XCTAssertEqual(WhatIf.raised(0, usual: 1100), 500)
        XCTAssertEqual(WhatIf.raised(1000, usual: 1100), 1100)
        XCTAssertEqual(WhatIf.raised(1100, usual: 1100), 1100)

        let line = try XCTUnwrap(base([tx(1100, "2026-10-10")])?.categories.first)
        var choice = WhatIfChoice()
        XCTAssertEqual(choice.amount(of: line), 1100)
        XCTAssertFalse(choice.isChanged(line))
        XCTAssertFalse(choice.canRaise(line), "只能往下調")
        XCTAssertTrue(choice.canLower(line))
        choice.raise(line)
        XCTAssertEqual(choice.amount(of: line), 1100)

        choice.lower(line)
        XCTAssertEqual(choice.amount(of: line), 600)
        XCTAssertTrue(choice.isChanged(line))
        choice.lower(line)
        choice.lower(line)
        XCTAssertEqual(choice.amount(of: line), 0)
        XCTAssertFalse(choice.canLower(line))
        choice.lower(line)
        XCTAssertEqual(choice.amount(of: line), 0)

        choice.raise(line)
        XCTAssertEqual(choice.amount(of: line), 500)
        choice.raise(line)
        choice.raise(line)
        XCTAssertEqual(choice.amount(of: line), 1100)
        XCTAssertFalse(choice.isChanged(line))
    }

    // MARK: - 結果

    func testCutIsWhatWasLoweredPlusWhatWasStopped() throws {
        let start = try XCTUnwrap(base(sampleRows, budget: 24000, fixed: sampleFixed))
        XCTAssertEqual(start.categories.map(\.usual), [8200, 4600])

        let untouched = WhatIf.result(start, WhatIfChoice())
        XCTAssertEqual(untouched.cut, 0)
        XCTAssertEqual(untouched.yearly, 0)
        XCTAssertFalse(untouched.canSave)

        var choice = sampleChoice(start)
        XCTAssertEqual(choice.amount(of: start.categories[0]), 6700)
        XCTAssertEqual(choice.amount(of: start.categories[1]), 3600)
        let result = WhatIf.result(start, choice)
        XCTAssertEqual(result.cut, 3700)
        XCTAssertEqual(result.yearly, 44400)
        XCTAssertEqual(WhatIfText.yearly(result), "一年 NT$44,400")
        XCTAssertNil(result.savings, "沒在存錢就沒有那一句")

        // 固定支出再打開，就不算少花。
        let gym = try XCTUnwrap(start.fixed.first { $0.title == "健身房" })
        XCTAssertFalse(choice.isPaying(gym))
        choice.setPaying(true, gym)
        XCTAssertEqual(WhatIf.result(start, choice).cut, 2500)
    }

    func testNewBudgetWithABudget() throws {
        let start = try XCTUnwrap(base(sampleRows, budget: 24000, fixed: sampleFixed))
        let result = WhatIf.result(start, sampleChoice(start))
        XCTAssertTrue(result.hadBudget)
        XCTAssertEqual(result.newBudget, 20300)
        XCTAssertTrue(result.canSave)
        XCTAssertEqual(WhatIfText.saveButton(result), "把每月預算改成 NT$20,300")
        XCTAssertEqual(WhatIfText.saved(result.newBudget), "每月預算改成 NT$20,300")
        XCTAssertEqual(WhatIfText.saveButton(WhatIf.result(start, WhatIfChoice())), "存成每月預算")
    }

    func testNewBudgetWithoutABudget() throws {
        let start = try XCTUnwrap(base(sampleRows, fixed: sampleFixed))
        let result = WhatIf.result(start, sampleChoice(start))
        XCTAssertFalse(result.hadBudget)
        XCTAssertEqual(result.newBudget, 8200 + 4600 + 1200 + 1500 - 3700, "平常花的加每月固定支出，再減掉少花的")
        XCTAssertEqual(WhatIfText.saveButton(result), "存成每月預算 NT$11,800")
        XCTAssertEqual(WhatIfText.saveButton(WhatIf.result(start, WhatIfChoice())), "存成每月預算")
    }

    func testBudgetNeverGoesBelowZeroAndZeroCannotBeSaved() throws {
        let start = try XCTUnwrap(base(sampleRows, budget: 3000, fixed: sampleFixed))
        let result = WhatIf.result(start, sampleChoice(start))
        XCTAssertEqual(result.cut, 3700)
        XCTAssertEqual(result.newBudget, 0)
        XCTAssertFalse(result.canSave, "存 0 等於不訂預算")
        XCTAssertEqual(WhatIfText.saveButton(result), "存成每月預算")
    }

    // MARK: - 存錢那一句

    func testSavingsSentenceWhenItGetsThereSooner() {
        let sooner = WhatIf.savings(remaining: 25000, keep: 5000, cut: 3700)
        XCTAssertEqual(sooner, .sooner(now: 5, after: 3))
        XCTAssertEqual(sooner.map(WhatIfText.savings), "存錢照現在要 5 個月，這樣 3 個月就到。")
        XCTAssertNil(WhatIf.savings(remaining: 25000, keep: 5000, cut: 100), "一樣是 5 個月就不說")
    }

    func testSavingsSentenceWhenNothingIsKeptNow() {
        let reachable = WhatIf.savings(remaining: 25000, keep: 0, cut: 3700)
        XCTAssertEqual(reachable, .reachable(months: 7))
        XCTAssertEqual(reachable.map(WhatIfText.savings), "存錢這樣 7 個月就到。")
        XCTAssertEqual(WhatIf.savings(remaining: 25000, keep: -8000, cut: 5000), .reachable(months: 5))
    }

    func testNoSavingsSentenceWithoutAGoalOrACut() {
        XCTAssertNil(WhatIf.savings(remaining: nil, keep: 5000, cut: 3700))
        XCTAssertNil(WhatIf.savings(remaining: 0, keep: 5000, cut: 3700))
        XCTAssertNil(WhatIf.savings(remaining: 25000, keep: 5000, cut: 0))
    }

    func testSavingsComesFromTheGoalAndTheSameMonths() throws {
        let rows = [tx(42000, "2026-10-05", "薪水"), tx(37000, "2026-10-10")]
        let going = SavingsProgress(target: 30000, endsOn: "2027-01-31", saved: 5000, hasIncome: true)
        let start = try XCTUnwrap(base(rows, savings: going))
        XCTAssertEqual(start.monthlyKeep, 5000)
        XCTAssertEqual(start.savingsRemaining, 25000)
        var choice = WhatIfChoice()
        XCTAssertNil(WhatIf.result(start, choice).savings, "還沒少花")
        for _ in 0..<8 { choice.lower(start.categories[0]) }
        XCTAssertEqual(WhatIf.result(start, choice).cut, 4000)
        XCTAssertEqual(WhatIf.result(start, choice).savings, .sooner(now: 5, after: 3))

        let reached = SavingsProgress(target: 3000, endsOn: "2027-01-31", saved: 3000, hasIncome: true)
        XCTAssertNil(base(rows, savings: reached)?.savingsRemaining, "存到了")
        let over = SavingsProgress(target: 30000, endsOn: "2026-11-01", saved: 5000, hasIncome: true)
        XCTAssertNil(base(rows, savings: over)?.savingsRemaining, "那天過了")
        // 還沒記收入：存下來的是 0，還差整筆。
        let noIncome = SavingsProgress(target: 30000, endsOn: "2027-01-31", saved: 0, hasIncome: false)
        XCTAssertEqual(base([tx(9000, "2026-10-10")], savings: noIncome)?.savingsRemaining, 30000)
    }

    // MARK: - 句子

    func testWordsOnTheScreen() throws {
        let start = try XCTUnwrap(base(sampleRows, budget: 24000, fixed: sampleFixed))
        XCTAssertEqual(WhatIfText.categoriesTitle, "平常每月花多少，按一下是 500")
        XCTAssertEqual(WhatIfText.usual(start.categories[0]), "平常 8,200")
        XCTAssertEqual(WhatIfText.lowerSpoken(start.categories[0]), "飲食少 500")
        XCTAssertEqual(WhatIfText.raiseSpoken(start.categories[0]), "飲食多 500")
    }

    func testNoForbiddenWords() throws {
        var lines = [
            WhatIfText.categoriesTitle, WhatIfText.saved(20300),
            WhatIfText.savings(.sooner(now: 5, after: 3)), WhatIfText.savings(.reachable(months: 7)),
        ]
        for budget in [24000, nil] {
            let start = try XCTUnwrap(base(sampleRows, budget: budget, fixed: sampleFixed))
            lines += start.categories.flatMap {
                [WhatIfText.usual($0), WhatIfText.lowerSpoken($0), WhatIfText.raiseSpoken($0)]
            }
            lines += start.fixed.map(WhatIfText.fixedAmount)
            for choice in [WhatIfChoice(), sampleChoice(start)] {
                let result = WhatIf.result(start, choice)
                lines += [WhatIfText.yearly(result), WhatIfText.saveButton(result)]
            }
        }
        for line in Set(lines) {
            for word in AnalysisText.forbidden {
                XCTAssertFalse(line.contains(word), "「\(line)」裡有禁用字「\(word)」")
            }
        }
    }
}
