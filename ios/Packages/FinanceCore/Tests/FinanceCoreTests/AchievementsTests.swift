import XCTest
@testable import FinanceCore

private let days = Days.taipei
private let epoch = Date(timeIntervalSince1970: 0)

private func row(_ day: String, _ amount: Int = 100, category: String = "飲食", note: String = "") -> Txn {
    let c = Categories.named(category)
    return Txn(
        fields: TxnFields(type: c.kind, amount: amount, occurredOn: day, categoryId: c.id, note: note),
        createdAt: epoch, timeZone: "Asia/Taipei"
    )
}

/// 成就（多米 2026-12-10）。
final class AchievementsTests: XCTestCase {
    private func achievements(_ rows: [Txn], budgets: [Budget] = [], today: String = "2026-12-10") -> [String: Achievement] {
        let items = BaicaiAchievements.all(transactions: rows, budgets: budgets, today: today, days: days)
        return Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })
    }

    func testNothingUnlockedWithoutRecords() {
        XCTAssertEqual(AchievementProgress.unlockedCount(Array(achievements([]).values)), 0)
    }

    func testFirstRecordUnlocksFirst() throws {
        let items = achievements([row("2026-12-10")])
        XCTAssertTrue(try XCTUnwrap(items["first"]).isUnlocked)
        XCTAssertFalse(try XCTUnwrap(items["streak3"]).isUnlocked)
    }

    /// 連續幾天算最長的那一段；同一天記幾筆都算一天，中間斷一天就重算。
    func testLongestStreak() {
        let occurred = ["2026-12-01", "2026-12-01", "2026-12-02", "2026-12-03", "2026-12-05", "2026-12-06"]
        XCTAssertEqual(BaicaiAchievements.longestStreak(of: occurred, days: days), 3)
        XCTAssertEqual(BaicaiAchievements.longestStreak(of: [], days: days), 0)
        XCTAssertEqual(BaicaiAchievements.longestStreak(of: ["2026-11-30", "2026-12-01"], days: days), 2, "跨月照算")
    }

    func testStreakAchievementProgress() throws {
        let week = (1...7).map { row(String(format: "2026-12-%02d", $0)) }
        let items = achievements(week)
        XCTAssertTrue(try XCTUnwrap(items["streak7"]).isUnlocked)
        let month = try XCTUnwrap(items["streak30"])
        XCTAssertFalse(month.isUnlocked)
        XCTAssertEqual(month.progress, 7)
    }

    /// 刪掉的不算。
    func testDeletedRecordsDoNotCount() {
        var gone = row("2026-12-10")
        gone.deletedAt = epoch
        XCTAssertFalse(achievements([gone])["first"]?.isUnlocked ?? true)
    }

    /// 過完的月份沒超過預算才算；這個月還沒過完不算；超過的不算。
    func testMonthWithinBudget() {
        let budgets = [Budget(month: "2026-10-01", amount: 1000, createdAt: epoch)]
        let rows = [row("2026-10-05", 800), row("2026-11-05", 1500), row("2026-12-05", 100)]
        XCTAssertEqual(
            BaicaiAchievements.monthsWithinBudget(transactions: rows, budgets: budgets, today: "2026-12-10", days: days), 1
        )
        XCTAssertTrue(achievements(rows, budgets: budgets)["withinBudget"]?.isUnlocked ?? false)
        XCTAssertTrue(achievements(rows, budgets: budgets)["budget"]?.isUnlocked ?? false)
    }

    func testNewlyUnlockedSkipsSeen() {
        let items = BaicaiAchievements.all(
            transactions: [row("2026-12-10", category: "薪水")], budgets: [], today: "2026-12-10", days: days
        )
        let fresh = AchievementProgress.newlyUnlocked(items, seen: ["first"])
        XCTAssertEqual(fresh.map(\.id), ["income"])
    }

    /// 成就的字跟分析頁一樣，不用禁用字（像「達成」「！」）。
    func testAchievementTextAvoidsForbiddenWords() {
        let items = BaicaiAchievements.all(transactions: [], budgets: [], today: "2026-12-10", days: days)
        for line in items.flatMap({ [$0.title, $0.detail] }) {
            for word in AnalysisText.forbidden {
                XCTAssertFalse(line.contains(word), "「\(line)」裡有禁用字「\(word)」")
            }
        }
    }
}
