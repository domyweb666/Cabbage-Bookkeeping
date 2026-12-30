import FinanceCore
import Foundation
import Observation

/// 底部的提示條：記好了、刪掉了、沒存成。
struct Toast: Identifiable, Equatable {
    enum Undo: Equatable {
        /// 復原剛記下的那筆：刪掉它。
        case added(Txn)
        /// 復原剛刪掉的那筆：放回來。
        case deleted(Txn)
        /// 復原剛刪掉的固定支出：放回來。
        case fixedEnded(FixedExpense)
    }

    let id = UUID()
    let message: String
    var undo: Undo?
    /// 記這一筆拿到的水族館材料，主畫面卡片的動畫用。沒拿到是空的。
    var gains: [MuseumGain] = []
}

/// 全部畫面共用的資料與動作。所有數字都從 transactions 當場算出來，不另外存總數。
/// 多帳本：手機上存的是全部帳本的（all 開頭的），畫面、合計、預算、固定支出、分析報表只看目前那一本，
/// 所以 transactions、budgets、fixed 都已經是目前那本的，其他畫面不用知道有幾本帳。
@MainActor
@Observable
final class LedgerModel {
    /// 目前那一本帳的紀錄（含刪掉的）。
    private(set) var transactions: [Txn] = []
    /// 目前那一本帳的預算。
    private(set) var budgets: [Budget] = []
    /// 目前那一本帳的固定支出，刪掉的也在裡面（以前的月份要用）。畫面列的是 activeFixed。
    private(set) var fixed: [FixedExpense] = []
    /// 還在用的帳本，「我的帳本」在最前面。
    private(set) var ledgerList: [Ledger] = [.main]
    /// 目前在哪一本。
    private(set) var currentLedgerId = Ledger.mainID
    /// 目前那本進行中的存錢，沒有就是 nil。
    private(set) var savingsGoal: SavingsGoal?
    /// 存到哪裡了。跟著紀錄重算。
    private(set) var savings: SavingsProgress?
    private(set) var toast: Toast?
    private(set) var today: String
    /// 紀錄、預算、固定支出、分類設定有一樣讀不出來就是 true：不列明細、不匯出、不開放寫入，免得顯示錯的或蓋掉還在的資料。
    private(set) var loadFailed = false
    /// 分類的名字、圖示、顯示哪些、順序。
    var book = CategoryBook()
    /// 明細的每一天。紀錄變了才重排，不在每次重畫時排（效能，2026-11-26）。
    private(set) var sections: [DaySection] = []

    // 全部帳本的資料。畫面拿上面那幾個；LedgerModel+ 開頭的檔（預算、排序、成就）會用到這幾個。
    /// 全部帳本的紀錄。要被觀察：匯出鈕、帳本選單上的金額看的是它。
    var allTransactions: [Txn] = []
    @ObservationIgnored var allBudgets: [Budget] = []
    /// 全部帳本的固定支出、存錢。水族館要看全部帳本的，所以別的檔讀得到、也觀察得到。
    /// 改它們的只有這個檔和收共用帳本的 LedgerModel+Shared.swift。
    var allFixed: [FixedExpense] = []
    /// 存過的帳本，刪掉的也在。
    @ObservationIgnored var savedLedgers: [Ledger] = []
    var allGoals: [SavingsGoal] = []
    /// 對帳紀錄：全部帳本的、目前這本的。水族館的進度全 app 一份。動作在 LedgerModel+Reconcile.swift。
    var allReconciliations: [Reconciliation] = []
    private(set) var reconciliations: [Reconciliation] = []
    private(set) var aquarium = AquariumState()
    /// 最近一次換日，售票員代收了幾張、採購員補了幾份（LedgerModel+Museum.swift）。館那一頁看到會說一句。不存檔。
    var museumStaffReport: MuseumStaffReport?
    /// 帳本選單上每本這個月花多少。紀錄變了就丟掉。
    @ObservationIgnored private var cachedLedgerTotals: [UUID: Int] = [:]

    @ObservationIgnored let store: LocalStore
    /// 資料變了就叫。共用帳本用它找出要送給別人的改動。
    @ObservationIgnored var onChange: (() -> Void)?
    @ObservationIgnored private(set) var days = Days.local
    /// 最後一次給小工具的。一樣就不再送。外層 nil 是還沒送過。
    @ObservationIgnored private var published: WidgetSnapshot??
    /// 算過的數字。紀錄、預算、固定支出、分類、今天有一樣變了就整個丟掉（changed()）。
    /// 一次重畫會問好幾次同一個月，資料沒變就不用每次從頭掃全部紀錄。
    @ObservationIgnored private var reports: [String: MonthReport] = [:]
    @ObservationIgnored private var cachedRecent: [MonthTotal]?
    @ObservationIgnored private var cachedRange: UsualRange??
    @ObservationIgnored private var cachedHome: HomeFigures?
    /// 「如果少花一點」的起點。外層 nil 是還沒算過。
    @ObservationIgnored private var cachedWhatIf: WhatIfBase??
    /// 每週喊價現在是哪個階段（LedgerModel+WeeklyBid.swift）。
    @ObservationIgnored var cachedBid: WeeklyBidCache?
    /// 今天自己記了幾筆（LedgerModel+Museum.swift）。
    @ObservationIgnored var cachedMuseumEntries: MuseumEntryCache?
    /// 自己記過帳的日子（LedgerModel+MuseumLog.swift）。
    @ObservationIgnored var cachedRecordedDays: RecordedDaysCache?

    /// saved 是開 app 時在背景讀好的（AIFinanceApp.load）。讀失敗就是 failure，整個不給記。
    init(store: LocalStore, saved: Result<SavedData, any Error>) {
        self.store = store
        self.today = AppConfig.current.today ?? Days.local.day(of: Date())
        switch saved {
        case .success(let data):
            // 全部讀到才用。分類設定讀不出來時，自訂分類會被算成「其他」，明細和匯出都會錯。
            allTransactions = data.transactions
            allFixed = data.fixed
            allBudgets = data.budgets
            book = data.book
            savedLedgers = data.ledgers
            allGoals = data.goals
            allReconciliations = data.reconciliations
            aquarium = data.aquarium
        case .failure:
            loadFailed = true
        }
        currentLedgerId = Preferences.currentLedger ?? Ledger.mainID
        changed()
        postFixed()
        publish()
    }

    func refreshToday() {
        let now = Days.local
        let day = AppConfig.current.today ?? now.day(of: Date())
        // 日子和時區都沒變就不重排、不重算：開記一筆前會叫一次，重算會讓彈出來那一下頓住。
        guard day != today || now.timeZone != days.timeZone else { return }
        days = now
        today = day
        changed()
        postFixed()
        publish()
    }

    // MARK: - 給畫面用的資料

    var isEmpty: Bool { !transactions.contains { $0.deletedAt == nil } }

    func title(for day: String) -> String {
        days.sectionTitle(for: day, today: today)
    }

    func report(month: String) -> MonthReport {
        let key = days.monthStart(of: month)
        if let saved = reports[key] { return saved }
        let made = Analysis.report(
            month: key, today: today, transactions: transactions, budgets: budgets, book: book, days: days, fixed: fixed
        )
        reports[key] = made
        return made
    }

    /// 記帳頁的本月支出與還能花。只算這兩個數字，不算分析頁的比較。
    var home: HomeFigures {
        if let cachedHome { return cachedHome }
        let made = Analysis.homeFigures(today: today, transactions: transactions, budgets: budgets, fixed: fixed, days: days)
        cachedHome = made
        return made
    }

    var recentMonths: [MonthTotal] {
        if let cachedRecent { return cachedRecent }
        let made = Analysis.recentMonths(today: today, transactions: transactions, days: days)
        cachedRecent = made
        return made
    }

    var monthlyRange: UsualRange? {
        if let cachedRange { return cachedRange }
        let made = Analysis.monthlyRange(today: today, transactions: transactions, days: days, fixed: fixed)
        cachedRange = .some(made)
        return made
    }

    /// 「如果少花一點」的起點：平常每月花多少、每月固定支出、預算、存錢還差多少。
    /// 這個月以前沒有一個有紀錄的完整月份就是 nil，入口不出現。
    var whatIf: WhatIfBase? {
        if let cachedWhatIf { return cachedWhatIf }
        let made = WhatIf.base(
            today: today, transactions: transactions, budgets: budgets, fixed: fixed, book: book, days: days,
            savings: savings
        )
        cachedWhatIf = .some(made)
        return made
    }

    /// 紀錄、預算、固定支出、分類、帳本或今天變了就呼叫：挑出目前那本的，明細重排，算過的數字丟掉。
    func changed() {
        ledgerList = Ledgers.alive(savedLedgers)
        // 上次那本被刪了（或資料壞了），回到第一本。
        if !ledgerList.contains(where: { $0.id == currentLedgerId }) {
            currentLedgerId = ledgerList.first?.id ?? Ledger.mainID
        }
        // 旅行帳本：金額前面的記號跟著這一本換（LedgerModel+Travel.swift）。
        Travel.use(travel)
        let current = currentLedgerId
        transactions = allTransactions.filter { $0.belongs(to: current) }
        budgets = allBudgets.filter { $0.belongs(to: current) }
        fixed = allFixed.filter { $0.belongs(to: current) }
        reconciliations = allReconciliations.filter { $0.belongs(to: current) }
        // 同時存好幾個時，先開始的那一個當主要的（小工具、記帳頁那一條看它）。只有一個時跟以前一樣。
        savingsGoal = SavingsBoard.ordered(in: allGoals, ledger: current).first
        savings = savingsGoal.map { Savings.progress(of: $0, transactions: transactions) }
        cachedLedgerTotals = [:]
        sections = Timeline.sections(from: transactions)
        reports = [:]
        cachedRecent = nil
        cachedRange = nil
        cachedHome = nil
        cachedWhatIf = nil
        cachedBid = nil
        cachedMuseumEntries = nil
        cachedRecordedDays = nil
        onChange?()
    }

    func category(of row: Txn) -> TxCategory { book.category(of: row) }
    func title(of row: Txn) -> String { book.title(of: row) }

    /// 某個月某一類的支出，金額大的在前。
    func expenses(month: String, categoryId: UUID) -> [Txn] {
        let prefix = String(month.prefix(7))
        return transactions
            .filter {
                $0.deletedAt == nil && $0.type == .expense && $0.occurredOn.hasPrefix(prefix)
                    && book.category(of: $0).id == categoryId
            }
            .sorted { $0.amount == $1.amount ? $0.createdAt > $1.createdAt : $0.amount > $1.amount }
    }

    // MARK: - 動作

    /// 新增一筆。成功回傳 true。ledger 是記一筆打開時的那本：打字時加入或離開共用帳本會換本，不能跟著記錯本。
    /// id：手錶送來的帳用手錶給的編號，同一筆才認得出來（Features/Watch/WatchLink.swift）。平常不用給。
    func add(_ fields: TxnFields, to ledger: UUID? = nil, id: UUID = UUID()) -> Bool {
        let target = ledger ?? currentLedgerId
        guard ledgerList.contains(where: { $0.id == target }) else { return false }
        let row = Txn(
            id: id, fields: fields, createdAt: museumWrittenAt, timeZone: days.timeZone.identifier, ledgerId: target
        )
        // 記下去之前有沒有超出預算：這一筆剛好讓它超出的話，震動換成超出的那一下（一個動作只震一次）。
        let wasOver = home.isOver
        guard write(row) else { return false }
        let category = book.category(of: row)
        let total = Analysis.categoryTotal(
            category.id, month: row.occurredOn, transactions: transactions, book: book, days: days
        )
        let inThisMonth = row.occurredOn.hasPrefix(String(today.prefix(7)))
        // 補記以前月份的，不說「這個月共多少」。
        let plain = target == currentLedgerId && (inThisMonth || category.kind == .income)
            ? AnalysisText.saved(category: category, amount: row.amount, monthTotal: total)
            : Words.Ledger.savedEarlier(category, row.amount)
        // 帳已經存好了。材料沒拿到就說原本那一句。
        let gains = takeMuseumGains()
        let message = gains.isEmpty ? plain : Words.MuseumHome.saved(category, row.amount, gains)
        show(Toast(message: message, undo: .added(row), gains: gains))
        Haptics.saved(wentOver: !wasOver && home.isOver)
        return true
    }

    func update(_ row: Txn, with fields: TxnFields) -> Bool {
        let wasOver = home.isOver
        // 畫面開著時，共用帳本的另一個人可能改了或刪了這一筆：照現在的樣子改。
        let now = latest(row)
        guard now.deletedAt == nil || row.deletedAt != nil, hasLedger(row.ledgerKey) else { return false }
        guard write(now.applying(now.editing(fields, openedAs: row.fields), at: Date())) else { return false }
        Haptics.saved(wentOver: !wasOver && home.isOver)
        return true
    }

    func delete(_ row: Txn) {
        guard hasLedger(row.ledgerKey) else { return }
        var gone = latest(row)
        gone.deletedAt = Date()
        if write(gone) {
            Haptics.deleted()
            show(Toast(message: Words.Ledger.deleted(title(of: row)), undo: .deleted(row)))
        }
    }

    func undo(_ toast: Toast) {
        self.toast = nil
        switch toast.undo {
        case .added(let row):
            guard hasLedger(row.ledgerKey) else { return }
            var gone = latest(row)
            gone.deletedAt = Date()
            _ = write(gone)
        case .deleted(let row):
            guard hasLedger(row.ledgerKey) else { return }
            var back = latest(row)
            back.deletedAt = nil
            _ = write(back)
        case .fixedEnded(let item):
            guard hasLedger(item.ledgerKey) else { return }
            if writeFixed(latest(item).resumed()) { postFixed() } else { fail(Words.Failure.saveToast) }
        case nil:
            break
        }
    }

    // 訂預算（setBudget、saveBudgets）搬到 LedgerModel+Budget.swift（2026-12-15）。

    /// 補一段空窗的大概。記在「其他」，日期是那一段的最後一天。
    func addEstimate(range: DayRange, amount: Int) -> Bool {
        let row = Txn(
            fields: TxnFields(
                type: .expense, amount: amount, occurredOn: range.to, categoryId: Categories.named(Words.Ledger.otherCategory).id
            ),
            createdAt: museumWrittenAt, timeZone: days.timeZone.identifier, estimate: range, ledgerId: currentLedgerId
        )
        guard write(row) else { return false }
        let gains = takeMuseumGains()
        let message = gains.isEmpty
            ? Words.Analysis.savedEstimate(amount) : Words.MuseumHome.saved(book.category(of: row), amount, gains)
        show(Toast(message: message, undo: .added(row), gains: gains))
        Haptics.saved()
        return true
    }

    // MARK: - 分類

    /// 改分類的設定。change 回傳 false 代表這個改法不行，什麼都不動。
    /// 先寫進手機，成功了畫面才變；沒存成回傳 false，由畫面跳出說明。
    func changeBook(_ change: (inout CategoryBook) -> Bool) -> Bool {
        guard !loadFailed else { return false }
        var next = book
        guard change(&next) else { return false }
        do {
            try store.save(next)
            book = next
            changed()
            return true
        } catch {
            Haptics.failed()
            return false
        }
    }

    // MARK: - 全部資料

    func deleteAll() -> Bool {
        do {
            try store.wipe()
            // 收據照片和掃過的發票號碼不在資料庫裡，一起清掉。
            try ReceiptPhotos.standard.eraseAll()
            try InvoiceLog.shared.eraseAll()
            allTransactions = []
            allBudgets = []
            allFixed = []
            savedLedgers = []
            allGoals = []
            allReconciliations = []
            aquarium = AquariumState()
            currentLedgerId = Ledger.mainID
            loadFailed = false
            toast = nil
            removeExports()
            book = CategoryBook()
            changed()
            Preferences.reset()
            publish()
            return true
        } catch {
            return false
        }
    }

    /// 匯出 CSV，回傳暫存檔的位置。全部帳本一起匯出，每筆寫是哪一本。
    func exportCSV() throws -> URL {
        let csv = CSVExport.make(transactions: allTransactions, book: book, ledgers: savedLedgers)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(Words.Settings.exportName(today))
        try Data(csv.utf8).write(to: url, options: .atomic)
        return url
    }

    /// 之前匯出留下的暫存檔也一起刪。
    private func removeExports() {
        let files = FileManager.default
        let folder = files.temporaryDirectory
        let names = (try? files.contentsOfDirectory(atPath: folder.path)) ?? []
        for name in names where name.hasSuffix(".csv") {
            try? files.removeItem(at: folder.appendingPathComponent(name))
        }
    }

    func write(_ row: Txn) -> Bool {
        guard !loadFailed else {
            fail(Words.Failure.loadToast)
            return false
        }
        do {
            try store.save(row)
        } catch {
            fail(Words.Failure.saveToast)
            return false
        }
        if let i = allTransactions.firstIndex(where: { $0.id == row.id }) {
            allTransactions[i] = row
        } else {
            allTransactions.append(row)
        }
        changed()
        publish()
        return true
    }

    /// 小工具看的那一份。讀不出來的時候給空的，免得它一直顯示舊的數字。
    func publish() {
        let next = loadFailed
            ? nil
            : WidgetSnapshot(
                today: today, transactions: transactions, budgets: budgets, fixed: fixed, savings: savings,
                sign: travel?.currency.sign
            )
        if let last = published, last == next { return }
        // 這次開 app 第一次送才去比檔案：上次關 app 前寫的可能一模一樣，就不用叫小工具重畫。
        // 之後只要跟自己記得的不一樣，檔案一定也不一樣（只有這裡在寫），直接寫。
        let firstTime = published == nil
        published = .some(next)
        WidgetBridge.publish(next, compareWithFile: firstTime)
    }

    /// 不能復原的一句話，例如「已複製版本資訊」。
    func notice(_ message: String) {
        show(Toast(message: message))
    }

    func fail(_ message: String) {
        Haptics.failed()
        show(Toast(message: message))
    }

    func show(_ toast: Toast) {
        self.toast = toast
        Task { [id = toast.id] in
            try? await Task.sleep(nanoseconds: AppConfig.current.toastSeconds * 1_000_000_000)
            if self.toast?.id == id { self.toast = nil }
        }
    }

    // MARK: - 固定支出

    /// 還在用的。每月的照幾號排，每年的照月日排。
    func activeFixed(isYearly: Bool) -> [FixedExpense] {
        fixed.filter { $0.endedOn == nil && $0.schedule.isYearly == isYearly }
            .sorted { ($0.schedule.order, $0.createdAt) < ($1.schedule.order, $1.createdAt) }
    }

    var activeFixedCount: Int { fixed.filter { $0.endedOn == nil }.count }

    func category(of item: FixedExpense) -> TxCategory {
        let other = Categories.named(Words.Ledger.otherCategory)
        return book.find(item.categoryId) ?? book.find(other.id) ?? other
    }

    func title(of item: FixedExpense) -> String {
        item.note.isEmpty ? category(of: item).name : item.note
    }

    /// 下一次會記在哪天。這一期記過了就看下一期。
    func nextDue(of item: FixedExpense) -> String? {
        let posted = Set(transactions.compactMap { $0.fixed?.itemId == item.id ? $0.fixed?.period : nil })
        var day = today
        for _ in 0..<3 {
            guard let due = item.nextDue(from: day, days: days) else { return nil }
            if !posted.contains(String(due.prefix(item.schedule.isYearly ? 4 : 7))) { return due }
            day = days.adding(days: 1, to: due)
        }
        return nil
    }

    func addFixed(_ fields: FixedFields) -> Bool {
        let item = FixedExpense(fields: fields, startsOn: today, createdAt: Date(), ledgerId: currentLedgerId)
        guard writeFixed(item) else { return false }
        Haptics.saved()
        // 到期日就是今天的，現在就記。
        postFixed()
        return true
    }

    func updateFixed(_ item: FixedExpense, with fields: FixedFields) -> Bool {
        let now = latest(item)
        guard now.endedOn == nil, hasLedger(item.ledgerKey) else { return false }
        guard writeFixed(now.applying(now.editing(fields, openedAs: item.fields), on: today)) else { return false }
        Haptics.saved()
        postFixed()
        return true
    }

    /// 刪掉之後不再記，記過的不動。
    func endFixed(_ item: FixedExpense) {
        guard hasLedger(item.ledgerKey), writeFixed(latest(item).ended(on: today)) else {
            fail(loadFailed ? Words.Failure.loadToast : Words.Failure.saveToast)
            return
        }
        Haptics.deleted()
        show(Toast(message: Words.Ledger.deleted(title(of: item)), undo: .fixedEnded(item)))
    }

    private func writeFixed(_ item: FixedExpense) -> Bool {
        guard !loadFailed else { return false }
        do {
            try store.save(item)
        } catch {
            return false
        }
        if let i = allFixed.firstIndex(where: { $0.id == item.id }) {
            allFixed[i] = item
        } else {
            allFixed.append(item)
        }
        changed()
        publish()
        return true
    }

    /// 把到期的固定支出記下來，每一本帳的都記（記在各自那本）。一次全部存，存不成就一筆都不記，下次打開再試。
    private func postFixed() {
        guard !loadFailed else { return }
        let rows = FixedPlan.due(items: allFixed, transactions: allTransactions, today: today, days: days, now: Date())
        guard !rows.isEmpty else { return }
        do {
            try store.save(rows)
        } catch {
            fail(Words.Failure.saveToast)
            return
        }
        allTransactions += rows
        changed()
        publish()
        // 提示條只講目前這本的，別本的打開那本時明細裡就有。
        let names = rows.filter { $0.belongs(to: currentLedgerId) }.map { (title: title(of: $0), amount: $0.amount) }
        if let message = AnalysisText.posted(names) { show(Toast(message: message)) }
    }
}

// MARK: - 帳本

extension LedgerModel {
    var currentLedger: Ledger {
        ledgerList.first { $0.id == currentLedgerId } ?? ledgerList.first ?? .main
    }

    /// 水族館的進度存進手機之後才換（只給 LedgerModel+Reconcile.swift 的 updateAquarium 叫）。
    func adoptAquarium(_ next: AquariumState) { aquarium = next }

    /// 全部帳本裡有沒有還在的紀錄（匯出用，匯出是全部帳本一起）。
    var hasAnyRecord: Bool { allTransactions.contains { $0.deletedAt == nil } }

    /// 只有一本時，記帳頁不出現換帳本那顆，畫面跟以前一樣。
    var hasManyLedgers: Bool { ledgerList.count > 1 }

    /// 那一本這個月花多少（帳本選單、帳本清單用）。
    func monthExpense(of ledger: UUID) -> Int {
        if let saved = cachedLedgerTotals[ledger] { return saved }
        let month = String(today.prefix(7))
        let total = allTransactions
            .filter { $0.deletedAt == nil && $0.type == .expense && $0.belongs(to: ledger) && $0.occurredOn.hasPrefix(month) }
            .reduce(0) { $0 + $1.amount }
        cachedLedgerTotals[ledger] = total
        return total
    }

    /// 那一本還有幾筆紀錄（刪帳本前的確認用）。
    func recordCount(of ledger: UUID) -> Int {
        allTransactions.filter { $0.deletedAt == nil && $0.belongs(to: ledger) }.count
    }

    func ledgerProblem(_ name: String, excluding id: UUID?) -> Ledgers.Problem? {
        Ledgers.problem(with: name, in: savedLedgers, excluding: id)
    }

    /// 換到另一本。月份、總額、明細、預算、固定支出、存錢、小工具一起換。
    func switchLedger(to id: UUID) {
        guard id != currentLedgerId, ledgerList.contains(where: { $0.id == id }) else { return }
        moveTo(id)
        changed()
        publish()
        Haptics.selected()
    }

    /// 新增一本並換過去。名字不能用或沒存成回傳 false。
    func addLedger(name: String, color: LedgerColor) -> Bool {
        guard !loadFailed, ledgerProblem(name, excluding: nil) == nil else { return false }
        let ledger = Ledger(name: name, color: color, createdAt: Date())
        do {
            try store.save(ledger)
        } catch {
            Haptics.failed()
            return false
        }
        upsertLedger(ledger)
        moveTo(ledger.id)
        changed()
        publish()
        Haptics.saved()
        return true
    }

    func updateLedger(_ ledger: Ledger, name: String, color: LedgerColor) -> Bool {
        guard !loadFailed, ledgerProblem(name, excluding: ledger.id) == nil else { return false }
        guard let now = ledgerList.first(where: { $0.id == ledger.id }) else { return false }
        let next = now.renamed(name == ledger.name ? now.name : name, color: color == ledger.color ? now.color : color)
        do {
            try store.save(next)
        } catch {
            Haptics.failed()
            return false
        }
        upsertLedger(next)
        changed()
        Haptics.saved()
        return true
    }

    /// 刪一本帳：那本的紀錄、固定支出、存錢跟著刪（留在手機上、不再顯示，跟刪單筆一樣）。
    /// 最後一本不能刪。一次存，存不成就全部不動。
    func deleteLedger(_ ledger: Ledger) -> Bool {
        guard !loadFailed, ledgerList.count > 1, ledgerList.contains(where: { $0.id == ledger.id }) else { return false }
        let now = Date()
        var gone = ledger
        gone.deletedAt = now
        let rows = allTransactions.filter { $0.deletedAt == nil && $0.belongs(to: ledger.id) }.map { row -> Txn in
            var copy = row
            copy.deletedAt = now
            return copy
        }
        let items = allFixed.filter { $0.endedOn == nil && $0.belongs(to: ledger.id) }.map { $0.ended(on: today) }
        let goals = allGoals.filter { $0.deletedAt == nil && $0.belongs(to: ledger.id) }.map { goal -> SavingsGoal in
            var copy = goal
            copy.deletedAt = now
            return copy
        }
        do {
            try store.removeLedger(gone, rows: rows, fixed: items, goals: goals)
        } catch {
            fail(Words.Failure.saveToast)
            return false
        }
        upsertLedger(gone)
        let rowsById = Dictionary(uniqueKeysWithValues: rows.map { ($0.id, $0) })
        allTransactions = allTransactions.map { rowsById[$0.id] ?? $0 }
        let itemsById = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })
        allFixed = allFixed.map { itemsById[$0.id] ?? $0 }
        let goalsById = Dictionary(uniqueKeysWithValues: goals.map { ($0.id, $0) })
        allGoals = allGoals.map { goalsById[$0.id] ?? $0 }
        if currentLedgerId == ledger.id {
            moveTo(ledgerList.first { $0.id != ledger.id }?.id ?? Ledger.mainID)
        }
        changed()
        publish()
        Haptics.deleted()
        show(Toast(message: Words.Ledger.deleted(ledger.name)))
        return true
    }

    func moveTo(_ id: UUID) {
        currentLedgerId = id
        Preferences.currentLedger = id
        // 上一本的「復原」不帶到這本來。
        toast = nil
    }

    private func upsertLedger(_ ledger: Ledger) {
        if let i = savedLedgers.firstIndex(where: { $0.id == ledger.id }) {
            savedLedgers[i] = ledger
        } else {
            savedLedgers.append(ledger)
        }
    }
}

private extension FixedSchedule {
    /// 排序用。
    var order: Int {
        switch self {
        case .monthly(let day): return day
        case .yearly(let month, let day): return month * 100 + day
        }
    }
}
