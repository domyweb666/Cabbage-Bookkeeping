import FinanceCore
import Foundation

/// 旅行帳本的假資料（-travelDemo，要配 -memoryStore 或 -demo）：多一本「東京五天」，日圓，1 日圓 = 0.21 台幣，
/// 裡面三筆今天的支出：飲食 1,200、交通 480、購物 5,000，一共 6,680 日圓，約 NT$1,403。
/// 打開 app 還是停在「我的帳本」，要看就到帳本清單換過去。Debug 版才認，Release 版一律當沒看到。
enum TravelDemo {
    static let name = "東京五天"
    static let code = "JPY"
    static let rateMicros = 210_000
    /// 固定的編號，每次跑都一樣。
    static let ledgerID = UUID(uuid: (0xBA, 0x1C, 0xA1, 0, 0, 0, 0x40, 0, 0x80, 0, 0, 0, 0, 0, 0x07, 0x01))

    static let isOn: Bool = {
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains("-travelDemo")
        #else
        return false
        #endif
    }()

    /// 開 app 讀資料之前放進去。只放進記憶體的資料庫，不會動到手機上真的紀錄。
    static func seed(_ store: LocalStore, config: AppConfig) {
        guard isOn, config.inMemory, let money = TravelMoney(code: code, rateMicros: rateMicros) else { return }
        let days = Days.local
        let today = config.today ?? days.day(of: Date())
        let base = days.date(of: today) ?? Date(timeIntervalSince1970: 0)
        let ledger = Ledger(id: ledgerID, name: name, color: .blue, createdAt: base).withTravel(money)
        let bills: [(String, Int)] = [("飲食", 1_200), ("交通", 480), ("購物", 5_000)]
        var rows: [Txn] = []
        for (index, bill) in bills.enumerated() {
            let category = Categories.named(bill.0)
            rows.append(Txn(
                fields: TxnFields(type: category.kind, amount: bill.1, occurredOn: today, categoryId: category.id),
                createdAt: base.addingTimeInterval(Double(index + 1) * 60), timeZone: days.timeZone.identifier,
                ledgerId: ledgerID
            ))
        }
        try? store.save(ledger)
        try? store.save(rows)
    }
}
