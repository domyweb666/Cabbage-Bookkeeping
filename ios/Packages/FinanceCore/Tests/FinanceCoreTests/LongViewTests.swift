import XCTest
@testable import FinanceCore

// 長期趨勢（最近三個月比前三個月）和年度回顧：.analytics/10 的 M15 到 M17。

private let days = Days.taipei
/// 平常測試的今天：2026 年剛過完。
private let newYear = "2027-01-05"

private func spend(
    _ amount: Int, _ day: String, _ category: String = "飲食", oneOff: Bool = false, deleted: Bool = false
) -> Txn {
    row(amount, day, Categories.named(category).id, type: Categories.named(category).kind, oneOff: oneOff, deleted: deleted)
}

private func row(
    _ amount: Int, _ day: String, _ categoryId: UUID, type: TxType = .expense, oneOff: Bool = false, deleted: Bool = false
) -> Txn {
    var row = Txn(
        fields: TxnFields(type: type, amount: amount, occurredOn: day, categoryId: categoryId, isOneOff: oneOff),
        createdAt: Date(timeIntervalSince1970: 0), timeZone: "Asia/Taipei"
    )
    if deleted { row.deletedAt = Date(timeIntervalSince1970: 1) }
    return row
}

/// 2026 年 7 到 12 月，一個月一筆。
private func half(_ amounts: [Int], _ category: String = "飲食") -> [Txn] {
    amounts.enumerated().map { spend($0.element, String(format: "2026-%02d-10", 7 + $0.offset), category) }
}

private func status(_ rows: [Txn], today: String = newYear, book: CategoryBook = CategoryBook()) -> TrendStatus {
    LongView.trend(today: today, transactions: rows, book: book, days: days)
}

private func trend(
    _ rows: [Txn], today: String = newYear, book: CategoryBook = CategoryBook(),
    file: StaticString = #filePath, line: UInt = #line
) throws -> TrendReport {
    guard case .ready(let report) = status(rows, today: today, book: book) else {
        XCTFail("資料應該夠", file: file, line: line)
        throw XCTSkip("資料不夠")
    }
    return report
}

private func review(
    _ rows: [Txn], year: Int = 2026, today: String = newYear, book: CategoryBook = CategoryBook()
) -> YearReview {
    LongView.review(year: year, today: today, transactions: rows, book: book, days: days)
}

private func years(_ rows: [Txn], today: String = newYear) -> [Int] {
    LongView.reviewYears(today: today, transactions: rows, days: days)
}

final class LongTrendTests: XCTestCase {
    // MARK: - 夠不夠資料

    func testNeedsSixFinishedMonths() {
        XCTAssertEqual(status([]), .notEnough(monthsNeeded: 6))
        XCTAssertEqual(status([spend(100, "2027-01-02")]), .notEnough(monthsNeeded: 6), "這個月還沒過完，不算")
        XCTAssertEqual(status([spend(100, "2026-12-31")]), .notEnough(monthsNeeded: 5))
        XCTAssertEqual(status([spend(100, "2026-08-01")]), .notEnough(monthsNeeded: 1))
        XCTAssertEqual(
            status([spend(100, "2026-07-01", deleted: true), spend(100, "2026-08-01")]), .notEnough(monthsNeeded: 1),
            "刪掉的那筆不算開始記"
        )
        XCTAssertEqual(LongViewText.trendNeeds(2), "再記滿 2 個月就能比。")
    }

    func testMonthsWithoutRecordsCountAsZeroAfterTheFirstRecord() throws {
        let report = try trend([spend(100, "2026-07-31"), spend(300, "2026-12-01")])
        XCTAssertEqual(report.months.count, 6)
        XCTAssertEqual(report.months.first, "2026-07-01")
        XCTAssertEqual(report.all.amounts, [100, 0, 0, 0, 0, 300])
        XCTAssertEqual(report.periods, [0..<3, 3..<6], "剛滿六個月，沒有更早的那一段")
    }

    func testThisMonthIsLeftOutAndTwelveMonthsAtMost() throws {
        let old = [spend(9999, "2025-03-10")]
        let report = try trend(old + half([100, 100, 100, 200, 200, 200]) + [spend(5000, "2027-01-03")])
        XCTAssertEqual(report.months.count, 12)
        XCTAssertEqual(report.months.first, "2026-01-01")
        XCTAssertEqual(report.months.last, "2026-12-01")
        XCTAssertEqual(report.all.amounts.reduce(0, +), 900)
        XCTAssertEqual(report.all.difference, 300)
        XCTAssertEqual(report.periods, [0..<6, 6..<9, 9..<12])
    }

    // MARK: - 比出來的結果

    func testOneOffIncomeAndDeletedAreLeftOut() throws {
        let report = try trend(half([100, 100, 100, 100, 100, 100]) + [
            spend(16000, "2026-11-11", "購物", oneOff: true), spend(42000, "2026-12-05", "薪水"),
            spend(800, "2026-12-06", deleted: true),
        ])
        XCTAssertEqual(report.all.difference, 0)
        XCTAssertEqual(report.lines.map { $0.category?.name }, ["飲食"])
        XCTAssertEqual(LongViewText.trendHeadline(report), "最近三個月跟前三個月一樣多。")
        XCTAssertNil(LongViewText.trendLead(report))
    }

    func testLeadGoesTheSameWayAsTheTotal() throws {
        // 飲食多 900、娛樂多 600、交通少 1,200，全部多 300：句子講變多裡面差最多的飲食，不講交通。
        let food = half([100, 100, 100, 400, 400, 400])
        let ride = half([401, 401, 401, 1, 1, 1], "交通")
        let fun = half([1, 1, 1, 201, 201, 201], "娛樂")
        let report = try trend(food + ride + fun)
        XCTAssertEqual(report.all.difference, 300)
        XCTAssertEqual(report.lead?.category?.name, "飲食")
        XCTAssertEqual(LongViewText.trendHeadline(report), "最近三個月比前三個月多 NT$300。")
        XCTAssertEqual(LongViewText.trendLead(report), "差最多的是飲食，多 NT$900。")
        XCTAssertEqual(report.lines.map { $0.category?.name }, ["交通", "飲食", "娛樂"])
    }

    func testEverythingWentDown() throws {
        let report = try trend(half([500, 500, 500, 100, 100, 100]) + half([200, 200, 200, 100, 100, 100], "交通"))
        XCTAssertEqual(LongViewText.trendHeadline(report), "最近三個月比前三個月少 NT$1,500。")
        XCTAssertEqual(LongViewText.trendLead(report), "差最多的是飲食，少 NT$1,200。")
        XCTAssertTrue(report.lines.allSatisfy { $0.difference < 0 })
    }

    func testTotalUnchangedButCategoriesMoved() throws {
        let report = try trend(half([300, 300, 300, 100, 100, 100]) + half([100, 100, 100, 300, 300, 300], "交通"))
        XCTAssertEqual(report.all.difference, 0)
        XCTAssertEqual(LongViewText.trendHeadline(report), "最近三個月跟前三個月一樣多。")
        XCTAssertNotNil(report.lead, "總數一樣，還是說得出差最多的一類")
        XCTAssertEqual(report.lead?.id, report.lines.first?.id)
    }

    func testNothingToCompare() throws {
        let report = try trend([spend(100, "2026-03-10"), spend(900, "2026-11-10", oneOff: true)])
        XCTAssertEqual(LongViewText.trendHeadline(report), "這六個月沒有花錢，沒辦法比。")
        XCTAssertNil(LongViewText.trendLead(report))
        XCTAssertEqual(report.lines.map(\.difference), [0])
        XCTAssertEqual(LongViewText.difference(0), "一樣")
    }

    func testTiesKeepTheSameOrder() throws {
        let rows = half([1, 1, 1, 1, 1, 101], "交通") + half([1, 1, 1, 1, 1, 101], "購物")
            + half([5, 5, 5, 5, 5, 105], "娛樂")
        let first = try trend(rows).lines.map(\.id)
        XCTAssertEqual(try trend(rows.reversed()).lines.map(\.id), first)
        XCTAssertEqual(first.first, Categories.named("娛樂").id.uuidString, "差一樣多時花得多的在前")
    }

    // MARK: - 跨年

    func testAcrossTheNewYear() throws {
        let rows = [
            spend(100, "2026-09-10"), spend(100, "2026-10-10"), spend(100, "2026-11-10"),
            spend(200, "2026-12-10"), spend(200, "2027-01-10"), spend(200, "2027-02-10"),
        ]
        let report = try trend(rows, today: "2027-03-01")
        XCTAssertEqual(report.months.last, "2027-02-01")
        XCTAssertEqual(report.all.difference, 300)
        let labels = report.periods.enumerated().map {
            LongViewText.period(Array(report.months[$0.element]), isFirst: $0.offset == 0)
        }
        XCTAssertEqual(labels, ["9 到 11 月", "12 到 2"])
        XCTAssertEqual(LongViewText.period(["2026-06-01"], isFirst: true), "6 月")
        XCTAssertEqual(LongViewText.period([], isFirst: true), "")
    }

    // MARK: - 分類改名、刪掉、找不到

    func testRenamedDeletedAndUnknownCategories() throws {
        var book = CategoryBook()
        let cat = UUID()
        let now = Date(timeIntervalSince1970: 0)
        XCTAssertTrue(book.add("貓咪", icon: "pawprint.fill", kind: .expense, id: cat, at: now))
        XCTAssertTrue(book.delete(cat, at: now))
        XCTAssertTrue(book.edit(Categories.named("飲食").id, name: "吃飯", icon: "fork.knife"))
        let rows = half([1, 1, 1, 301, 1, 1]) + [
            row(200, "2026-12-01", cat), row(50, "2026-12-01", UUID()), row(40, "2026-12-02", UUID()),
        ]
        let report = try trend(rows, book: book)
        XCTAssertEqual(report.lines.map { $0.category?.name }, ["吃飯", "貓咪", "其他"])
        XCTAssertEqual(report.lines.last?.difference, 90, "找不到的都合在「其他」")
        XCTAssertEqual(report.lines.reduce(0) { $0 + $1.difference }, report.all.difference)

        let year = review(rows, book: book)
        XCTAssertEqual(year.lines.map(\.category.name), ["吃飯", "貓咪", "其他"])
        XCTAssertEqual(year.lines.reduce(0) { $0 + $1.total }, year.total)
    }

    // MARK: - 跟設計稿對帳

    func testDesignNumbers() throws {
        let rows = DemoData.wholeYearRows(today: newYear, days: days)
        XCTAssertEqual(rows.count, 655)
        XCTAssertEqual(rows.reduce(0) { $0 + $1.amount }, 388_777)
        let report = try trend(rows)
        XCTAssertEqual(
            report.all.amounts,
            [23014, 31989, 21409, 23569, 25579, 24874, 23064, 27309, 27514, 29824, 25664, 28634]
        )
        XCTAssertEqual(LongViewText.trendHeadline(report), "最近三個月比前三個月多 NT$6,235。")
        XCTAssertEqual(LongViewText.trendLead(report), "差最多的是人情，多 NT$5,400。")
        XCTAssertEqual(report.lines.count, 11)
        XCTAssertEqual(
            report.lines.prefix(4).map { "\($0.category?.name ?? "") \(LongViewText.difference($0.difference))" },
            ["人情 多 NT$5,400", "學習 少 NT$4,500", "購物 多 NT$4,375", "飲食 多 NT$3,905"]
        )
        XCTAssertEqual(report.lines.reduce(0) { $0 + $1.difference }, report.all.difference)
        for month in report.months.indices {
            XCTAssertEqual(report.lines.reduce(0) { $0 + $1.amounts[month] }, report.all.amounts[month])
        }
        XCTAssertEqual(
            LongViewText.trendSpoken(report.lines[0], name: "人情"),
            "人情，多 NT$5,400。最近三個月 NT$5,400，前三個月 NT$0。"
        )
    }
}

final class YearReviewTests: XCTestCase {
    // MARK: - 哪一年有回顧

    func testYearNeedsThreeFinishedMonths() {
        XCTAssertEqual(years([]), [])
        XCTAssertEqual(years([spend(100, "2026-11-01")]), [], "11、12 月，還差一個")
        XCTAssertEqual(years([spend(100, "2026-10-31")]), [2026])
        XCTAssertEqual(years([spend(100, "2026-10-31")], today: "2026-12-31"), [], "12 月還沒過完")
        XCTAssertEqual(years([spend(100, "2024-12-05")], today: "2027-04-01"), [2025, 2026, 2027])
        XCTAssertEqual(years([spend(100, "2028-01-01")]), [], "第一筆在今天之後")
    }

    func testOpensOnTheLastFinishedYear() {
        XCTAssertEqual(LongView.openingYear(in: [2025, 2026, 2027], today: "2027-04-01"), 2026)
        XCTAssertEqual(LongView.openingYear(in: [2027], today: "2027-04-01"), 2027)
        XCTAssertNil(LongView.openingYear(in: [], today: "2027-04-01"))
    }

    func testFirstReviewYear() {
        func first(_ rows: [Txn], _ today: String) -> Int { LongView.firstReviewYear(today: today, transactions: rows) }
        XCTAssertEqual(first([], "2026-10-05"), 2026)
        XCTAssertEqual(first([], "2026-11-05"), 2027, "今年剩不到三個月")
        XCTAssertEqual(first([spend(100, "2026-11-05")], "2027-01-05"), 2027)
        XCTAssertEqual(first([spend(100, "2026-10-05")], "2026-12-05"), 2026)
        XCTAssertEqual(LongViewText.yearNeeds(2027), "2027 年記滿 3 個月就有回顧。")
    }

    // MARK: - 總數和分類

    func testTotalIncludesOneOffAndSkipsIncomeDeletedAndOtherYears() {
        let year = review([
            spend(999, "2025-12-31"), spend(100, "2026-01-01"), spend(5000, "2026-03-01", "購物", oneOff: true),
            spend(300, "2026-12-31", "交通"), spend(42000, "2026-05-05", "薪水"),
            spend(700, "2026-06-01", deleted: true), spend(888, "2027-01-01"),
        ])
        XCTAssertEqual(year.total, 5400)
        XCTAssertEqual(year.lines.map(\.category.name), ["購物", "交通", "飲食"])
        XCTAssertEqual(year.lines.reduce(0) { $0 + $1.total }, year.total)
        XCTAssertFalse(year.isCurrent)
        XCTAssertNil(year.startMonth, "去年就開始記了")
        XCTAssertEqual(LongViewText.yearHeadline(year), "2026 年花了 NT$5,400。")
        XCTAssertEqual(LongViewText.yearTop(year), "最多的是購物，再來是交通。")
    }

    func testMonthsWithoutRecordsAreNamedNotRanked() {
        let year = review([
            spend(300, "2026-08-05"), spend(100, "2026-09-05"), spend(200, "2026-12-05"),
        ])
        XCTAssertEqual(year.startMonth, "2026-08-01")
        XCTAssertEqual(year.missing, ["2026-10-01", "2026-11-01"])
        XCTAssertEqual(year.lowest, MonthSpend(month: "2026-09-01", amount: 100), "沒有紀錄的月份不當成花最少")
        XCTAssertEqual(LongViewText.yearNote(year), "從 8 月開始記。10 月、11 月沒有紀錄。")
        XCTAssertEqual(LongViewText.yearRange(year), "2026 年花最少的是 9 月，NT$100；最多的是 8 月，NT$300。")
    }

    func testTooFewRecordedMonthsHaveNoRange() {
        let year = review([spend(300, "2026-01-05"), spend(100, "2026-09-05")])
        XCTAssertNil(LongViewText.yearRange(year))
        XCTAssertEqual(LongViewText.yearNote(year), "有 10 個月沒有紀錄。")
    }

    func testMonthWithOnlyIncomeIsRankedAsZero() {
        let year = review([spend(300, "2026-10-05"), spend(42000, "2026-11-05", "薪水"), spend(100, "2026-12-05")])
        XCTAssertEqual(year.missing, [])
        XCTAssertEqual(year.lowest, MonthSpend(month: "2026-11-01", amount: 0))
    }

    func testTies() {
        let same = review(half([100, 100, 100, 100, 100, 100]))
        XCTAssertEqual(LongViewText.yearRange(same), "有紀錄的每個月都花 NT$100。")
        XCTAssertEqual(LongViewText.yearTop(same), "全部花在飲食。")

        let mixed = review(half([200, 100, 200, 100, 150, 150]) + half([200, 100, 200, 100, 150, 150], "交通"))
        XCTAssertEqual(mixed.lowest?.month, "2026-08-01", "一樣少取前面的")
        XCTAssertEqual(mixed.highest?.month, "2026-07-01", "一樣多取前面的")
        XCTAssertTrue(LongViewText.yearTop(mixed)?.hasSuffix("，一樣多。") == true)
    }

    // MARK: - 今年、沒有支出

    func testCurrentYearCountsToToday() {
        let rows = half([100, 200, 300, 400, 500, 9000]) + [spend(7777, "2026-12-30")]
        let year = review(rows, today: "2026-12-23")
        XCTAssertTrue(year.isCurrent)
        XCTAssertEqual(year.total, 10500, "今天以後的不算")
        XCTAssertEqual(year.highest?.month, "2026-11-01", "這個月還沒過完，不排")
        XCTAssertEqual(LongViewText.yearHeadline(year), "2026 年到今天花了 NT$10,500。")
        XCTAssertEqual(
            LongViewText.yearRange(year), "2026 年過完的月份，花最少的是 7 月，NT$100；最多的是 11 月，NT$500。"
        )
    }

    func testYearWithoutSpending() {
        let year = review([spend(100, "2025-06-01"), spend(100, "2027-01-01")])
        XCTAssertEqual(year.total, 0)
        XCTAssertEqual(year.missing.count, 12)
        XCTAssertEqual(LongViewText.yearHeadline(year), "2026 年沒有花錢的紀錄。")
        XCTAssertNil(LongViewText.yearTop(year))
        XCTAssertNil(LongViewText.yearRange(year))
    }

    func testBudgetTitle() {
        XCTAssertEqual(LongViewText.budgetTitle(review([]), today: newYear), "2027 年的預算")
        XCTAssertEqual(LongViewText.budgetTitle(review([], year: 2024), today: newYear), "2027 年的預算")
    }

    // MARK: - 跟設計稿對帳

    func testDesignNumbers() {
        let rows = DemoData.wholeYearRows(today: newYear, days: days)
        XCTAssertEqual(years(rows), [2026], "2025 年只有 12 月，不夠")
        let year = review(rows)
        XCTAssertEqual(LongViewText.yearHeadline(year), "2026 年花了 NT$352,593。")
        XCTAssertEqual(LongViewText.yearTop(year), "最多的是居住，再來是飲食。")
        XCTAssertNil(LongViewText.yearNote(year))
        XCTAssertEqual(
            year.lines.prefix(LongView.topYearLines).map { "\($0.category.name) \(Money.format($0.total))" },
            ["居住 NT$125,448", "飲食 NT$91,215", "購物 NT$36,185", "交通 NT$29,940", "旅行 NT$16,000"]
        )
        XCTAssertEqual(
            LongViewText.yearRest(Array(year.lines.dropFirst(LongView.topYearLines))), "看其他 7 類，共 NT$53,805"
        )
        XCTAssertEqual(year.lines.reduce(0) { $0 + $1.total }, year.total)
        XCTAssertEqual(
            LongViewText.yearRange(year), "2026 年花最少的是 1 月，NT$23,014；最多的是 11 月，NT$41,564。"
        )
    }

    // MARK: - 禁用字

    func testNoForbiddenWords() {
        let demo = DemoData.wholeYearRows(today: newYear, days: days)
        var lines = [
            LongViewText.trendNeeds(3), LongViewText.trendNeedsDetail, LongViewText.yearNeeds(2027),
            LongViewText.difference(0), LongViewText.difference(-5), LongViewText.period(["2026-01-01"], isFirst: true),
        ]
        let samples = [
            demo, half([500, 500, 500, 100, 100, 100]), half([100, 100, 100, 100, 100, 100]),
            half([100, 200, 300]), [spend(100, "2025-01-01")],
        ]
        for rows in samples {
            for day in ["2026-12-23", newYear] {
                if case .ready(let report) = status(rows, today: day) {
                    lines.append(LongViewText.trendHeadline(report))
                    lines += [LongViewText.trendLead(report)].compactMap { $0 }
                    lines.append(LongViewText.trendSpoken(report.all, name: "全部"))
                }
                let year = review(rows, today: day)
                lines += [
                    LongViewText.yearHeadline(year), LongViewText.yearRest(year.lines),
                    LongViewText.budgetTitle(year, today: day),
                ]
                lines += [LongViewText.yearTop(year), LongViewText.yearNote(year), LongViewText.yearRange(year)]
                    .compactMap { $0 }
            }
        }
        for line in Set(lines) {
            for word in AnalysisText.forbidden {
                XCTAssertFalse(line.contains(word), "「\(line)」裡有禁用字「\(word)」")
            }
        }
    }
}
