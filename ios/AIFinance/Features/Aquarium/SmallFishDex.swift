import FinanceCore
import Foundation
import Observation

/// 記帳小魚有哪幾種、圖叫什麼名字。一個內建支出分類一種，編號就是分類編號（TxCategory.number）。
enum SmallFishCatalog {
    /// 圖鑑上的一組：組名是分類的分組（吃喝、交通…），裡面是那一組的內建分類。
    struct Group: Identifiable {
        let name: String
        let items: [TxCategory]

        var id: String { name }
    }

    /// 圖鑑上的分組：照記一筆的分組，組裡照目錄順序。只收有魚名的（內建支出分類全部都有）。
    static let groups: [Group] = {
        var list: [Group] = []
        for group in Categories.groups(.expense) {
            let items: [TxCategory] = group.items.filter { category in
                guard let number = category.number else { return false }
                return Words.SmallFish.name(number: number) != nil
            }
            if !items.isEmpty { list.append(Group(name: group.name, items: items)) }
        }
        return list
    }()

    /// 編號 → 內建分類。
    private static let byNumber: [Int: TxCategory] = {
        var table: [Int: TxCategory] = [:]
        for group in groups {
            for category in group.items {
                if let number = category.number { table[number] = category }
            }
        }
        return table
    }()

    /// 這個編號是哪個內建分類。名字是原本的，使用者改過的名字要再問 CategoryBook。
    static func category(number: Int) -> TxCategory? {
        byNumber[number]
    }

    /// 16×16 側面圖在 Assets 裡的名字。
    static func art(number: Int) -> String { "Fish-Small-\(number)" }

    /// 一筆紀錄算哪一種小魚：沒刪掉的支出、分類是內建的。收入、自己加的分類沒有。
    static func number(of row: Txn) -> Int? {
        guard row.type == .expense, row.deletedAt == nil,
              let number = Categories.find(row.categoryId)?.number,
              byNumber[number] != nil
        else { return nil }
        return number
    }
}

/// 遇到過哪幾種記帳小魚（多米 2026-12-22）。
/// 「遇到」＝這本 app 全部帳本裡，記過至少一筆那個分類的支出（固定支出自動記的也算）。遇到了就留著，之後刪掉那筆也不收回。
///
/// 什麼時候算：做法照 AquariumCenter，主畫面出來算一次，之後紀錄變了才再算，不在畫面重畫時掃全部紀錄。
/// 存在 UserDefaults 的只有分類編號：看過提示的那幾個，和「第一次算過了沒」。
/// 第一次算（剛更新到有這個功能的版本）：已經遇到的全部直接記成看過，不跳小卡。
/// 畫面測試資料只放記憶體時（AppConfig.inMemory）不碰 UserDefaults，只記在記憶體，關掉就忘（照 InvoiceLog 的做法）。
@MainActor
@Observable
final class SmallFishDex {
    static let shared = SmallFishDex()

    private enum Key {
        static let seen = "baicai.aquarium.smallFish.seen"
        static let checked = "baicai.aquarium.smallFish.checked"
    }

    /// 遇到過的（分類編號）。圖鑑讀這個。
    private(set) var met: Set<Int> = []
    /// 等著跳小卡的那一種。一次只留一種，新的會蓋掉舊的。
    private(set) var pending: Int?
    /// 有新的要跳就加一。小卡看這個數字變了才動。
    private(set) var pendingSerial: Int = 0

    /// 看過提示的（分類編號）。遇到的每一種最後都會進來，所以也是「曾經遇到過」的紀錄。
    @ObservationIgnored private var seen: Set<Int> = []
    /// 第一次算過了沒。
    @ObservationIgnored private var checked: Bool = false
    @ObservationIgnored private weak var model: LedgerModel?
    @ObservationIgnored private var watching: Bool = false
    /// nil 就是只放記憶體（畫面測試）。不會變的值，本來就不被觀察。
    private let defaults: UserDefaults?

    private init() {
        let store: UserDefaults? = AppConfig.current.inMemory ? nil : UserDefaults.standard
        defaults = store
        if let store {
            let saved: [Int] = store.array(forKey: Key.seen) as? [Int] ?? []
            seen = Set(saved)
            checked = store.bool(forKey: Key.checked)
        }
        met = seen
    }

    var metCount: Int { met.count }

    func hasMet(_ number: Int) -> Bool { met.contains(number) }

    // MARK: - 什麼時候算

    /// 主畫面出來時叫一次：先算一次，之後紀錄變了自己會再算。
    func start(_ model: LedgerModel) {
        self.model = model
        check()
        guard !watching else { return }
        watching = true
        watch(model)
    }

    /// 等紀錄變。onChange 只會叫一次，而且是在值要變之前叫，所以排到這一輪做完再算，算完重新等下一次。
    private func watch(_ model: LedgerModel) {
        withObservationTracking {
            _ = model.allTransactions
        } onChange: {
            Task { @MainActor [weak self, weak model] in
                guard let self, let model else { return }
                self.check()
                self.watch(model)
            }
        }
    }

    /// 算一次：全部紀錄掃一遍，新遇到的記起來；自己動手記的、水族館又開著，就排一張小卡。
    /// 資料讀不出來時不算，免得把壞掉的資料當真。
    func check() {
        guard let model, !model.loadFailed else { return }
        // 每一種最後一筆「自己動手記的」是什麼時候記的。固定支出自動記的也算遇到，但不跳小卡。
        var found: Set<Int> = []
        var manual: [Int: Date] = [:]
        for row in model.allTransactions {
            guard let number = SmallFishCatalog.number(of: row) else { continue }
            found.insert(number)
            guard row.fixed == nil else { continue }
            if let last = manual[number], last >= row.createdAt { continue }
            manual[number] = row.createdAt
        }
        let newly: Set<Int> = found.subtracting(seen)
        let firstTime: Bool = !checked
        if firstTime {
            checked = true
            defaults?.set(true, forKey: Key.checked)
        }
        if !newly.isEmpty {
            seen.formUnion(newly)
            defaults?.set(Array(seen).sorted(), forKey: Key.seen)
        }
        if seen != met { met = seen }
        // 第一次算：以前就記過的一次全收，不跳小卡。水族館關著也不跳，圖鑑照樣記著。
        guard !newly.isEmpty, !firstTime, GameLayer.isOn else { return }
        // 一次只跳一張：好幾種一起新遇到，挑最後記的那一種。
        var latest: Int?
        var latestAt: Date?
        for number in newly.sorted() {
            guard let at = manual[number] else { continue }
            if let best = latestAt, best >= at { continue }
            latest = number
            latestAt = at
        }
        guard let latest else { return }
        pending = latest
        pendingSerial += 1
    }

    // MARK: - 小卡

    /// 小卡要出來了：把等著的拿走。
    func takePending() -> Int? {
        let number: Int? = pending
        pending = nil
        return number
    }

    /// 清除所有資料（Preferences.forget）：遇到的、看過的都清掉，不跳小卡。
    func forget() {
        defaults?.removeObject(forKey: Key.seen)
        defaults?.removeObject(forKey: Key.checked)
        seen = []
        checked = false
        met = []
        pending = nil
    }
}
