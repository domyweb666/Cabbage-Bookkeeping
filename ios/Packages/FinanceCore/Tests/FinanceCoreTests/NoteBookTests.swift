@testable import FinanceCore
import XCTest

/// 備註字典：以前寫過的備註，打字的時候拿出來直接選（多米 2026-12-15）。
final class NoteBookTests: XCTestCase {
    private let food = Categories.named("飲食")
    private let traffic = Categories.named("交通")
    private let shopping = Categories.named("購物")
    private let salary = Categories.named("薪水")

    /// 一筆有備註的紀錄。seconds 是記下的時間，同一天裡用它分先後。
    private func row(
        _ note: String, _ category: TxCategory, day: String = "2026-12-10", at seconds: TimeInterval = 0,
        fixed: FixedOrigin? = nil
    ) -> Txn {
        Txn(
            fields: TxnFields(type: category.kind, amount: 100, occurredOn: day, categoryId: category.id, note: note),
            createdAt: Date(timeIntervalSince1970: seconds), timeZone: "Asia/Taipei", fixed: fixed
        )
    }

    private func notes(
        _ book: NoteBook, _ query: String = "", type: TxType = .expense, category: TxCategory? = nil, limit: Int = 8
    ) -> [String] {
        book.suggestions(matching: query, type: type, categoryId: category?.id, limit: limit).map(\.note)
    }

    func testEmptyBookSuggestsNothing() {
        let book = NoteBook()
        XCTAssertEqual(notes(book), [])
        XCTAssertEqual(notes(book, "麥"), [])
        XCTAssertFalse(book.hasNotes(.expense))
    }

    /// 同一句合成一筆：次數加起來，分類用最近那一次的；前後空白不算不同。
    func testSameNoteIsMergedAndKeepsTheLatestCategory() {
        let book = NoteBook([
            row("麥當勞", food, day: "2026-12-01"),
            row(" 麥當勞 ", traffic, day: "2026-12-09"),
            row("麥當勞", shopping, day: "2026-12-05"),
        ])
        let found = book.suggestions(matching: "", type: .expense, categoryId: nil)
        XCTAssertEqual(found.map(\.note), ["麥當勞"])
        XCTAssertEqual(found.first?.count, 3)
        XCTAssertEqual(found.first?.categoryId, traffic.id, "用最近一次（12/9）的分類")
    }

    /// 同一天寫兩次，看記下的時間。
    func testSameDayUsesTheLaterOne() {
        let book = NoteBook([row("全聯", shopping, at: 200), row("全聯", food, at: 100)])
        XCTAssertEqual(book.suggestions(matching: "", type: .expense, categoryId: nil).first?.categoryId, shopping.id)
    }

    /// 沒打字、沒選分類：最近用過的先。
    func testMostRecentFirst() {
        let book = NoteBook([
            row("便當", food, day: "2026-12-01"),
            row("停車費", traffic, day: "2026-12-08"),
            row("拿鐵", food, day: "2026-12-08", at: 50),
            row("外套", shopping, day: "2026-12-03"),
        ])
        XCTAssertEqual(notes(book), ["拿鐵", "停車費", "外套", "便當"])
        XCTAssertTrue(book.hasNotes(.expense))
    }

    /// 有打字：開頭對上的排前面，中間包含的接後面，各自最近用過的先；一模一樣的不列。
    func testPrefixBeforeContains() {
        let book = NoteBook([
            row("麥當勞", food, day: "2026-12-01"),
            row("小麥麵包", food, day: "2026-12-09"),
            row("麥味登", food, day: "2026-12-05"),
            row("燕麥奶", food, day: "2026-12-02"),
            row("便當", food, day: "2026-12-10"),
        ])
        XCTAssertEqual(notes(book, "麥"), ["麥味登", "麥當勞", "小麥麵包", "燕麥奶"])
        XCTAssertEqual(notes(book, " 麥當 "), ["麥當勞"], "前後空白不算")
        XCTAssertEqual(notes(book, "麥當勞"), [], "已經打完整句，不用再列同一句")
        XCTAssertEqual(notes(book, "火鍋"), [])
    }

    /// 英文不分大小寫；大小寫不一樣的那句還是會列出來。
    func testLatinIgnoresCase() {
        let book = NoteBook([row("Uber", traffic), row("uber eats", food, day: "2026-12-09")])
        XCTAssertEqual(notes(book, "ub"), ["Uber", "uber eats"])
        XCTAssertEqual(notes(book, "uber"), ["Uber", "uber eats"])
        XCTAssertEqual(notes(book, "Uber"), ["uber eats"])
    }

    /// 沒打字、已經選了分類：那一類寫過的排前面，其他的接後面。
    func testPickedCategoryComesFirst() {
        let book = NoteBook([
            row("便當", food, day: "2026-12-01"),
            row("停車", traffic, day: "2026-12-09"),
            row("拿鐵", food, day: "2026-12-05"),
            row("外套", shopping, day: "2026-12-10"),
        ])
        XCTAssertEqual(notes(book, category: food), ["拿鐵", "便當", "外套", "停車"])
        XCTAssertEqual(notes(book, category: traffic), ["停車", "外套", "拿鐵", "便當"])
        // 有打字就照字找，不看分類。
        XCTAssertEqual(notes(book, "停", category: food), ["停車"])
    }

    /// 一句話記過兩類，選哪一類都算那一類寫過的。
    func testNoteUsedInTwoCategoriesCountsForBoth() {
        let book = NoteBook([
            row("全聯", food, day: "2026-12-01"),
            row("全聯", shopping, day: "2026-12-02"),
            row("外套", shopping, day: "2026-12-03"),
            row("停車", traffic, day: "2026-12-09"),
        ])
        XCTAssertEqual(notes(book, category: food), ["全聯", "停車", "外套"])
    }

    /// 支出和收入各記各的。
    func testExpenseAndIncomeAreSeparate() {
        let book = NoteBook([
            row("紅包", food, day: "2026-12-01"),
            row("紅包", salary, day: "2026-12-02"),
            row("年終", salary, day: "2026-12-03"),
        ])
        XCTAssertEqual(notes(book), ["紅包"])
        XCTAssertEqual(notes(book, type: .income), ["年終", "紅包"])
        XCTAssertEqual(notes(book, "年"), [], "支出沒寫過年終")
        let income = book.suggestions(matching: "紅", type: .income, categoryId: nil)
        XCTAssertEqual(income.first?.categoryId, salary.id)
        XCTAssertEqual(income.first?.count, 1)
    }

    func testDeletedRowsDoNotCount() {
        var gone = row("麥當勞", food, day: "2026-12-09")
        gone.deletedAt = Date(timeIntervalSince1970: 10)
        let book = NoteBook([gone, row("麥當勞", traffic, day: "2026-12-01"), row("  ", food)])
        let found = book.suggestions(matching: "", type: .expense, categoryId: nil)
        XCTAssertEqual(found.map(\.note), ["麥當勞"], "沒寫備註的也不算")
        XCTAssertEqual(found.first?.count, 1)
        XCTAssertEqual(found.first?.categoryId, traffic.id, "刪掉的那次不算最近一次")

        var only = row("火鍋", food)
        only.deletedAt = Date(timeIntervalSince1970: 10)
        XCTAssertEqual(notes(NoteBook([only])), [])
    }

    /// 固定支出自動記的那句是設定時取的名字，不放進字典。
    func testFixedRowsDoNotCount() {
        let rent = FixedOrigin(itemId: UUID(), period: "2026-12", isYearly: false)
        let book = NoteBook([row("房租", food, fixed: rent), row("便當", food)])
        XCTAssertEqual(notes(book), ["便當"])
        XCTAssertEqual(notes(book, "房"), [])
    }

    func testLimit() {
        let rows = (1...12).map { row("店\($0)", food, at: TimeInterval($0)) }
        let book = NoteBook(rows)
        XCTAssertEqual(notes(book).count, 8, "預設最多 8 句")
        XCTAssertEqual(notes(book, limit: 3), ["店12", "店11", "店10"])
        XCTAssertEqual(notes(book, "店", limit: 2), ["店12", "店11"])
        XCTAssertEqual(notes(book, limit: 0), [])
    }
}
