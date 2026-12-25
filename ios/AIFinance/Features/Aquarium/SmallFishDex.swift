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

/// 等著跳小卡的那一種：第一次遇到，或第一次遇到牠的稀有色。
struct SmallFishNews: Equatable {
    /// 分類編號。
    let number: Int
    /// true 是第一次遇到稀有色。
    let isRare: Bool
}

/// 遇到過哪幾種記帳小魚、哪幾種遇過稀有色、每一種累積記了幾筆（多米 2026-12-22）。
/// 「遇到」＝這本 app 全部帳本裡，記過至少一筆那個分類的支出（固定支出自動記的也算）。遇到了就留著，之後刪掉那筆也不收回。
/// 稀有色也一樣：記過的那一類裡有一筆是稀有色（SmallFishRules.isRare）就算遇過，留著不收回。
/// 幾筆是現在還在的支出（刪掉的不算），圖鑑的格子寫這個數字。
///
/// 什麼時候算：做法照 AquariumCenter，主畫面出來算一次，之後紀錄變了才再算，不在畫面重畫時掃全部紀錄。
/// 存在 UserDefaults 的只有分類編號：看過提示的那幾個、看過稀有色提示的那幾個，和兩個「第一次算過了沒」。
/// 第一次算（剛更新到有這個功能的版本）：已經遇到的全部直接記成看過，不跳小卡。稀有色另外記一次「第一次」。
/// 畫面測試資料只放記憶體時（AppConfig.inMemory）不碰 UserDefaults，只記在記憶體，關掉就忘（照 InvoiceLog 的做法）。
@MainActor
@Observable
final class SmallFishDex {
    static let shared = SmallFishDex()

    private enum Key {
        static let seen = "baicai.aquarium.smallFish.seen"
        static let checked = "baicai.aquarium.smallFish.checked"
        static let rareSeen = "baicai.aquarium.smallFish.rareSeen"
        static let rareChecked = "baicai.aquarium.smallFish.rareChecked"
    }

    /// 全部紀錄掃一遍數到的東西。
    private struct Scan {
        /// 記過的（分類編號）。
        var found: Set<Int> = []
        /// 每一種現在有幾筆。
        var counts: [Int: Int] = [:]
        /// 每一種最後一筆「自己動手記的」是什麼時候記的。固定支出自動記的也算遇到，但不跳小卡。
        var manual: [Int: Date] = [:]
        /// 有稀有色的（分類編號）。
        var rare: Set<Int> = []
        /// 每一種最後一筆「自己動手記的稀有色」是什麼時候記的。
        var manualRare: [Int: Date] = [:]
    }

    /// 遇到過的（分類編號）。圖鑑讀這個。
    private(set) var met: Set<Int> = []
    /// 遇過稀有色的（分類編號）。圖鑑讀這個。
    private(set) var rareMet: Set<Int> = []
    /// 每一種累積記了幾筆（分類編號 → 筆數）。
    private(set) var counts: [Int: Int] = [:]
    /// 等著跳小卡的那一種。一次只留一種，新的會蓋掉舊的。
    private(set) var pending: SmallFishNews?
    /// 有新的要跳就加一。小卡看這個數字變了才動。
    private(set) var pendingSerial: Int = 0

    /// 看過提示的（分類編號）。遇到的每一種最後都會進來，所以也是「曾經遇到過」的紀錄。
    @ObservationIgnored private var seen: Set<Int> = []
    /// 看過稀有色提示的（分類編號）。
    @ObservationIgnored private var rareSeen: Set<Int> = []
    /// 第一次算過了沒。
    @ObservationIgnored private var checked: Bool = false
    /// 稀有色第一次算過了沒。
    @ObservationIgnored private var rareChecked: Bool = false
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
            let savedRare: [Int] = store.array(forKey: Key.rareSeen) as? [Int] ?? []
            rareSeen = Set(savedRare)
            rareChecked = store.bool(forKey: Key.rareChecked)
        }
        met = seen
        rareMet = rareSeen
    }

    var metCount: Int { met.count }

    var rareCount: Int { rareMet.count }

    func hasMet(_ number: Int) -> Bool { met.contains(number) }

    func hasMetRare(_ number: Int) -> Bool { rareMet.contains(number) }

    /// 這一種累積記了幾筆。
    func count(_ number: Int) -> Int { counts[number] ?? 0 }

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

    /// 算一次：全部紀錄掃一遍，新遇到的、新遇到稀有色的記起來，每一種幾筆也更新；
    /// 自己動手記的、水族館又開著，就排一張小卡。
    /// 資料讀不出來時不算，免得把壞掉的資料當真。
    func check() {
        guard let model, !model.loadFailed else { return }
        let scan: Scan = Self.scan(model.myTransactions)
        if scan.counts != counts { counts = scan.counts }

        let newly: Set<Int> = scan.found.subtracting(seen)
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

        let newlyRare: Set<Int> = scan.rare.subtracting(rareSeen)
        let rareFirstTime: Bool = !rareChecked
        if rareFirstTime {
            rareChecked = true
            defaults?.set(true, forKey: Key.rareChecked)
        }
        if !newlyRare.isEmpty {
            rareSeen.formUnion(newlyRare)
            defaults?.set(Array(rareSeen).sorted(), forKey: Key.rareSeen)
        }
        if rareSeen != rareMet { rareMet = rareSeen }

        // 水族館關著不跳，圖鑑照樣記著。
        guard GameLayer.isOn else { return }
        // 第一次算：以前就記過的一次全收，不跳小卡。稀有色也是。
        let plain: SmallFishLatest? = firstTime ? nil : Self.latest(of: newly, in: scan.manual)
        // 新的館還沒有稀有色的圖，不提。
        let skipsRare: Bool = rareFirstTime || MuseumLayer.isOn
        let rare: SmallFishLatest? = skipsRare ? nil : Self.latest(of: newlyRare, in: scan.manualRare)
        guard let news = Self.pick(plain: plain, rare: rare) else { return }
        pending = news
        pendingSerial += 1
    }

    /// 全部紀錄掃一遍。
    private static func scan(_ rows: [Txn]) -> Scan {
        var scan = Scan()
        for row in rows {
            guard let number = SmallFishCatalog.number(of: row) else { continue }
            let isRare: Bool = SmallFishRules.isRare(row)
            let isManual: Bool = row.fixed == nil
            scan.found.insert(number)
            scan.counts[number] = (scan.counts[number] ?? 0) + 1
            if isRare { scan.rare.insert(number) }
            if isManual { scan.manual[number] = later(scan.manual[number], row.createdAt) }
            if isManual, isRare { scan.manualRare[number] = later(scan.manualRare[number], row.createdAt) }
        }
        return scan
    }

    /// 兩個時間裡比較晚的那個。
    private static func later(_ old: Date?, _ new: Date) -> Date {
        guard let old, old >= new else { return new }
        return old
    }

    /// 一次只跳一張：好幾種一起新遇到，挑最後記的那一種。沒有一種是自己動手記的就回 nil。
    private static func latest(of numbers: Set<Int>, in manual: [Int: Date]) -> SmallFishLatest? {
        var best: SmallFishLatest?
        for number in numbers.sorted() {
            guard let at = manual[number] else { continue }
            if let best, best.at >= at { continue }
            best = SmallFishLatest(number: number, at: at)
        }
        return best
    }

    /// 第一次遇到和第一次遇到稀有色都有：挑比較晚記的；同一筆（一樣晚）就說稀有色那一張。
    private static func pick(plain: SmallFishLatest?, rare: SmallFishLatest?) -> SmallFishNews? {
        if let rare {
            if let plain, plain.at > rare.at {
                return SmallFishNews(number: plain.number, isRare: false)
            }
            return SmallFishNews(number: rare.number, isRare: true)
        }
        if let plain {
            return SmallFishNews(number: plain.number, isRare: false)
        }
        return nil
    }

    // MARK: - 小卡

    /// 小卡要出來了：把等著的拿走。
    func takePending() -> SmallFishNews? {
        let news: SmallFishNews? = pending
        pending = nil
        return news
    }

    /// 清除所有資料（Preferences.forget）：遇到的、看過的、稀有色都清掉，不跳小卡。
    func forget() {
        defaults?.removeObject(forKey: Key.seen)
        defaults?.removeObject(forKey: Key.checked)
        defaults?.removeObject(forKey: Key.rareSeen)
        defaults?.removeObject(forKey: Key.rareChecked)
        seen = []
        checked = false
        met = []
        rareSeen = []
        rareChecked = false
        rareMet = []
        counts = [:]
        pending = nil
    }
}

/// 某一種最後一筆自己動手記的是什麼時候。
private struct SmallFishLatest {
    let number: Int
    let at: Date
}
