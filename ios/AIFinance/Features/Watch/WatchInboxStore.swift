import FinanceCore
import Foundation

/// 手錶送來的帳，收到就先存在手機上，之後才記進帳本。
/// 手錶的資料是在背景執行緒送到的，那時帳本可能還沒讀好（app 是被手錶叫醒的），所以要先存起來；
/// 存好才算收到，app 這時被關掉也不會掉。防重複的規則在 FinanceCore 的 WatchInbox。
final class WatchInboxStore: @unchecked Sendable {
    static let storageKey = "baicai.watchInbox"

    private let lock = NSLock()
    /// 畫面測試不存，每次都從頭。
    private let defaults: UserDefaults?
    private var inbox: WatchInbox

    init(defaults: UserDefaults?) {
        self.defaults = defaults
        let saved = defaults?.data(forKey: Self.storageKey)
        inbox = saved.flatMap { try? JSONDecoder().decode(WatchInbox.self, from: $0) } ?? WatchInbox()
    }

    /// 還沒記進帳本的，照收到的順序。
    var waiting: [WatchEntry] {
        lock.lock()
        defer { lock.unlock() }
        return inbox.waiting
    }

    /// 收下一筆並存好。同一筆再送來不收。
    @discardableResult
    func receive(_ entry: WatchEntry) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard inbox.receive(entry) else { return false }
        save()
        return true
    }

    /// 這一筆記進帳本了。
    func finish(_ id: UUID) {
        lock.lock()
        defer { lock.unlock() }
        inbox.finish(id)
        save()
    }

    /// 清除所有資料：等著的、記過的編號都清掉。
    func forget() {
        lock.lock()
        defer { lock.unlock() }
        inbox = WatchInbox()
        defaults?.removeObject(forKey: Self.storageKey)
    }

    private func save() {
        guard let defaults, let data = try? JSONEncoder().encode(inbox) else { return }
        defaults.set(data, forKey: Self.storageKey)
    }
}
