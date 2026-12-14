@testable import FinanceCore
import XCTest

/// 明細上同一天拖曳排序。
final class TimelineOrderTests: XCTestCase {
    private let day = "2026-12-13"
    private let food = Categories.named("飲食")

    private func row(_ note: String, at seconds: TimeInterval, on day: String = "2026-12-13") -> Txn {
        Txn(
            fields: TxnFields(type: .expense, amount: 100, occurredOn: day, categoryId: food.id, note: note),
            createdAt: Date(timeIntervalSince1970: seconds), timeZone: "Asia/Taipei"
        )
    }

    /// 照明細上的順序（新的在上面）：林三、雞腿飯、麥當勞。
    private var rows: [Txn] {
        [row("麥當勞", at: 100), row("雞腿飯", at: 200), row("林三", at: 300)]
    }

    private func notes(_ rows: [Txn]) -> [String] {
        Timeline.sections(from: rows).first { $0.day == day }?.items.map(\.note) ?? []
    }

    /// 把畫面上第 source 筆拖到 destination，回傳拖完之後整天的順序。
    private func drag(_ all: [Txn], from source: Int, to destination: Int) -> [Txn] {
        let items = Timeline.sections(from: all).first { $0.day == day }?.items ?? []
        let changed = Timeline.moved(items, from: source, to: destination)
        let byId = Dictionary(uniqueKeysWithValues: changed.map { ($0.id, $0) })
        return all.map { byId[$0.id] ?? $0 }
    }

    func testWithoutDraggingNewestIsOnTop() {
        XCTAssertEqual(notes(rows), ["林三", "雞腿飯", "麥當勞"])
    }

    func testDragDownOnePlace() {
        // 林三拖到雞腿飯下面。onMove 給的位置是拿走之前的編號，所以是 2。
        let after = drag(rows, from: 0, to: 2)
        XCTAssertEqual(notes(after), ["雞腿飯", "林三", "麥當勞"])
        XCTAssertEqual(after.filter { $0.order != nil }.map(\.note), ["林三"], "只改被拖的那一筆")
    }

    func testDragToBottomAndTop() {
        XCTAssertEqual(notes(drag(rows, from: 0, to: 3)), ["雞腿飯", "麥當勞", "林三"])
        XCTAssertEqual(notes(drag(rows, from: 2, to: 0)), ["麥當勞", "林三", "雞腿飯"])
    }

    func testDroppingInPlaceChangesNothing() {
        let items = Timeline.sections(from: rows)[0].items
        XCTAssertTrue(Timeline.moved(items, from: 1, to: 1).isEmpty)
        XCTAssertTrue(Timeline.moved(items, from: 1, to: 2).isEmpty)
        XCTAssertTrue(Timeline.moved(items, from: 5, to: 0).isEmpty, "編號不對就不動")
    }

    func testDragManyTimesKeepsOrder() {
        var all = rows
        for _ in 0..<80 {
            all = drag(all, from: 0, to: 2)
        }
        XCTAssertEqual(Set(notes(all)), ["林三", "雞腿飯", "麥當勞"])
        XCTAssertEqual(notes(all).last, "麥當勞", "一直換上面兩筆，最下面那筆不動")
        XCTAssertEqual(notes(drag(all, from: 0, to: 2)).first, notes(all)[1])
    }

    func testSameSecondStillMoves() {
        // 同一秒記下的幾筆，中間的數字分不開，整天重新編號。
        let same = [row("甲", at: 100), row("乙", at: 100), row("丙", at: 100)]
        let before = notes(same)
        let after = notes(drag(same, from: 0, to: 2))
        XCTAssertEqual(after, [before[1], before[0], before[2]])
    }

    func testNewRowGoesOnTopAfterDragging() {
        let dragged = drag(rows, from: 2, to: 0)
        let all = dragged + [row("晚餐", at: 400)]
        XCTAssertEqual(notes(all).first, "晚餐")
    }

    func testMovingToAnotherDayForgetsOrder() {
        let dragged = drag(rows, from: 0, to: 2)
        guard let moved = dragged.first(where: { $0.order != nil }) else { return XCTFail("應該有一筆被拖過") }
        var fields = moved.fields
        fields.occurredOn = "2026-12-12"
        XCTAssertNil(moved.applying(fields, at: Date(timeIntervalSince1970: 500)).order)
        fields.occurredOn = day
        fields.note = "林三便當"
        XCTAssertNotNil(moved.applying(fields, at: Date(timeIntervalSince1970: 500)).order, "只改備註，順序留著")
    }

    func testOldDataWithoutOrderStillDecodes() throws {
        let data = try JSONEncoder().encode(row("舊的", at: 100))
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        json.removeValue(forKey: "order")
        let back = try JSONDecoder().decode(Txn.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertNil(back.order)
        XCTAssertEqual(back.rank, 100)
    }
}
