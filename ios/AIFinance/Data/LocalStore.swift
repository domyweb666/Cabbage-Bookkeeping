import FinanceCore
import Foundation
import SwiftData

// 本機儲存（SwiftData）。紀錄就這一份，所以每一次寫入失敗都要往外丟，不能吞掉。
// 每筆存成一段 JSON，升級時不用搬欄位。

@Model
final class StoredTxn {
    @Attribute(.unique) var id: UUID
    var payload: Data

    init(id: UUID, payload: Data) {
        self.id = id
        self.payload = payload
    }
}

@Model
final class StoredBudget {
    @Attribute(.unique) var id: UUID
    var payload: Data

    init(id: UUID, payload: Data) {
        self.id = id
        self.payload = payload
    }
}

@Model
final class StoredFixed {
    @Attribute(.unique) var id: UUID
    var payload: Data

    init(id: UUID, payload: Data) {
        self.id = id
        self.payload = payload
    }
}

/// 一本帳一列。刪掉的也留著（deletedAt），紀錄才找得到自己屬於哪一本。
@Model
final class StoredLedger {
    @Attribute(.unique) var id: UUID
    var payload: Data

    init(id: UUID, payload: Data) {
        self.id = id
        self.payload = payload
    }
}

/// 存錢一個一列。換一個新的時，舊的標上 deletedAt 留著。
@Model
final class StoredSavings {
    @Attribute(.unique) var id: UUID
    var payload: Data

    init(id: UUID, payload: Data) {
        self.id = id
        self.payload = payload
    }
}

/// 分類的設定整份存一列：改過的名字、自己新增的、顯示哪些、順序。
@Model
final class StoredCategoryBook {
    @Attribute(.unique) var id: UUID
    var payload: Data

    init(id: UUID, payload: Data) {
        self.id = id
        self.payload = payload
    }
}

/// 對帳紀錄一次一列。只會多，不會改。
@Model
final class StoredReconciliation {
    @Attribute(.unique) var id: UUID
    var payload: Data

    init(id: UUID, payload: Data) {
        self.id = id
        self.payload = payload
    }
}

/// 水族館的進度整份存一列（全 app 一份，不分帳本）。
@Model
final class StoredAquarium {
    @Attribute(.unique) var id: UUID
    var payload: Data

    init(id: UUID, payload: Data) {
        self.id = id
        self.payload = payload
    }
}

/// 共用帳本的同步進度，一樣東西一列。
@Model
final class StoredSharedRow {
    /// 帳本編號加那一樣東西的編號。
    @Attribute(.unique) var id: String
    var ledger: UUID
    var key: String
    var payload: Data

    init(ledger: UUID, key: String, payload: Data) {
        id = Self.rowID(ledger, key)
        self.ledger = ledger
        self.key = key
        self.payload = payload
    }

    static func rowID(_ ledger: UUID, _ key: String) -> String { ledger.uuidString + "|" + key }
}

/// 共用帳本其他的進度整份存一列：哪幾本、和誰、iCloud 抓到哪裡。
@Model
final class StoredSharedInfo {
    @Attribute(.unique) var id: UUID
    var payload: Data

    init(id: UUID, payload: Data) {
        self.id = id
        self.payload = payload
    }
}

final class LocalStore {
    private static let bookID = UUID(uuid: (0xBA, 0x1C, 0xA1, 0, 0, 0, 0x40, 0, 0x80, 0, 0, 0, 0, 0, 0, 0))
    private static let aquariumID = UUID(uuid: (0xBA, 0x1C, 0xA1, 0, 0, 0, 0x40, 0, 0x80, 0, 0, 0, 0, 0, 0, 0x02))

    private let container: ModelContainer
    private let context: ModelContext
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(inMemory: Bool) throws {
        // 有了 App Group，SwiftData 預設會改放到共用的資料夾。資料庫留在 App 自己這邊，小工具另外給一份快照。
        // 有了 iCloud 權限，SwiftData 預設會把整個資料庫接去 iCloud，格式不合就打不開。共用帳本自己同步，這裡要關掉。
        let config = ModelConfiguration(
            "Baicai", isStoredInMemoryOnly: inMemory, groupContainer: .none, cloudKitDatabase: .none
        )
        container = try ModelContainer(
            for: StoredTxn.self, StoredBudget.self, StoredCategoryBook.self, StoredFixed.self,
            StoredLedger.self, StoredSavings.self, StoredReconciliation.self, StoredAquarium.self,
            StoredSharedRow.self, StoredSharedInfo.self,
            configurations: config
        )
        context = ModelContext(container)
        context.autosaveEnabled = false
    }

    /// 開 app 時讀全部用。拿去背景跑，自己開一個 context，不佔主執行緒。
    var reader: StoreReader { StoreReader(container: container) }

    func transactions() throws -> [Txn] { try StoreReader.transactions(context, decoder) }
    func budgets() throws -> [Budget] { try StoreReader.budgets(context, decoder) }
    func fixedExpenses() throws -> [FixedExpense] { try StoreReader.fixedExpenses(context, decoder) }
    /// 存過的帳本，刪掉的也在。沒存過「我的帳本」的話這裡沒有它，由 Ledgers.alive 補上。
    func ledgers() throws -> [Ledger] { try StoreReader.ledgers(context, decoder) }
    func savingsGoals() throws -> [SavingsGoal] { try StoreReader.savingsGoals(context, decoder) }
    func reconciliations() throws -> [Reconciliation] { try StoreReader.reconciliations(context, decoder) }
    /// 沒存過就是還沒開始的樣子。
    func aquarium() throws -> AquariumState { try StoreReader.aquarium(context, decoder) }

    func save(_ ledger: Ledger) throws {
        try upsert(ledger)
        try commit()
    }

    /// 存錢：要換新的時，舊的（標好 deletedAt）跟新的一起存，存不成就兩個都不動。
    func save(_ goals: [SavingsGoal]) throws {
        for goal in goals { try upsert(goal) }
        try commit()
    }

    /// 刪一本帳：帳本、那本的紀錄、固定支出、存錢一次存，存不成就全部不動。
    func removeLedger(_ ledger: Ledger, rows: [Txn], fixed: [FixedExpense], goals: [SavingsGoal]) throws {
        do {
            try upsert(ledger)
            for row in rows { try upsert(row) }
            for item in fixed { try upsert(item) }
            for goal in goals { try upsert(goal) }
        } catch {
            context.rollback()
            throw error
        }
        try commit()
    }

    /// 共用帳本收到的：一次存，存不成就全部不動。
    func saveShared(_ items: [SharedItem], book: CategoryBook?, progress: SharedProgress) throws {
        do {
            for item in items {
                switch item {
                case .ledger(let ledger): try upsert(ledger)
                case .txn(let row): try upsert(row)
                case .fixed(let item): try upsert(item)
                case .savings(let goal): try upsert(goal)
                case .budget(let budget):
                    let id = budget.id
                    let payload = try encoder.encode(budget)
                    let query = FetchDescriptor<StoredBudget>(predicate: #Predicate<StoredBudget> { $0.id == id })
                    if let old = try context.fetch(query).first {
                        old.payload = payload
                    } else {
                        context.insert(StoredBudget(id: id, payload: payload))
                    }
                // 分類設定整份存一列，在下面。分帳的結清在同步進度裡（SharedInfo.settlements）。
                case .category, .settlement: break
                }
            }
            if let book {
                let payload = try encoder.encode(book)
                if let row = try context.fetch(FetchDescriptor<StoredCategoryBook>()).first {
                    row.payload = payload
                } else {
                    context.insert(StoredCategoryBook(id: Self.bookID, payload: payload))
                }
            }
            try upsert(progress)
        } catch {
            context.rollback()
            throw error
        }
        try commit()
    }

    /// 只存同步進度。
    func save(_ progress: SharedProgress) throws {
        do {
            try upsert(progress)
        } catch {
            context.rollback()
            throw error
        }
        try commit()
    }

    private func upsert(_ progress: SharedProgress) throws {
        for ledger in progress.forgotten {
            let query = FetchDescriptor<StoredSharedRow>(predicate: #Predicate<StoredSharedRow> { $0.ledger == ledger })
            for row in try context.fetch(query) { context.delete(row) }
        }
        for (ledger, rows) in progress.rows {
            for (key, value) in rows {
                let payload = try encoder.encode(value)
                let id = StoredSharedRow.rowID(ledger, key)
                let query = FetchDescriptor<StoredSharedRow>(predicate: #Predicate<StoredSharedRow> { $0.id == id })
                if let row = try context.fetch(query).first {
                    row.payload = payload
                } else {
                    context.insert(StoredSharedRow(ledger: ledger, key: key, payload: payload))
                }
            }
        }
        let payload = try encoder.encode(progress.info)
        if let row = try context.fetch(FetchDescriptor<StoredSharedInfo>()).first {
            row.payload = payload
        } else {
            context.insert(StoredSharedInfo(id: Self.bookID, payload: payload))
        }
    }

    /// 開 app 時讀回同步進度。沒存過就是空的。
    func sharedProgress() throws -> (info: SharedInfo, states: [SharedLedgerState]) {
        guard let saved = try context.fetch(FetchDescriptor<StoredSharedInfo>()).first else { return (SharedInfo(), []) }
        let info = try decoder.decode(SharedInfo.self, from: saved.payload)
        var rows: [UUID: [String: SharedLedgerState.Row]] = [:]
        for row in try context.fetch(FetchDescriptor<StoredSharedRow>()) {
            // 解不出來的那一列先跳過（裝回舊版時，新版才有的種類）：不能因為一列就讓整個共用停掉。
            guard let value = try? decoder.decode(SharedLedgerState.Row.self, from: row.payload) else { continue }
            rows[row.ledger, default: [:]][row.key] = value
        }
        return (info, info.ledgers.map { SharedLedgerState(header: $0, rows: rows[$0.ledgerId] ?? [:]) })
    }

    /// 離開別人的共用帳本：那本真的從手機上拿掉，不是標成刪掉。
    /// 留著標記的話，之後又加入時會把別人的紀錄一起標成刪掉。ids 是那本裡每一樣東西的編號。
    func purge(_ ids: Set<UUID>) throws {
        do {
            try context.fetch(FetchDescriptor<StoredTxn>()).filter { ids.contains($0.id) }.forEach { context.delete($0) }
            try context.fetch(FetchDescriptor<StoredBudget>()).filter { ids.contains($0.id) }.forEach { context.delete($0) }
            try context.fetch(FetchDescriptor<StoredFixed>()).filter { ids.contains($0.id) }.forEach { context.delete($0) }
            try context.fetch(FetchDescriptor<StoredLedger>()).filter { ids.contains($0.id) }.forEach { context.delete($0) }
            try context.fetch(FetchDescriptor<StoredSavings>()).filter { ids.contains($0.id) }.forEach { context.delete($0) }
            try context.fetch(FetchDescriptor<StoredReconciliation>()).filter { ids.contains($0.id) }
                .forEach { context.delete($0) }
        } catch {
            context.rollback()
            throw error
        }
        try commit()
    }

    /// 對帳：對帳紀錄和補差額的那一筆（有的話）一次存，存不成就兩個都不留。
    func save(_ item: Reconciliation, with row: Txn?) throws {
        do {
            context.insert(StoredReconciliation(id: item.id, payload: try encoder.encode(item)))
            if let row { try upsert(row) }
        } catch {
            context.rollback()
            throw error
        }
        try commit()
    }

    /// 水族館的進度整份換掉。
    func save(_ state: AquariumState) throws {
        let payload = try encoder.encode(state)
        if let row = try context.fetch(FetchDescriptor<StoredAquarium>()).first {
            row.payload = payload
        } else {
            context.insert(StoredAquarium(id: Self.aquariumID, payload: payload))
        }
        try commit()
    }

    /// 沒存過就是預設的樣子。
    func categoryBook() throws -> CategoryBook { try StoreReader.categoryBook(context, decoder) }

    func save(_ book: CategoryBook) throws {
        let payload = try encoder.encode(book)
        if let row = try context.fetch(FetchDescriptor<StoredCategoryBook>()).first {
            row.payload = payload
        } else {
            context.insert(StoredCategoryBook(id: Self.bookID, payload: payload))
        }
        try commit()
    }

    func save(_ items: [Txn]) throws {
        for item in items { try upsert(item) }
        try commit()
    }

    func save(_ item: Txn) throws {
        try upsert(item)
        try commit()
    }

    func save(_ budget: Budget) throws {
        context.insert(StoredBudget(id: budget.id, payload: try encoder.encode(budget)))
        try commit()
    }

    /// 預算視窗一次存好幾筆（整個月的和各分類的）：存不成就一筆都不留。
    func save(_ budgets: [Budget]) throws {
        do {
            for budget in budgets {
                context.insert(StoredBudget(id: budget.id, payload: try encoder.encode(budget)))
            }
        } catch {
            context.rollback()
            throw error
        }
        try commit()
    }

    func save(_ item: FixedExpense) throws {
        try upsert(item)
        try commit()
    }

    func wipe() throws {
        do {
            try context.fetch(FetchDescriptor<StoredTxn>()).forEach { context.delete($0) }
            try context.fetch(FetchDescriptor<StoredBudget>()).forEach { context.delete($0) }
            try context.fetch(FetchDescriptor<StoredCategoryBook>()).forEach { context.delete($0) }
            try context.fetch(FetchDescriptor<StoredFixed>()).forEach { context.delete($0) }
            try context.fetch(FetchDescriptor<StoredLedger>()).forEach { context.delete($0) }
            try context.fetch(FetchDescriptor<StoredSavings>()).forEach { context.delete($0) }
            try context.fetch(FetchDescriptor<StoredReconciliation>()).forEach { context.delete($0) }
            try context.fetch(FetchDescriptor<StoredAquarium>()).forEach { context.delete($0) }
            try context.fetch(FetchDescriptor<StoredSharedRow>()).forEach { context.delete($0) }
            try context.fetch(FetchDescriptor<StoredSharedInfo>()).forEach { context.delete($0) }
        } catch {
            context.rollback()
            throw error
        }
        try commit()
    }

    private func upsert(_ item: Txn) throws {
        let payload = try encoder.encode(item)
        let id = item.id
        var query = FetchDescriptor<StoredTxn>(predicate: #Predicate<StoredTxn> { $0.id == id })
        query.fetchLimit = 1
        if let row = try context.fetch(query).first {
            row.payload = payload
        } else {
            context.insert(StoredTxn(id: id, payload: payload))
        }
    }

    private func upsert(_ item: FixedExpense) throws {
        let payload = try encoder.encode(item)
        let id = item.id
        var query = FetchDescriptor<StoredFixed>(predicate: #Predicate<StoredFixed> { $0.id == id })
        query.fetchLimit = 1
        if let row = try context.fetch(query).first {
            row.payload = payload
        } else {
            context.insert(StoredFixed(id: id, payload: payload))
        }
    }

    private func upsert(_ ledger: Ledger) throws {
        let payload = try encoder.encode(ledger)
        let id = ledger.id
        var query = FetchDescriptor<StoredLedger>(predicate: #Predicate<StoredLedger> { $0.id == id })
        query.fetchLimit = 1
        if let row = try context.fetch(query).first {
            row.payload = payload
        } else {
            context.insert(StoredLedger(id: id, payload: payload))
        }
    }

    private func upsert(_ goal: SavingsGoal) throws {
        let payload = try encoder.encode(goal)
        let id = goal.id
        var query = FetchDescriptor<StoredSavings>(predicate: #Predicate<StoredSavings> { $0.id == id })
        query.fetchLimit = 1
        if let row = try context.fetch(query).first {
            row.payload = payload
        } else {
            context.insert(StoredSavings(id: id, payload: payload))
        }
    }

    private func commit() throws {
        do {
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }
}

/// 開 app 時一次讀到的全部資料。
struct SavedData: @unchecked Sendable {
    var transactions: [Txn]
    var budgets: [Budget]
    var fixed: [FixedExpense]
    var book: CategoryBook
    var ledgers: [Ledger]
    var goals: [SavingsGoal]
    var reconciliations: [Reconciliation]
    var aquarium: AquariumState
}

/// 只讀不寫。ModelContainer 可以跨執行緒，context 不行，所以每次讀都在呼叫的那條執行緒上新開一個。
struct StoreReader: @unchecked Sendable {
    let container: ModelContainer

    func readAll() throws -> SavedData {
        let context = ModelContext(container)
        let decoder = JSONDecoder()
        return SavedData(
            transactions: try Self.transactions(context, decoder),
            budgets: try Self.budgets(context, decoder),
            fixed: try Self.fixedExpenses(context, decoder),
            book: try Self.categoryBook(context, decoder),
            ledgers: try Self.ledgers(context, decoder),
            goals: try Self.savingsGoals(context, decoder),
            reconciliations: try Self.reconciliations(context, decoder),
            aquarium: try Self.aquarium(context, decoder)
        )
    }

    static func transactions(_ context: ModelContext, _ decoder: JSONDecoder) throws -> [Txn] {
        try context.fetch(FetchDescriptor<StoredTxn>()).map { try decoder.decode(Txn.self, from: $0.payload) }
    }

    static func budgets(_ context: ModelContext, _ decoder: JSONDecoder) throws -> [Budget] {
        try context.fetch(FetchDescriptor<StoredBudget>()).map { try decoder.decode(Budget.self, from: $0.payload) }
    }

    static func fixedExpenses(_ context: ModelContext, _ decoder: JSONDecoder) throws -> [FixedExpense] {
        try context.fetch(FetchDescriptor<StoredFixed>())
            .map { try decoder.decode(FixedExpense.self, from: $0.payload) }
            .sorted { $0.createdAt < $1.createdAt }
    }

    static func ledgers(_ context: ModelContext, _ decoder: JSONDecoder) throws -> [Ledger] {
        try context.fetch(FetchDescriptor<StoredLedger>()).map { try decoder.decode(Ledger.self, from: $0.payload) }
    }

    static func savingsGoals(_ context: ModelContext, _ decoder: JSONDecoder) throws -> [SavingsGoal] {
        try context.fetch(FetchDescriptor<StoredSavings>())
            .map { try decoder.decode(SavingsGoal.self, from: $0.payload) }
    }

    static func reconciliations(_ context: ModelContext, _ decoder: JSONDecoder) throws -> [Reconciliation] {
        try context.fetch(FetchDescriptor<StoredReconciliation>())
            .map { try decoder.decode(Reconciliation.self, from: $0.payload) }
    }

    /// 沒存過就是還沒開始的樣子。
    /// 解不出來也當成還沒開始：水族館是蓋在記帳上面的一層，它壞了不能讓整個 app 進「打不開紀錄」不給記帳。
    static func aquarium(_ context: ModelContext, _ decoder: JSONDecoder) throws -> AquariumState {
        guard let row = try context.fetch(FetchDescriptor<StoredAquarium>()).first else { return AquariumState() }
        return (try? decoder.decode(AquariumState.self, from: row.payload)) ?? AquariumState()
    }

    static func categoryBook(_ context: ModelContext, _ decoder: JSONDecoder) throws -> CategoryBook {
        guard let row = try context.fetch(FetchDescriptor<StoredCategoryBook>()).first else { return CategoryBook() }
        return try decoder.decode(CategoryBook.self, from: row.payload).cleaned()
    }
}
