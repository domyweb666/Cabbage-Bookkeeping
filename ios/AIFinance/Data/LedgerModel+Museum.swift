import FinanceCore
import Foundation

// 經營水族館（多米 2026-12-23）。規則在 FinanceCore 的 Museum 開頭那幾個檔，這裡只管拿資料、存起來。
// 進度放在 AquariumState.museum，存檔走 updateAquarium（LedgerModel+Reconcile.swift）。
// 記帳不能被這裡弄壞：沒存成就當沒拿到，下次打開 app 會再補。

/// 主畫面「今天沒花錢」那一列的樣子。
enum MuseumNoSpend {
    /// 今天記過帳了，不出現。
    case hidden
    /// 還沒記，可以按。
    case ask
    /// 按過了。
    case done
}

/// 換日的時候員工幫忙做了什麼：售票員代收幾張門票、採購員補了幾份貨；繁殖室生了小魚也記在這裡。都沒有就不會有這一份。
/// day 是換日之後的那一天（今天），隔天就不再提。
struct MuseumStaffReport: Equatable {
    let day: String
    let collected: Int
    let restocked: Int
    /// 繁殖室那天生的小魚（MuseumFish.id），沒生是 nil。
    var born: String?
}

/// 算過的「今天自己記了幾筆」。共用帳本誰記的變了就不能再用。
struct MuseumEntryCache {
    let authors: [UUID: String]
    let count: Int
}

extension LedgerModel {
    /// 館現在的樣子。還沒從舊水族館換的，先給換好的樣子，不存。
    var museum: MuseumState { MuseumUpgrade.museum(aquarium.museum, from: aquarium, on: today) }

    /// 今天來哪一種客人。
    var museumGuest: MuseumGuest { MuseumIncome.guest(on: today, state: museum, days: days) }

    /// 換存檔 → 換日 → 補今天的材料。再叫幾次都一樣。
    func tickMuseum() {
        takeMuseumGains()
        // 存錢存到了送一條魚（LedgerModel+SavingsGift.swift）。
        giveSavingsFish()
    }

    /// 記好一筆之後叫：這次新拿到的材料。水族館關著、今天拿滿了、沒存成都是空的。
    @discardableResult
    func takeMuseumGains() -> [MuseumGain] {
        guard MuseumLayer.isOn, !loadFailed else { return [] }
        // 半夜前打開記一筆、過了半夜才按記下：先換日，這筆才算進今天。
        refreshToday()
        let day = today
        let calendar = days
        let categories = book
        // 共用帳本別人記的不算，跟飼料一樣。
        let rows = myTransactions
        let checks = allReconciliations
        let isUpgrade = aquarium.museum == nil && aquarium.hasStarted
        var gains: [MuseumGain] = []
        var bill: FinanceCore.MuseumBill?
        let saved = updateAquarium { state in
            var next = MuseumUpgrade.museum(state.museum, from: state, on: day)
            // 先換日，把那天的結算單拿回來：售票員代收、採購員補貨要說一句。
            // creditEntries 裡面還會再換一次，那時候已經換過了，不會算兩次。
            bill = MuseumIncome.settleBill(&next, today: day, days: calendar)
            gains = MuseumRules.creditEntries(
                &next, today: day, transactions: rows, reconciliations: checks, days: calendar,
                kindOf: { MuseumKind(category: categories.category(of: $0)) }
            )
            state.museum = next
            // 月結看的是水族館哪天開始的。
            AquariumRules.start(&state, on: day)
        }
        guard saved else { return [] }
        if let bill {
            let restocked = bill.restocked.reduce(0, +)
            if bill.collected > 0 || restocked > 0 || bill.born != nil {
                museumStaffReport = MuseumStaffReport(
                    day: day, collected: bill.collected, restocked: restocked, born: bill.born
                )
            }
        }
        // 玩過舊水族館的人，換過來要看一次改版說明。沒換成的下次再說。
        if isUpgrade { UserDefaults.standard.set(true, forKey: MuseumLayer.welcomeKey) }
        return gains
    }

    /// 改館的進度。規則說不行、沒存成都回 false，館不動。不震動、不跳提示，叫的人自己決定。
    func updateMuseum(_ change: (inout MuseumState) -> Bool) -> Bool {
        guard MuseumLayer.isOn, !loadFailed else { return false }
        takeMuseumGains()
        // 存檔還沒換成就不能改，不然改版說明會被跳過。
        guard aquarium.museum != nil else { return false }
        var next = museum
        guard change(&next) else { return false }
        return updateAquarium { state in state.museum = next }
    }

    /// 收門票，回傳每個缸位各收幾張（空的是 0）。沒得收、沒存成是 nil。
    func collectTickets() -> [Int]? {
        var each: [Int] = []
        let saved = updateMuseum { state in
            guard state.due > 0 else { return false }
            each = MuseumIncome.collect(&state)
            return true
        }
        return saved ? each : nil
    }

    /// 按了「今天沒花錢」，回傳拿到幾份自選材料。今天記過、按過了、沒存成都是 0。
    func takeNoSpendDay() -> Int {
        let day = today
        let calendar = days
        var count = 0
        let saved = updateMuseum { state in
            count = MuseumRules.creditNoSpend(&state, today: day, days: calendar)
            return count > 0
        }
        return saved ? count : 0
    }

    /// 對帳完成：這一週第一次才給自選材料，回傳幾份。沒存成算沒拿到，這一週再對一次還拿得到。
    func creditMuseumReconcile() -> Int {
        let day = today
        let calendar = days
        var count = 0
        let saved = updateMuseum { state in
            count = MuseumRules.creditReconcile(&state, day: day, days: calendar)
            return count > 0
        }
        return saved ? count : 0
    }

    // MARK: - 記一筆之前

    /// 這個分類拿哪一種材料。nil 是自選。
    func museumKind(of category: TxCategory) -> MuseumKind? { MuseumKind(category: category) }

    /// 今天自己記了幾筆。算過就留著，資料變了（changed）才重算。
    var museumEntryCount: Int {
        // 拿現成的時候不會讀到紀錄；先碰一下，資料變了畫面才會跟著重畫。
        _ = allTransactions
        _ = today
        let authors = SharedLedgers.shared.authors
        if let saved = cachedMuseumEntries, saved.authors == authors { return saved.count }
        let made = MuseumRules.entryCount(
            today: today, transactions: myTransactions, reconciliations: allReconciliations, days: days
        )
        cachedMuseumEntries = MuseumEntryCache(authors: authors, count: made)
        return made
    }

    /// 現在再記一筆會拿到幾份材料。水族館關著、今天拿滿了是 0。
    var nextMuseumGain: Int {
        guard MuseumLayer.isOn, !loadFailed else { return 0 }
        return MuseumRules.nextGain(museum, today: today, written: museumEntryCount)
    }

    /// 「今天沒花錢」那一列現在要不要出現。
    var museumNoSpend: MuseumNoSpend {
        guard !loadFailed, museumEntryCount == 0 else { return .hidden }
        let state = museum
        if let current = state.today, current.day == today {
            if current.noSpend { return .done }
            return current.isRecorded ? .hidden : .ask
        }
        // 時鐘倒退到手上那天之前、或已經算過的日子，按了也拿不到。
        if let current = state.today, current.day > today { return .hidden }
        return today > (state.lastDay ?? "") ? .ask : .hidden
    }

    /// 記下這一筆的時間。只有示範（-museumDemo，今天是指定的）才不是真的現在，
    /// 不然那一筆不算今天記的，拿不到材料。
    var museumWrittenAt: Date {
        guard AppConfig.current.museumDemo != nil, let noon = days.date(of: today) else { return Date() }
        let running = ProcessInfo.processInfo.systemUptime.truncatingRemainder(dividingBy: 10_000)
        return noon.addingTimeInterval(10_800 + running)
    }
}
