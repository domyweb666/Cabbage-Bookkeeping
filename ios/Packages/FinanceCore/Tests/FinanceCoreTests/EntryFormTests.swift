@testable import FinanceCore
import XCTest

final class EntryFormTests: XCTestCase {
    private let food = Categories.named("飲食")
    private let today = "2026-11-25"

    private func form(
        type: TxType = .expense, amount: Int = 0, day: String = "2026-11-25",
        categoryId: UUID? = nil, note: String = "", isOneOff: Bool = false
    ) -> EntryForm {
        EntryForm(
            type: type, amount: amount, occurredOn: day, categoryId: categoryId, note: note, isOneOff: isOneOff
        )
    }

    private func row(_ categoryId: UUID, type: TxType = .expense) -> Txn {
        Txn(
            fields: TxnFields(type: type, amount: 120, occurredOn: today, categoryId: categoryId, note: "便當"),
            createdAt: Date(timeIntervalSince1970: 1_000), timeZone: "Asia/Taipei"
        )
    }

    func testEveryFieldCountsAsTouched() {
        let opened = EntryForm(today: today)
        XCTAssertEqual(form(), opened, "什麼都沒動")
        XCTAssertEqual(form(note: "  "), opened, "空白不算")
        XCTAssertNotEqual(form(amount: 1), opened)
        XCTAssertNotEqual(form(day: "2026-11-24"), opened, "改日期算動過")
        XCTAssertNotEqual(form(categoryId: food.id), opened)
        XCTAssertNotEqual(form(note: "便當"), opened)
        XCTAssertNotEqual(form(isOneOff: true), opened, "勾一次性算動過")
        XCTAssertNotEqual(form(type: .income), opened)
    }

    func testNeedsAmountAndCategory() {
        XCTAssertNil(form().fields)
        XCTAssertNil(form(amount: 100).fields, "沒選分類不能記")
        XCTAssertNil(form(categoryId: food.id).fields, "沒填金額不能記")
        let fields = form(amount: 100, categoryId: food.id, note: " 便當 ").fields
        XCTAssertEqual(fields, TxnFields(type: .expense, amount: 100, occurredOn: today, categoryId: food.id, note: "便當"))
        XCTAssertEqual(form(type: .income, amount: 1, categoryId: food.id, isOneOff: true).fields?.isOneOff, false)
        XCTAssertEqual(form(note: String(repeating: "長", count: 101)).note.count, 100)
    }

    /// 連續記帳的下一筆：日期和支出收入留著，其他清掉，而且不算動過。
    func testNextKeepsDayAndKind() {
        let saved = form(type: .income, amount: 500, day: "2026-11-20", categoryId: food.id, note: "便當")
        let next = saved.next()
        XCTAssertEqual(next, form(type: .income, day: "2026-11-20"))
        XCTAssertNil(next.fields, "下一筆要重新填金額和分類")

        let oneOff = form(amount: 900, categoryId: food.id, isOneOff: true).next()
        XCTAssertEqual(oneOff, EntryForm(today: today), "一次性不帶到下一筆")
    }

    func testOpeningAnOldRecord() {
        let old = row(food.id)
        let opened = EntryForm(editing: old, book: CategoryBook())
        XCTAssertEqual(opened.fields, old.fields)
        XCTAssertEqual(form(amount: 120, categoryId: food.id, note: "便當"), opened, "沒動過")
    }

    /// 畫面一建出來先照原樣搬；分類還選得到的時候，跟對過分類設定的一樣。
    func testStoredRowMatchesEditingWhenCategoryIsStillThere() {
        let old = row(food.id)
        XCTAssertEqual(EntryForm(stored: old), EntryForm(editing: old, book: CategoryBook()))

        let lost = row(UUID())
        XCTAssertNotNil(EntryForm(stored: lost).categoryId, "照原樣搬，不看分類還在不在")
        XCTAssertNil(EntryForm(editing: lost, book: CategoryBook()).categoryId)
    }

    /// 記在某一天：沒指定是今天，指定的那天照用，比今天晚就當今天。
    func testOpeningOnAChosenDay() {
        XCTAssertEqual(EntryForm(day: nil, today: today), EntryForm(today: today))
        XCTAssertEqual(EntryForm(day: "2026-11-20", today: today).occurredOn, "2026-11-20")
        XCTAssertEqual(EntryForm(day: "2026-11-20", today: today), form(day: "2026-11-20"), "其他都是空的")
        XCTAssertEqual(EntryForm(day: "2026-12-01", today: today).occurredOn, today)
    }

    func testUnknownCategoryHasToBePickedFirst() {
        let lost = row(UUID())
        let opened = EntryForm(editing: lost, book: CategoryBook())
        XCTAssertNil(opened.categoryId)
        XCTAssertNil(opened.fields, "要先選一個分類才能記下")
        XCTAssertEqual(form(amount: 120, note: "便當"), opened, "打開沒動，不算動過")

        let wrongSide = EntryForm(editing: row(food.id, type: .income), book: CategoryBook())
        XCTAssertNil(wrongSide.fields, "支出的分類不能記在收入")
    }

    func testHiddenAndDeletedCategoriesStaySelected() {
        let moment = Date(timeIntervalSince1970: 1_000)
        let cat = UUID()
        var book = CategoryBook()
        XCTAssertTrue(book.add("貓咪", icon: "pawprint.fill", kind: .expense, id: cat, at: moment))
        XCTAssertTrue(book.delete(cat, at: moment))
        XCTAssertTrue(book.hide(food.id))
        XCTAssertEqual(EntryForm(editing: row(cat), book: book).fields?.categoryId, cat)
        XCTAssertEqual(EntryForm(editing: row(food.id), book: book).fields?.categoryId, food.id)
    }
}
