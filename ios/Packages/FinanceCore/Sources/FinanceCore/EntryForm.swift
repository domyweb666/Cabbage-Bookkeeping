import Foundation

/// 記一筆畫面上填的內容。打開時留一份，之後跟它比就知道動過沒有。
public struct EntryForm: Hashable, Sendable {
    public static let maxNoteLength = 100

    public let type: TxType
    public let amount: Int
    public let occurredOn: String
    /// nil 代表還沒選分類。
    public let categoryId: UUID?
    public let note: String
    public let isOneOff: Bool

    public init(type: TxType, amount: Int, occurredOn: String, categoryId: UUID?, note: String, isOneOff: Bool) {
        self.type = type
        self.amount = amount
        self.occurredOn = occurredOn
        self.categoryId = categoryId
        self.note = String(note.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.maxNoteLength))
        self.isOneOff = type == .expense && isOneOff
    }

    /// 剛打開「記一筆」的樣子。
    public init(today: String) {
        self.init(type: .expense, amount: 0, occurredOn: today, categoryId: nil, note: "", isOneOff: false)
    }

    /// 剛打開一筆舊紀錄的樣子。分類在格子上找不到就當作還沒選，要先選一個才能記下。
    public init(editing row: Txn, book: CategoryBook) {
        self.init(
            type: row.type,
            amount: row.amount,
            occurredOn: row.occurredOn,
            categoryId: book.selection(row.categoryId, kind: row.type, keeping: row.categoryId),
            note: row.note,
            isOneOff: row.isOneOff
        )
    }

    /// 一筆舊紀錄照原樣搬過來，不看分類現在還選不選得到。
    /// 畫面一建出來就要有內容（彈出來的第一格就是最後的樣子），那時還拿不到分類設定，先用這個；
    /// 畫面出現後再用 init(editing:book:) 對一次，絕大多數時候兩個一樣。
    public init(stored row: Txn) {
        self.init(
            type: row.type,
            amount: row.amount,
            occurredOn: row.occurredOn,
            categoryId: row.categoryId,
            note: row.note,
            isOneOff: row.isOneOff
        )
    }

    /// 剛打開「記一筆」、要記在某一天的樣子（查某一天裡的「記在這天」）。
    /// 沒指定就是今天；指定的日子比今天晚也當今天，日期最晚只能選到今天。
    public init(day: String?, today: String) {
        self.init(today: min(day ?? today, today))
    }

    /// 連續記帳：這一筆記下之後，接著記的下一筆。
    /// 日期和支出收入留著（一次補好幾筆通常是同一天），金額、分類、備註、一次性清掉。
    /// 分類不留：留著的話忘了換就會記錯類，清掉至少要再點一次才記得下去。
    public func next() -> EntryForm {
        EntryForm(type: type, amount: 0, occurredOn: occurredOn, categoryId: nil, note: "", isOneOff: false)
    }

    /// 可以記下的內容。金額或分類還沒填是 nil。
    public var fields: TxnFields? {
        guard amount > 0, let categoryId else { return nil }
        return TxnFields(
            type: type, amount: amount, occurredOn: occurredOn, categoryId: categoryId, note: note, isOneOff: isOneOff
        )
    }
}
