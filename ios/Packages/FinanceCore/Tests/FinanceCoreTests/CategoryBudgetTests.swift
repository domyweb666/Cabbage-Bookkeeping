import XCTest
@testable import FinanceCore

// 分類預算（多米 2026-12-15）：舊資料讀得進來、總預算優先、只訂分類時加總、改成 0、月份生效、
// 每類花了多少與剩多少、排序，還有明細頁超出時的字。

private let days = Days.taipei
private let epoch = Date(timeIntervalSince1970: 0)

private func tx(_ amount: Int, _ day: String, _ category: String = "飲食", oneOff: Bool = false) -> Txn {
    let c = Categories.named(category)
    return Txn(
        fields: TxnFields(type: c.kind, amount: amount, occurredOn: day, categoryId: c.id, isOneOff: oneOff),
        createdAt: epoch, timeZone: "Asia/Taipei"
    )
}

/// 整個月的總預算。at 越大越新。
private func total(_ amount: Int, from month: String = "2026-11-01", at seconds: TimeInterval = 0) -> Budget {
    Budget(month: month, amount: amount, createdAt: Date(timeIntervalSince1970: seconds))
}

/// 某一類的預算。
private func part(
    _ category: String, _ amount: Int, from month: String = "2026-11-01", at seconds: TimeInterval = 0
) -> Budget {
    Budget(
        month: month, amount: amount, createdAt: Date(timeIntervalSince1970: seconds),
        categoryId: Categories.named(category).id
    )
}

private func report(
    _ rows: [Txn], month: String = "2026-11", today: String = "2026-11-25", budgets: [Budget],
    book: CategoryBook = CategoryBook()
) -> MonthReport {
    Analysis.report(month: month + "-01", today: today, transactions: rows, budgets: budgets, book: book, days: days)
}

private func id(_ name: String) -> UUID { Categories.named(name).id }

final class CategoryBudgetTests: XCTestCase {
    // MARK: - 資料

    func testOldBudgetsReadAsTheMonthTotal() throws {
        // 以前存的沒有 categoryId 這一欄。
        var json = try XCTUnwrap(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(total(20000))) as? [String: Any]
        )
        json["categoryId"] = nil
        XCTAssertNil(json["categoryId"])
        let old = try JSONDecoder().decode(Budget.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertNil(old.categoryId)
        XCTAssertEqual(Budget.amount(for: "2026-11-01", in: [old]), 20000)

        let food = part("飲食", 6000)
        let back = try JSONDecoder().decode(Budget.self, from: JSONEncoder().encode(food))
        XCTAssertEqual(back, food)
        XCTAssertEqual(back.categoryId, id("飲食"))
    }

    func testMonthTotalIgnoresCategoryBudgets() {
        let budgets = [total(20000, at: 1), part("飲食", 6000, at: 2), part("交通", 0, at: 3)]
        XCTAssertEqual(Budget.amount(for: "2026-11-01", in: budgets), 20000, "後來訂的分類預算不會蓋掉總預算")
        XCTAssertNil(Budget.amount(for: "2026-11-01", in: [part("飲食", 6000)]), "只訂分類時，自己訂的總預算是空的")
    }

    func testCategoryAmountsTakeTheNewestOfEachCategory() {
        let budgets = [
            part("飲食", 6000, at: 1), part("飲食", 7000, at: 2), part("交通", 3000, at: 1), total(20000, at: 5),
        ]
        XCTAssertEqual(
            Budget.categoryAmounts(for: "2026-11-01", in: budgets), [id("飲食"): 7000, id("交通"): 3000]
        )
        XCTAssertEqual(Budget.categoryAmounts(for: "2026-11-01", in: budgets.reversed()), [id("飲食"): 7000, id("交通"): 3000])
        XCTAssertTrue(Budget.categoryAmounts(for: "2026-11-01", in: [total(20000)]).isEmpty)
    }

    func testCategorySetToZeroIsNoBudget() {
        let budgets = [part("飲食", 6000, at: 1), part("交通", 3000, at: 1), part("飲食", 0, at: 2)]
        XCTAssertEqual(Budget.categoryAmounts(for: "2026-11-01", in: budgets), [id("交通"): 3000])
        XCTAssertEqual(Budget.monthAmount(for: "2026-11-01", in: budgets), 3000)
        let none = budgets + [part("交通", 0, at: 3)]
        XCTAssertNil(Budget.monthAmount(for: "2026-11-01", in: none), "每一類都改成 0，就是沒訂")
    }

    func testOldMonthsKeepTheAmountOfThatTime() {
        let budgets = [
            part("飲食", 5000, from: "2026-09-01", at: 1),
            part("飲食", 6000, from: "2026-11-01", at: 2),
            part("交通", 3000, from: "2026-11-01", at: 2),
        ]
        XCTAssertTrue(Budget.categoryAmounts(for: "2026-08-01", in: budgets).isEmpty, "訂之前的月份沒有")
        XCTAssertEqual(Budget.categoryAmounts(for: "2026-10-01", in: budgets), [id("飲食"): 5000])
        XCTAssertEqual(Budget.categoryAmounts(for: "2026-11-01", in: budgets), [id("飲食"): 6000, id("交通"): 3000])
        XCTAssertEqual(Budget.categoryAmounts(for: "2026-12-01", in: budgets), [id("飲食"): 6000, id("交通"): 3000])
        XCTAssertEqual(Budget.monthAmount(for: "2026-10-01", in: budgets), 5000)
    }

    // MARK: - 整個月的預算

    func testTotalBudgetWinsOverTheSum() {
        let budgets = [total(20000), part("飲食", 6000), part("交通", 3000)]
        XCTAssertEqual(Budget.monthAmount(for: "2026-11-01", in: budgets), 20000)
        XCTAssertEqual(report([tx(5000, "2026-11-02")], budgets: budgets).budget?.budget, 20000)
    }

    func testOnlyCategoryBudgetsAddUp() {
        let budgets = [part("飲食", 6000), part("交通", 3000)]
        XCTAssertEqual(Budget.monthAmount(for: "2026-11-01", in: budgets), 9000)
        // 沒訂預算的那一類花的錢也算在整個月裡。
        let rows = [tx(5000, "2026-11-02"), tx(1000, "2026-11-03", "交通"), tx(500, "2026-11-04", "購物")]
        let status = report(rows, budgets: budgets).budget
        XCTAssertEqual(status?.budget, 9000)
        XCTAssertEqual(status?.spent, 6500)
        XCTAssertEqual(status?.left, 2500)
        XCTAssertNil(report(rows, budgets: []).budget)
    }

    func testClearingTheTotalFallsBackToTheSum() {
        let budgets = [total(20000, at: 1), part("飲食", 6000, at: 1), total(0, at: 2)]
        XCTAssertEqual(Budget.monthAmount(for: "2026-11-01", in: budgets), 6000)
    }

    func testHomeAndWidgetUseTheSameBudget() throws {
        let budgets = [part("飲食", 6000), part("交通", 3000)]
        let rows = [tx(5000, "2026-11-02"), tx(1000, "2026-11-03", "交通")]
        let home = Analysis.homeFigures(today: "2026-11-25", transactions: rows, budgets: budgets, fixed: [], days: days)
        XCTAssertEqual(home.budget, report(rows, budgets: budgets).budget)
        XCTAssertEqual(home.label, "還能花")
        XCTAssertEqual(home.amount, 3000)
        XCTAssertFalse(home.isOver)

        // 小工具的快照存下來再讀回來，分類預算還在，數字一樣。
        let snapshot = WidgetSnapshot(today: "2026-11-25", transactions: rows, budgets: budgets, fixed: [])
        let back = try JSONDecoder().decode(WidgetSnapshot.self, from: JSONEncoder().encode(snapshot))
        XCTAssertEqual(back.figures(today: "2026-11-25", days: days), home)
    }

    // MARK: - 每一類用到哪裡

    func testEachCategoryMatchesTheReport() {
        let budgets = [part("飲食", 6000), part("交通", 3000), part("購物", 2000)]
        let rows = [
            tx(4000, "2026-11-02"), tx(2670, "2026-11-10"), tx(500, "2026-11-03", "交通"),
            tx(900, "2026-11-05", "交通", oneOff: true), tx(300, "2026-10-30", "購物"), tx(800, "2026-11-06", "日用"),
        ]
        let r = report(rows, budgets: budgets)
        let byName = Dictionary(uniqueKeysWithValues: r.categoryBudgets.map { ($0.category.name, $0) })
        XCTAssertEqual(Set(byName.keys), ["飲食", "交通", "購物"], "沒訂預算的日用不列")
        XCTAssertEqual(byName["飲食"]?.spent, 6670)
        XCTAssertEqual(byName["飲食"]?.left, -670)
        XCTAssertEqual(byName["飲食"]?.isOver, true)
        XCTAssertEqual(byName["交通"]?.spent, 1400, "一次性的也算，跟分類金額一樣")
        XCTAssertEqual(byName["交通"]?.left, 1600)
        XCTAssertEqual(byName["購物"]?.spent, 0, "上個月的不算")
        XCTAssertEqual(byName["購物"]?.left, 2000)
        for item in r.categoryBudgets {
            XCTAssertEqual(item.spent, r.categories.first { $0.id == item.id }?.total ?? 0)
        }
        XCTAssertTrue(report(rows, budgets: [total(20000)]).categoryBudgets.isEmpty)
    }

    func testUnknownCategoryCountsTowardOther() {
        // 找不到分類的紀錄算在「其他」，「其他」的預算也要扣到它。
        let lost = Txn(
            fields: TxnFields(type: .expense, amount: 700, occurredOn: "2026-11-08", categoryId: UUID()),
            createdAt: epoch, timeZone: "Asia/Taipei"
        )
        let r = report([lost, tx(300, "2026-11-09", "其他")], budgets: [part("其他", 1500)])
        XCTAssertEqual(r.categoryBudgets.map(\.spent), [1000])
        XCTAssertEqual(r.categoryBudgets.map(\.left), [500])
    }

    func testCustomCategoryAndIncomeCategory() {
        var book = CategoryBook()
        let coffee = UUID()
        XCTAssertTrue(book.add("手搖", icon: "cup.and.saucer.fill", kind: .expense, id: coffee, at: epoch))
        let row = Txn(
            fields: TxnFields(type: .expense, amount: 450, occurredOn: "2026-11-08", categoryId: coffee),
            createdAt: epoch, timeZone: "Asia/Taipei"
        )
        let budgets = [
            Budget(month: "2026-11-01", amount: 1000, createdAt: epoch, categoryId: coffee),
            // 收入分類不能訂預算，就算資料裡有也不列。
            Budget(month: "2026-11-01", amount: 9999, createdAt: epoch, categoryId: id("薪水")),
        ]
        let r = report([row], budgets: budgets, book: book)
        XCTAssertEqual(r.categoryBudgets.map(\.category.name), ["手搖"])
        XCTAssertEqual(r.categoryBudgets.first?.left, 550)
    }

    func testPastMonthUsesItsOwnBudgetAndSpending() {
        let budgets = [part("飲食", 5000, from: "2026-10-01", at: 1), part("飲食", 6000, from: "2026-11-01", at: 2)]
        let rows = [tx(4200, "2026-10-05"), tx(100, "2026-11-05")]
        let october = report(rows, month: "2026-10", budgets: budgets)
        XCTAssertFalse(october.isCurrent)
        XCTAssertEqual(october.categoryBudgets.map(\.budget), [5000])
        XCTAssertEqual(october.categoryBudgets.map(\.spent), [4200])
        XCTAssertEqual(report(rows, budgets: budgets).categoryBudgets.map(\.budget), [6000])
    }

    func testOrderPutsTheMostOverFirstThenTheLeastLeft() {
        let budgets = [
            part("飲食", 6000), part("交通", 6000), part("居住", 9000), part("購物", 2000), part("日用", 1000),
        ]
        let rows = [
            tx(6670, "2026-11-02"),          // 超過 670
            tx(5450, "2026-11-03", "交通"),   // 剩 550，不到一成
            tx(9000, "2026-11-01", "居住"),   // 剛好用完，剩 0
            tx(800, "2026-11-12", "購物"),    // 剩 1,200，六成
            tx(2500, "2026-11-07", "日用"),   // 超過 1,500
        ]
        let r = report(rows, budgets: budgets)
        XCTAssertEqual(r.categoryBudgets.map(\.category.name), ["日用", "飲食", "居住", "交通", "購物"])
    }

    func testByCategoryDemo() {
        let today = "2026-11-25"
        let demo = DemoData.byCategory
        let r = report(demo.transactions(today: today, days: days), budgets: demo.budgets(today: today, days: days))
        XCTAssertEqual(r.categoryBudgets.map(\.category.name), ["飲食", "居住", "交通", "購物"])
        XCTAssertEqual(r.categoryBudgets.map(\.left), [-670, 0, 550, 1200])
        XCTAssertEqual(r.budget?.budget, 23000, "沒訂總預算，四類加起來")
        XCTAssertEqual(r.budget?.left, -90)

        let over = DemoData.over
        let o = report(over.transactions(today: today, days: days), budgets: over.budgets(today: today, days: days))
        XCTAssertEqual(o.budget?.left, -3090)
        XCTAssertTrue(o.categoryBudgets.isEmpty)
    }

    // MARK: - 預算視窗上填的字

    func testDraftReadsBlankAsNoBudget() {
        XCTAssertEqual(BudgetDraft.amount(of: ""), 0)
        XCTAssertEqual(BudgetDraft.amount(of: "  "), 0)
        XCTAssertEqual(BudgetDraft.amount(of: "0"), 0)
        XCTAssertEqual(BudgetDraft.amount(of: "6000"), 6000)
        XCTAssertEqual(BudgetDraft.amount(of: "6,000"), 6000)
        XCTAssertNil(BudgetDraft.amount(of: "六千"))
        XCTAssertNil(BudgetDraft.amount(of: "-5"))
    }

    func testDraftSumAndShortfall() {
        var draft = BudgetDraft(total: nil, categories: [id("飲食"): 6000])
        XCTAssertEqual(draft.total, "")
        XCTAssertEqual(draft.text(of: id("飲食")), "6000")
        draft.set("12000", for: id("居住"))
        draft.set("4000", for: id("交通"))
        XCTAssertEqual(draft.categorySum, 22000)
        XCTAssertEqual(draft.totalAmount, 0)
        XCTAssertNil(draft.shortfall, "整個月沒填就不提醒")
        draft.total = "20000"
        XCTAssertEqual(draft.shortfall, 2000)
        draft.total = "22000"
        XCTAssertNil(draft.shortfall)
        XCTAssertTrue(draft.isValid)

        // 填了又刪掉，跟沒碰過一樣。
        draft.set("", for: id("交通"))
        XCTAssertEqual(draft.categoryAmounts, [id("飲食"): 6000, id("居住"): 12000])
        var same = BudgetDraft(total: 22000, categories: [id("飲食"): 6000, id("居住"): 12000])
        XCTAssertEqual(draft, same)

        same.set("abc", for: id("交通"))
        XCTAssertFalse(same.isValid)
        same.set("", for: id("交通"))
        same.total = "x"
        XCTAssertFalse(same.isValid)
    }

    // MARK: - 句子

    func testHomeSaysHowMuchIsOver() {
        // 多米截圖上的數字：本月支出 38,259、預算 20,000。
        let status = report([tx(38259, "2026-11-02")], budgets: [total(20000)]).budget
        XCTAssertNotNil(status)
        XCTAssertEqual(status.map(AnalysisText.homeBudgetLabel), "超過")
        XCTAssertEqual(status.map(AnalysisText.homeBudgetAmount), 18259)
        XCTAssertEqual(status.map(AnalysisText.homeBudget), "超過 NT$18,259")
        XCTAssertEqual(status.map(AnalysisText.homeBudgetTotal), "預算 NT$20,000")
        XCTAssertEqual(status?.used, 38259)

        let fine = report([tx(15800, "2026-11-02")], budgets: [total(20000)]).budget
        XCTAssertEqual(fine.map(AnalysisText.homeBudget), "還能花 NT$4,200")
        let exact = report([tx(20000, "2026-11-02")], budgets: [total(20000)]).budget
        XCTAssertEqual(exact.map(AnalysisText.homeBudget), "還能花 NT$0", "剛好用完不算超出")
    }

    func testCategorySentences() {
        let food = Categories.named("飲食")
        let over = CategoryBudgetStatus(category: food, budget: 6000, spent: 6670)
        let fine = CategoryBudgetStatus(category: food, budget: 6000, spent: 4000)
        XCTAssertEqual(AnalysisText.categoryBudgetLeft(over), "超過 NT$670")
        XCTAssertEqual(AnalysisText.categoryBudgetLeft(fine), "還剩 NT$2,000")
        XCTAssertEqual(AnalysisText.categoryBudgetDetail(over), "花了 NT$6,670／預算 NT$6,000")
        XCTAssertEqual(AnalysisText.categoryBudgetSpoken(over), "飲食，超過 NT$670，花了 NT$6,670，預算 NT$6,000")
        XCTAssertEqual(AnalysisText.budgetSpent(6670), "這個月花了 NT$6,670")
        XCTAssertEqual(AnalysisText.budgetSpent(0), "這個月還沒花")
        XCTAssertEqual(AnalysisText.budgetFromCategories(18000), "沒寫的話，就用每一類加起來的 NT$18,000。")
        XCTAssertEqual(
            AnalysisText.budgetBelowCategories(sum: 22000, over: 2000), "每一類加起來 NT$22,000，比整個月多 NT$2,000。"
        )

        let lines = [
            AnalysisText.categoryBudgetLeft(over), AnalysisText.categoryBudgetLeft(fine),
            AnalysisText.categoryBudgetDetail(over), AnalysisText.categoryBudgetSpoken(fine),
            AnalysisText.budgetSpent(1), AnalysisText.budgetSpent(0), AnalysisText.budgetFromCategories(1),
            AnalysisText.budgetBelowCategories(sum: 2, over: 1),
            AnalysisText.homeBudgetLabel(BudgetStatus(budget: 1, spent: 2, pending: 0, yearlyShare: 0, yearlyPaid: 0, daysLeft: 1)),
        ]
        for line in lines {
            for word in AnalysisText.forbidden {
                XCTAssertFalse(line.contains(word), "「\(line)」裡有禁用字「\(word)」")
            }
        }
    }
}
