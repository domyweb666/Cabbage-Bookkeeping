import FinanceCore
import Foundation

// 旅行帳本（多米 2026-12-25）：一本帶著「哪一國的錢、匯率多少」的帳本。算法在 FinanceCore 的 Travel.swift。
// - 這一本裡的金額就是當地的錢，紀錄的格式跟別本一樣，預算、分析、分帳都照當地的錢算。
// - 換到這一本時，金額前面的記號跟著換（changed() 裡的 Travel.use），所以別的畫面不用知道有這件事。
// - 不是「現在這一本」的地方（帳本清單、換帳本的選單、固定支出提醒、分帳）不能看那個記號，要用這裡的 moneyText。

/// 旅行帳本主畫面那幾個數字。
struct TravelFigures: Equatable {
    let money: TravelMoney
    /// 這個月的支出約合台幣多少。
    let monthTWD: Int
    /// 整本的支出：當地的、約合台幣的。
    let wholeLocal: Int
    let wholeTWD: Int
}

extension LedgerModel {
    /// 目前這一本用的外國錢。一般的帳本是 nil。
    var travel: TravelMoney? { currentLedger.validTravel }

    /// 那一本用的外國錢。一般的帳本、找不到的都是 nil。
    func travel(of ledger: UUID) -> TravelMoney? {
        ledgerList.first { $0.id == ledger }?.validTravel
    }

    /// 這一筆約合台幣多少。一般帳本的就是原本的金額。照金額大小決定東西的地方（記帳小魚的大小）用這個比。
    func twdValue(of row: Txn) -> Int {
        travel(of: row.ledgerKey)?.twd(row.amount) ?? row.amount
    }

    /// 那一本的金額怎麼寫：旅行帳本「¥1,200」，其他「NT$1,200」。不看現在開著哪一本。
    func moneyText(_ amount: Int, of ledger: UUID) -> String {
        guard let money = travel(of: ledger) else { return Money.twd(amount) }
        return money.currency.sign + Money.grouped(amount)
    }

    /// 帳本清單上每本下面那一行：「這個月 NT$3,200」；旅行帳本是「這個月 ¥12,000，約 NT$2,520」。
    func monthSpentLine(_ ledger: Ledger) -> String {
        let spent = monthExpense(of: ledger.id)
        let local = moneyText(spent, of: ledger.id)
        guard let money = travel(of: ledger.id) else { return Words.Trip.monthSpent(local) }
        return Words.Trip.monthSpent(local, twd: money.twd(spent))
    }

    /// 換帳本的選單上每本右邊的金額。選單很窄，只寫這一本自己的錢。
    func monthSpentShort(_ ledger: Ledger) -> String {
        moneyText(monthExpense(of: ledger.id), of: ledger.id)
    }

    /// 主畫面總額卡下面那幾個數字。不是旅行帳本就是 nil。
    var travelFigures: TravelFigures? {
        guard let money = travel else { return nil }
        let whole = Travel.spent(transactions, money: money)
        return TravelFigures(
            money: money, monthTWD: money.twd(home.expense), wholeLocal: whole.local, wholeTWD: whole.twd
        )
    }

    /// 開一本旅行帳本並換過去。名字不能用或沒存成回傳 false。
    func addTravelLedger(name: String, color: LedgerColor, money: TravelMoney) -> Bool {
        guard !loadFailed, money.isValid, ledgerProblem(name, excluding: nil) == nil else { return false }
        let ledger = Ledger(name: name, color: color, createdAt: Date()).withTravel(money)
        do {
            try store.save(ledger)
        } catch {
            Haptics.failed()
            return false
        }
        savedLedgers.append(ledger)
        moveTo(ledger.id)
        changed()
        publish()
        Haptics.saved()
        return true
    }

    /// 改匯率。記下的當地金額不動，約合台幣的數字當場跟著重算。共用的那一本會跟著同步給一起記的人。
    /// 匯率不能用、不是旅行帳本、沒存成回傳 false。
    func updateTravelRate(of id: UUID, rateMicros: Int) -> Bool {
        guard !loadFailed, let place = savedLedgers.firstIndex(where: { $0.id == id && $0.deletedAt == nil }),
              let old = savedLedgers[place].validTravel, let next = old.rated(rateMicros)
        else { return false }
        guard next != old else { return true }
        let ledger = savedLedgers[place].withTravel(next)
        do {
            try store.save(ledger)
        } catch {
            Haptics.failed()
            return false
        }
        savedLedgers[place] = ledger
        changed()
        publish()
        Haptics.saved()
        return true
    }
}

extension Ledger {
    /// 這一本用的外國錢。匯率壞掉的（存檔壞了）當成一般的帳本，不換算。
    var validTravel: TravelMoney? {
        guard let money = travel, money.isValid else { return nil }
        return money
    }
}
