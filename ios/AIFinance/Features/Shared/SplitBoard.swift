import CloudKit
import FinanceCore
import Foundation

/// 自己在 iCloud 上真正的編號。
/// iCloud 給「我自己」的是一個每支手機都一樣的代號，別人手機上看到的才是真的那一串；
/// 分帳的零頭照編號排、結清紀錄裡也存編號，所以要用真的。
enum SplitIdentity {
    /// 空的、或是那個代號，都當成還不知道。
    static func real(_ id: String?) -> String? {
        guard let id, !id.isEmpty, id != CKCurrentUserDefaultName else { return nil }
        return id
    }

    /// 跟 iCloud 問一次。沒設好 iCloud 權限時建 CKContainer 會讓 App 關掉，
    /// 所以共用沒開放、或用假資料時不問，回 nil。
    @MainActor
    static func fetch() async -> String? {
        guard SharedLedgers.isCloudReady, !AppConfig.current.sharedDemo else { return nil }
        let id = try? await CKContainer(identifier: SharedCloud.containerID).userRecordID()
        return real(id?.recordName)
    }
}

/// 分帳那一頁要顯示的東西：從手機上的帳和這本的共用狀態算出來。只算，不存。
/// 規則都在 FinanceCore/SplitSettle*.swift。
struct SplitBoard {
    enum Kind {
        /// 還沒有別人加入。
        case alone
        /// 還沒有支出。
        case noExpense
        /// 都結清了。
        case allSettled
        /// 大家付的一樣多。
        case even
        /// 有人要給別人。
        case open
    }

    let ledger: UUID
    let today: String
    let source: SplitSource
    let result: SplitResult
    /// 這一本按過的結清，收回的也在。
    let saved: [SplitSettlement]
    /// 還沒結的這一段裡，固定支出自動記的有幾筆沒算。
    let fixedSkipped: Int
    private let names: [String: String]

    @MainActor
    init(ledger: UUID, model: LedgerModel, shared: SharedLedgers, myId: String?) {
        let members = shared.members(ledger)
        let txns = model.allTransactions
        let today = model.today
        let saved = shared.settled.filter { $0.ledgerId == ledger }
        // 這一本是旅行帳本的話，金額後面寫當地的錢（不一定是現在開著的那一本）。
        Words.Split.unit = model.travel(of: ledger)?.currency.name ?? "元"
        self.ledger = ledger
        self.today = today
        self.saved = saved
        source = SplitSettle.source(
            ledger: ledger, txns: txns, members: members, authors: shared.authors, myId: myId
        )
        // 到今天為止、上次結清之後的。
        result = SplitSettle.result(source, period: .range(from: nil, through: today), settlements: saved)
        var names: [String: String] = [:]
        for member in members where !member.isMe && !member.id.isEmpty {
            names[member.id] = SharedLedgers.name(member)
        }
        self.names = names
        let active = saved.filter(\.isActive)
        fixedSkipped = txns.filter { row in
            guard row.belongs(to: ledger), row.deletedAt == nil, row.type == .expense, row.amount > 0,
                  row.fixed != nil, row.occurredOn <= today else { return false }
            let expense = SplitExpense(payer: "", amount: row.amount, day: row.occurredOn, recordedAt: row.createdAt)
            return !active.contains { $0.covers(expense) }
        }.count
    }

    // MARK: - 現在是哪一種樣子

    var kind: Kind {
        if source.members.count < 2 { return .alone }
        if result.isEmpty { return lastSettlement == nil ? .noExpense : .allSettled }
        return result.isEven ? .even : .open
    }

    /// 每個人付多少、誰給誰要不要列出來。
    var showsNumbers: Bool { kind == .even || kind == .open }
    /// 可以按結清。大家剛好不用給也可以按，代表對過了。
    var canSettle: Bool { showsNumbers }

    /// 最上面那一句。
    var headline: String {
        switch kind {
        case .alone: return Words.Split.alone
        case .noExpense: return Words.Split.noExpense
        case .allSettled: return Words.Split.allSettled
        case .even: return Words.Split.even
        case .open: return mine
        }
    }

    /// 跟自己有關的那一句。只跟一個人有關就寫名字，好幾個人就寫總數。
    private var mine: String {
        let give = result.transfers.filter { $0.from == source.me }
        let get = result.transfers.filter { $0.to == source.me }
        if let one = give.first, give.count == 1, get.isEmpty { return Words.Split.iGive(name(one.to), one.amount) }
        if let one = get.first, get.count == 1, give.isEmpty { return Words.Split.iGet(name(one.from), one.amount) }
        let net = get.reduce(0) { $0 + $1.amount } - give.reduce(0) { $0 + $1.amount }
        if net < 0 { return Words.Split.iGiveTotal(-net) }
        if net > 0 { return Words.Split.iGetTotal(net) }
        return Words.Split.untouched
    }

    /// 誰給誰。跟自己有關的排前面。
    var transfers: [SplitTransfer] {
        let me = source.me
        return result.transfers.filter { $0.from == me || $0.to == me }
            + result.transfers.filter { $0.from != me && $0.to != me }
    }

    /// 編號換成畫面上的名字。找不到的是已經離開的人，名字拿不到了。
    func name(_ id: String) -> String {
        if id == source.me { return Words.Split.me }
        return names[id] ?? Words.Split.former
    }

    // MARK: - 結清

    /// 按結清時結到哪一天：算進來的支出裡最晚的那天。
    var settleDay: String { result.lastDay ?? today }

    /// 還算數的結清裡最後按的那一次。
    var lastSettlement: SplitSettlement? {
        saved.filter(\.isActive).max { $0.settledAt < $1.settledAt }
    }

    /// 上次結清之後，那段時間的帳有沒有變。
    var hasDrifted: Bool {
        guard let last = lastSettlement else { return false }
        return SplitSettle.drift(of: last, expenses: source.expenses, settlements: saved) != 0
    }

    /// 現在按結清要存的那一份。沒有東西可以結是 nil。
    func settlement(at now: Date) -> SplitSettlement? {
        SplitSettle.settle(
            ledger: ledger, through: settleDay, at: now, by: source.me,
            members: source.members, expenses: source.expenses, settlements: saved
        )
    }
}
