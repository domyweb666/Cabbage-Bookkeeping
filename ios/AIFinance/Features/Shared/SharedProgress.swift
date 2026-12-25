import FinanceCore
import Foundation

/// 共用帳本的進度，除了每一樣東西各自的那幾列。跟帳放在同一個資料庫，才能一次存。
struct SharedInfo: Codable {
    /// 一本放在誰的 iCloud。
    struct Place: Codable {
        let isOwner: Bool
        let zoneOwner: String
    }

    /// 每一本，不含裡面的東西。
    var ledgers: [SharedLedgerState] = []
    /// 已經離開、但還沒跟 iCloud 說成的。
    var leaving: [UUID: Place] = [:]
    /// 停止共用之後還留在手機上的，哪幾筆是別人記的。
    var pastAuthors: [UUID: String] = [:]
    /// 同步的是哪一個 iCloud 帳號。
    var user: String?
    /// 上次存的是哪一版 app。
    var build: String?
    /// iCloud 抓到哪裡：自己開的、別人的。
    var ownEngine: Data?
    var joinedEngine: Data?
    /// 分帳按過的結清，收回的也在。舊的存檔沒有這一欄，所以是可以沒有的。
    var settlements: [SplitSettlement]?
}

/// 一次要存的進度。
struct SharedProgress {
    let info: SharedInfo
    let rows: [UUID: [String: SharedLedgerState.Row]]
    /// 這幾本的列先全部清掉。
    let forgotten: Set<UUID>
}
