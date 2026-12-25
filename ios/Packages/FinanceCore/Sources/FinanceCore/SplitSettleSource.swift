import Foundation

// 分帳結算：把這個 app 現有的資料（紀錄、一起記的人、誰記的）換成 SplitSettle 吃的樣子。
// 既有的型別都沒動。

/// 準備好可以拿去算的資料。
public struct SplitSource: Hashable, Sendable {
    /// 現在一起記、已經加入的人的編號。
    public let members: [String]
    /// 這一本可以分的支出。
    public let expenses: [SplitExpense]
    /// 這支手機的使用者在這裡用的編號。
    public let me: String
    /// 固定支出自動記的有幾筆沒算進來。
    public let fixedSkipped: Int

    public init(members: [String], expenses: [SplitExpense], me: String, fixedSkipped: Int) {
        self.members = members
        self.expenses = expenses
        self.me = me
        self.fixedSkipped = fixedSkipped
    }
}

extension SplitSettle {
    /// 不知道自己編號時用的。只有成員清單還沒下載到才會出現。
    public static let unknownMe = "me"

    /// ledger：哪一本。
    /// txns：手機上的紀錄，可以整包傳，別本的、收入、刪掉的會自己濾掉。
    /// members：SharedLedgerState.members。還沒加入的不算。
    /// authors：SharedLedgerState.otherAuthors（紀錄的編號 → 記的人）。不在裡面的算自己記的。
    /// myId：自己在 iCloud 上真正的編號。iCloud 給自己的編號在每支手機上都是同一個代號，
    ///       跟別人手機上看到的不一樣，所以要另外傳。沒傳就用成員清單裡標成自己的那個編號。
    /// includeFixed：固定支出自動記的要不要算。這種紀錄每支手機都會自己記一次，
    ///       「誰記的」只是誰先送上 iCloud，不代表誰付的，所以預設不算。
    public static func source(
        ledger: UUID, txns: [Txn], members: [SharedMember], authors: [UUID: String],
        myId: String? = nil, includeFixed: Bool = false
    ) -> SplitSource {
        let mine = members.first { $0.isMe }
        let me = [myId, mine?.id].compactMap { $0 }.first { !$0.isEmpty } ?? unknownMe
        var ids: [String] = []
        for member in members where member.hasJoined {
            if member.isMe {
                ids.append(me)
            } else if !member.id.isEmpty {
                ids.append(member.id)
            }
        }
        var expenses: [SplitExpense] = []
        var fixedSkipped = 0
        for txn in txns where txn.belongs(to: ledger) && txn.deletedAt == nil {
            guard txn.type == .expense, txn.amount > 0 else { continue }
            if txn.fixed != nil, !includeFixed {
                fixedSkipped += 1
                continue
            }
            var payer = authors[txn.id] ?? me
            // 別人手機回報的作者剛好是自己那個代號時，也換成真正的編號。
            if let mine, payer == mine.id { payer = me }
            expenses.append(SplitExpense(
                payer: payer, amount: txn.amount, day: txn.occurredOn, recordedAt: txn.createdAt
            ))
        }
        return SplitSource(members: ordered(ids), expenses: expenses, me: me, fixedSkipped: fixedSkipped)
    }

    /// 直接拿一本共用帳本的狀態來準備。
    public static func source(
        state: SharedLedgerState, txns: [Txn], myId: String? = nil, includeFixed: Bool = false
    ) -> SplitSource {
        source(
            ledger: state.ledgerId, txns: txns, members: state.members, authors: state.otherAuthors,
            myId: myId, includeFixed: includeFixed
        )
    }

    /// 用準備好的資料算。
    public static func result(
        _ source: SplitSource, period: SplitPeriod = .all, settlements: [SplitSettlement] = []
    ) -> SplitResult {
        result(members: source.members, expenses: source.expenses, period: period, settlements: settlements)
    }
}
