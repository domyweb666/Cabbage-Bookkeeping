@testable import FinanceCore
import XCTest

/// 成就：每一類的拿到／沒拿到邊界、累積進度、秘密、刪掉的不算、固定支出自動記的不算。
final class AchievementsTests: XCTestCase {
    private let days = Days.taipei
    private let today = "2026-12-15"
    private let food = Categories.named("飲食")

    /// 一筆手動記的。written 是哪一天打開來記的，不給就是紀錄的那一天。
    private func row(
        _ amount: Int = 100, on day: String = "2026-12-15", written: String? = nil, note: String = "",
        income: Bool = false, fixed: FixedOrigin? = nil, ledger: UUID? = nil, minute: Int = 0
    ) -> Txn {
        let base = days.date(of: written ?? day) ?? Date(timeIntervalSince1970: 0)
        return Txn(
            fields: TxnFields(
                type: income ? .income : .expense, amount: amount, occurredOn: day,
                categoryId: income ? Categories.named("薪水").id : food.id, note: note
            ),
            createdAt: base.addingTimeInterval(Double(minute) * 60), timeZone: "Asia/Taipei",
            fixed: fixed, ledgerId: ledger
        )
    }

    private func rows(_ count: Int, on day: String = "2026-12-15") -> [Txn] {
        (0..<count).map { row(on: day, minute: $0) }
    }

    private func snapshot(
        _ transactions: [Txn], budgets: [Budget] = [], book: CategoryBook = CategoryBook(),
        today: String? = nil, extras: AchievementExtras = AchievementExtras()
    ) -> AchievementSnapshot {
        AchievementSnapshot(
            transactions: transactions, budgets: budgets, book: book, today: today ?? self.today, days: days,
            extras: extras
        )
    }

    private func achievement(_ id: String) -> Achievement {
        guard let found = Achievement.named(id) else {
            XCTFail("沒有 \(id) 這個成就")
            return Achievement.all[0]
        }
        return found
    }

    private func reached(_ id: String, _ snapshot: AchievementSnapshot) -> Bool {
        AchievementRules.isReached(achievement(id), in: snapshot)
    }

    private func reachedIDs(_ snapshot: AchievementSnapshot) -> [String] {
        AchievementRules.newlyReached(snapshot, unlocked: [:]).map(\.id)
    }

    // MARK: - 定義

    func testListIsWellFormed() {
        let all = Achievement.all
        XCTAssertEqual(Set(all.map(\.id)).count, all.count, "代號不能重複")
        XCTAssertTrue(all.allSatisfy { $0.goal >= 1 })
        XCTAssertEqual(all.filter(\.secret).map(\.id), ["R08", "R09", "S06"])
        for category in Achievement.Category.allCases {
            XCTAssertFalse(Achievement.of(category).isEmpty, "每一類都要有")
        }
        XCTAssertNil(Achievement.named("Z99"))
        XCTAssertEqual(achievement("R03").imageName, "Achievement-R03")
    }

    func testNothingAtStart() {
        let empty = snapshot([])
        XCTAssertEqual(reachedIDs(empty), [])
        for item in Achievement.all {
            XCTAssertEqual(AchievementRules.progress(of: item, in: empty), 0, item.id)
        }
    }

    // MARK: - 記帳

    func testFirstRecord() {
        let one = snapshot([row()])
        XCTAssertTrue(reached("R01", one))
        XCTAssertFalse(reached("R02", one))
        XCTAssertEqual(AchievementRules.progress(of: achievement("R02"), in: one), 1)
    }

    func testRecordCountBoundary() {
        XCTAssertFalse(reached("R02", snapshot(rows(9))))
        XCTAssertTrue(reached("R02", snapshot(rows(10))))
        XCTAssertFalse(reached("R03", snapshot(rows(99))))
        XCTAssertTrue(reached("R03", snapshot(rows(100))))
    }

    func testIncomeCountsAsRecord() {
        XCTAssertEqual(snapshot([row(42000, income: true)]).records, 1)
    }

    func testProgressStopsAtGoal() {
        let many = snapshot(rows(12))
        XCTAssertEqual(AchievementRules.value(of: achievement("R02"), in: many), 12)
        XCTAssertEqual(AchievementRules.progress(of: achievement("R02"), in: many), 10)
        XCTAssertEqual(AchievementRules.progress(of: achievement("R03"), in: many), 12)
        XCTAssertEqual(AchievementRules.ring(of: achievement("R03"), in: many) ?? 0, 0.12, accuracy: 0.001)
        XCTAssertNil(AchievementRules.ring(of: achievement("R01"), in: many), "做過一次就算的沒有進度環")
    }

    func testDeletedRecordsDoNotCount() {
        var all = rows(10)
        all[0].deletedAt = Date()
        let shot = snapshot(all)
        XCTAssertEqual(shot.records, 9)
        XCTAssertFalse(reached("R02", shot))

        var only = row(1, note: "糖果")
        only.deletedAt = Date()
        let gone = snapshot([only])
        XCTAssertEqual(reachedIDs(gone), [], "刪掉的那筆什麼都不算")
        XCTAssertEqual(gone.recordDays, 0)
        XCTAssertEqual(gone.notes, 0)
    }

    func testFixedPostedRecordsDoNotCount() {
        let origin = FixedOrigin(itemId: UUID(), period: "2026-12", isYearly: false)
        let posted = (0..<12).map { row(699, note: "網路", fixed: origin, minute: $0) }
        let shot = snapshot(posted)
        XCTAssertEqual(shot.records, 0, "自動記的不算有在記")
        XCTAssertEqual(shot.notes, 0)
        XCTAssertEqual(shot.recordDays, 0)
        XCTAssertEqual(shot.busiestDay, 0)
        XCTAssertFalse(reached("R01", shot))
        XCTAssertTrue(reached("S02", shot), "但看得出設過固定支出")
    }

    func testNotes() {
        let blank = (0..<5).map { row(note: "  ", minute: $0) }
        let noted = (0..<19).map { row(note: "午餐", minute: 10 + $0) }
        XCTAssertEqual(snapshot(blank + noted).notes, 19, "只有空白的不算")
        XCTAssertFalse(reached("R06", snapshot(blank + noted)))
        XCTAssertTrue(reached("R06", snapshot(blank + noted + [row(note: "晚餐", minute: 40)])))
    }

    func testBackfill() {
        XCTAssertFalse(reached("R07", snapshot([row(on: "2026-12-15")])), "當天記的不算補記")
        let late = row(on: "2026-12-10", written: "2026-12-15")
        XCTAssertTrue(reached("R07", snapshot([late])))
        // 先記了未來日期的（例如預先記下週的房租）不算補記。
        let early = row(on: "2026-12-20", written: "2026-12-15")
        XCTAssertFalse(reached("R07", snapshot([early])))
    }

    func testSecrets() {
        let nine = snapshot(rows(9))
        XCTAssertFalse(reached("R08", nine))
        XCTAssertNil(AchievementRules.ring(of: achievement("R08"), in: nine), "秘密的不畫進度環")
        XCTAssertTrue(reached("R08", snapshot(rows(10))))
        // 分兩天各 9 筆，筆數夠但沒有哪一天到 10 筆。
        XCTAssertFalse(reached("R08", snapshot(rows(9, on: "2026-12-14") + rows(9, on: "2026-12-15"))))

        XCTAssertFalse(reached("R09", snapshot([row(2)])))
        XCTAssertTrue(reached("R09", snapshot([row(1)])))
    }

    // MARK: - 日子

    func testRecordDaysCountTheDayItWasWritten() {
        // 同一天打開來補了三天的份：有記帳的日子只算一天。
        let sameSitting = [
            row(on: "2026-12-13", written: "2026-12-15", minute: 1),
            row(on: "2026-12-14", written: "2026-12-15", minute: 2),
            row(on: "2026-12-15", minute: 3),
        ]
        let shot = snapshot(sameSitting)
        XCTAssertEqual(shot.recordDays, 1)
        XCTAssertEqual(shot.backfilled, 2)
    }

    func testRecordDaysBoundaryAndGaps() {
        // 隔天記一次，中間空著也算。
        func every(_ count: Int) -> [Txn] {
            (0..<count).map { row(on: days.adding(days: -2 * $0, to: today)) }
        }
        XCTAssertFalse(reached("D01", snapshot(every(6))))
        XCTAssertTrue(reached("D01", snapshot(every(7))))
        XCTAssertEqual(AchievementRules.progress(of: achievement("D02"), in: snapshot(every(7))), 7)
        XCTAssertTrue(reached("D02", snapshot(every(30))))
    }

    func testDaysSinceFirstRecord() {
        func since(_ first: String) -> AchievementSnapshot { snapshot([row(on: first), row()]) }
        XCTAssertEqual(since("2026-11-16").daysSinceFirst, 29)
        XCTAssertFalse(reached("D05", since("2026-11-16")))
        XCTAssertTrue(reached("D05", since("2026-11-15")))
        XCTAssertFalse(reached("D06", since("2025-12-16")))
        XCTAssertTrue(reached("D06", since("2025-12-15")))
        // 補記一筆很久以前的日期，不會讓「第一次記帳」變早。
        let backdated = snapshot([row(on: "2020-01-01", written: today)])
        XCTAssertEqual(backdated.daysSinceFirst, 0)
    }

    func testDayNumbers() {
        XCTAssertEqual(DayClock.civil("1970-01-01"), 0)
        XCTAssertEqual(DayClock.civil("2000-03-01"), 11017)
        XCTAssertEqual((DayClock.civil("2026-11-25") ?? 0) - (DayClock.civil("2026-08-01") ?? 0), 116)
        XCTAssertEqual((DayClock.civil("2024-03-01") ?? 0) - (DayClock.civil("2024-02-28") ?? 0), 2, "閏年")
        XCTAssertNil(DayClock.civil("2026-13-01"))
        XCTAssertNil(DayClock.civil("不是日期"))
        // 台北的半夜 0 點半已經是隔天。
        var clock = DayClock(fallback: days.timeZone)
        let noon = days.date(of: "2026-12-15") ?? Date()
        let afterMidnight = noon.addingTimeInterval(12.5 * 3600)
        XCTAssertEqual(clock.number(of: noon, zone: "Asia/Taipei"), DayClock.civil("2026-12-15"))
        XCTAssertEqual(clock.number(of: afterMidnight, zone: "Asia/Taipei"), DayClock.civil("2026-12-16"))
    }

    // MARK: - 打理

    func testCustomCategory() {
        var book = CategoryBook()
        XCTAssertFalse(reached("S01", snapshot([], book: book)))
        let id = UUID()
        XCTAssertTrue(book.add("寵物零食", icon: "pawprint", kind: .expense, id: id, at: Date()))
        XCTAssertTrue(reached("S01", snapshot([], book: book)))
        // 藏起來還是算自己加過；刪掉就不算。
        XCTAssertTrue(book.hide(id))
        XCTAssertEqual(snapshot([], book: book).customCategories, 1)
        XCTAssertTrue(book.delete(id, at: Date()))
        XCTAssertEqual(snapshot([], book: book).customCategories, 0)
    }

    func testSetupExtras() {
        XCTAssertFalse(reached("S02", snapshot([])))
        XCTAssertTrue(reached("S02", snapshot([], extras: AchievementExtras(fixedItems: 1))))
        XCTAssertFalse(reached("S03", snapshot([], extras: AchievementExtras(ledgers: 1))))
        XCTAssertTrue(reached("S03", snapshot([], extras: AchievementExtras(ledgers: 2))))
        XCTAssertFalse(reached("S04", snapshot([])))
        XCTAssertTrue(reached("S04", snapshot([], extras: AchievementExtras(invoices: 1))))
        XCTAssertFalse(reached("S05", snapshot([])))
        XCTAssertTrue(reached("S05", snapshot([], extras: AchievementExtras(exports: 1))))
        XCTAssertFalse(reached("S06", snapshot([])))
        XCTAssertTrue(reached("S06", snapshot([], extras: AchievementExtras(versionCopied: true))))
    }

    // MARK: - 規劃

    private func budget(_ amount: Int, from month: String, ledger: UUID? = nil, category: UUID? = nil) -> Budget {
        Budget(
            month: month, amount: amount, createdAt: days.date(of: month) ?? Date(), ledgerId: ledger,
            categoryId: category
        )
    }

    /// 某個月記 count 筆，每筆 amount 元。
    private func month(_ prefix: String, count: Int, amount: Int, ledger: UUID? = nil) -> [Txn] {
        (1...count).map { row(amount, on: prefix + String(format: "-%02d", $0), ledger: ledger) }
    }

    func testBudgetSet() {
        XCTAssertFalse(reached("P01", snapshot([])))
        XCTAssertFalse(reached("P01", snapshot([], budgets: [budget(0, from: "2026-12-01")])), "改成 0 是不訂")
        XCTAssertTrue(reached("P01", snapshot([], budgets: [budget(20000, from: "2026-12-01")])))
        let byCategory = budget(6000, from: "2026-12-01", category: food.id)
        XCTAssertTrue(reached("P01", snapshot([], budgets: [byCategory])), "只訂某一類也算")
    }

    func testMonthWithinBudget() {
        let plan = [budget(3000, from: "2026-10-01")]
        // 11 月過完了：10 筆共 3,000，剛好沒超過。
        XCTAssertTrue(reached("P02", snapshot(month("2026-11", count: 10, amount: 300), budgets: plan)))
        // 多 1 元就超過。
        let over = month("2026-11", count: 10, amount: 300) + [row(1, on: "2026-11-20")]
        XCTAssertFalse(reached("P02", snapshot(over, budgets: plan)))
        // 這個月還沒過完，不算。
        XCTAssertFalse(reached("P02", snapshot(month("2026-12", count: 10, amount: 100), budgets: plan)))
        // 那個月只記了 9 筆，資料太少不算。
        XCTAssertFalse(reached("P02", snapshot(month("2026-11", count: 9, amount: 100), budgets: plan)))
        // 預算是之後才訂的，那個月沒有預算。
        let later = [budget(3000, from: "2026-12-01")]
        XCTAssertFalse(reached("P02", snapshot(month("2026-11", count: 10, amount: 100), budgets: later)))
    }

    func testMonthWithinBudgetCountsEachLedgerAndIgnoresDeleted() {
        let trip = UUID()
        let plan = [budget(3000, from: "2026-10-01"), budget(500, from: "2026-10-01", ledger: trip)]
        // 「我的帳本」沒超過，旅行那本超過：只算一個月。
        let all = month("2026-11", count: 10, amount: 300) + month("2026-11", count: 10, amount: 100, ledger: trip)
        XCTAssertEqual(snapshot(all, budgets: plan).monthsWithinBudget, 1)
        // 兩個過完的月份都沒超過：兩個月。
        let two = month("2026-10", count: 10, amount: 300) + month("2026-11", count: 10, amount: 300)
        XCTAssertEqual(snapshot(two, budgets: plan).monthsWithinBudget, 2)
        // 刪掉的那筆不算花掉的錢，也不算記過的筆數。
        var big = row(9000, on: "2026-11-28")
        big.deletedAt = Date()
        XCTAssertEqual(snapshot(month("2026-11", count: 10, amount: 300) + [big], budgets: plan).monthsWithinBudget, 1)
    }

    func testMonthWithinCategoryBudgets() {
        // 沒訂總預算，只訂了飲食 3,000：整個月照各類加起來算。
        let plan = [budget(3000, from: "2026-10-01", category: food.id)]
        XCTAssertTrue(reached("P02", snapshot(month("2026-11", count: 10, amount: 300), budgets: plan)))
    }

    func testSavings() {
        XCTAssertFalse(reached("P03", snapshot([])))
        let started = snapshot([], extras: AchievementExtras(savingsStarted: true))
        XCTAssertTrue(reached("P03", started))
        XCTAssertFalse(reached("P04", started))
        let done = snapshot([], extras: AchievementExtras(savingsStarted: true, savingsReached: true))
        XCTAssertTrue(reached("P04", done))
    }

    // MARK: - 拿到、不收回

    func testUnlockingKeepsWhatWasEarned() {
        let first = AchievementRules.unlocking(snapshot(rows(10)), unlocked: [:], on: "2026-12-01")
        XCTAssertEqual(first.newly.map(\.id), ["R01", "R02", "R08"])
        XCTAssertEqual(first.unlocked["R02"], "2026-12-01")

        // 之後刪到剩一筆：拿到的留著、日期不變，也不會再說一次。
        let second = AchievementRules.unlocking(snapshot(rows(1)), unlocked: first.unlocked, on: "2026-12-15")
        XCTAssertEqual(second.newly, [])
        XCTAssertEqual(second.unlocked, first.unlocked)

        // 再多做一件事，只說新的那一個。
        let third = AchievementRules.unlocking(
            snapshot(rows(1), extras: AchievementExtras(ledgers: 2)), unlocked: second.unlocked, on: "2026-12-15"
        )
        XCTAssertEqual(third.newly.map(\.id), ["S03"])
        XCTAssertEqual(third.unlocked["S03"], "2026-12-15")
        XCTAssertEqual(third.unlocked["R01"], "2026-12-01")
    }

    // MARK: - 示範資料

    /// 畫面測試用 -demo steady、今天 11/25 看成就頁，這裡先確定會是哪幾個。
    func testSteadyDemo() {
        let day = "2026-11-25"
        let demo = DemoData.steady
        let shot = AchievementSnapshot(
            transactions: demo.transactions(today: day, days: days), budgets: demo.budgets(today: day, days: days),
            book: CategoryBook(), today: day, days: days
        )
        XCTAssertEqual(shot.records, 244)
        XCTAssertEqual(shot.recordDays, 117)
        XCTAssertEqual(shot.daysSinceFirst, 116)
        XCTAssertEqual(shot.backfilled, 0)
        XCTAssertEqual(shot.monthsWithinBudget, 2)
        XCTAssertEqual(reachedIDs(shot), ["R01", "R02", "R03", "R06", "D01", "D02", "D03", "D05", "P01", "P02"])
    }
}
