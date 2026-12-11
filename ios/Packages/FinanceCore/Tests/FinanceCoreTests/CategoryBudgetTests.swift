import XCTest
@testable import FinanceCore

private let days = Days.taipei
private let epoch = Date(timeIntervalSince1970: 0)

private func spend(_ amount: Int, _ day: String, _ category: String) -> Txn {
    let c = Categories.named(category)
    return Txn(
        fields: TxnFields(type: c.kind, amount: amount, occurredOn: day, categoryId: c.id),
        createdAt: epoch, timeZone: "Asia/Taipei"
    )
}

/// 當月分類預算（多米 2026-12-10）。
final class CategoryBudgetTests: XCTestCase {
    private let food = Categories.named("飲食")
    private let traffic = Categories.named("交通")

    /// 分類預算不會被當成整本帳的每月預算，反過來也一樣。
    func testCategoryBudgetsDoNotMixWithMonthlyBudget() {
        let budgets = [
            Budget(month: "2026-12-01", amount: 20000, createdAt: epoch),
            Budget(month: "2026-12-01", amount: 5000, createdAt: epoch.addingTimeInterval(10), categoryId: food.id),
        ]
        XCTAssertEqual(Budget.amount(for: "2026-12-01", in: budgets), 20000)
        XCTAssertEqual(Budget.amount(for: "2026-12-01", category: food.id, in: budgets), 5000)
        XCTAssertNil(Budget.amount(for: "2026-12-01", category: traffic.id, in: budgets))
    }

    /// 跟每月預算一樣：從訂的那個月起有效，後面改的蓋過前面的，訂 0 就是不訂了。
    func testCategoryBudgetCarriesForwardUntilChanged() {
        let budgets = [
            Budget(month: "2026-11-01", amount: 4000, createdAt: epoch, categoryId: food.id),
            Budget(month: "2027-01-01", amount: 0, createdAt: epoch.addingTimeInterval(10), categoryId: food.id),
        ]
        XCTAssertNil(Budget.amount(for: "2026-10-01", category: food.id, in: budgets), "訂之前的月份沒有")
        XCTAssertEqual(Budget.amount(for: "2026-12-01", category: food.id, in: budgets), 4000, "下個月還在")
        XCTAssertNil(Budget.amount(for: "2027-01-01", category: food.id, in: budgets), "訂 0 就不訂了")
    }

    /// 每一類這個月花了多少、還剩多少；別的月份和收入不算。
    func testLinesAddUpThisMonthOnly() throws {
        let budgets = [
            Budget(month: "2026-12-01", amount: 3000, createdAt: epoch, categoryId: food.id),
            Budget(month: "2026-12-01", amount: 1000, createdAt: epoch, categoryId: traffic.id),
        ]
        let rows = [
            spend(1200, "2026-12-02", "飲食"),
            spend(900, "2026-12-09", "飲食"),
            spend(800, "2026-11-30", "飲食"),
            spend(1500, "2026-12-03", "交通"),
            spend(50000, "2026-12-05", "薪水"),
        ]
        let lines = CategoryBudgets.lines(
            month: "2026-12-10", transactions: rows, budgets: budgets, book: CategoryBook(), days: days
        )
        XCTAssertEqual(lines.map(\.category.name), ["飲食", "交通"], "照分類順序")
        let eat = try XCTUnwrap(lines.first)
        XCTAssertEqual(eat.spent, 2100)
        XCTAssertEqual(eat.left, 900)
        XCTAssertFalse(eat.isOver)
        let ride = try XCTUnwrap(lines.last)
        XCTAssertEqual(ride.left, -500)
        XCTAssertTrue(ride.isOver)
        XCTAssertEqual(ride.fraction, 1, "超過也只畫滿")
    }

    /// 舊的預算 JSON 沒有 categoryId，讀得開，而且是整本帳的預算。
    func testOldBudgetJSONHasNoCategory() throws {
        var json = try XCTUnwrap(
            JSONSerialization.jsonObject(
                with: JSONEncoder().encode(Budget(month: "2026-11-01", amount: 1, createdAt: epoch))
            ) as? [String: Any]
        )
        json["categoryId"] = nil
        let old = try JSONDecoder().decode(Budget.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertNil(old.categoryId)
        XCTAssertEqual(Budget.amount(for: "2026-11-01", in: [old]), 1)
    }
}
