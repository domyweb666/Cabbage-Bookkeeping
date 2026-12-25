import Foundation
import Observation
import WatchConnectivity
import WatchKit

/// 手錶這一邊的狀態：手機送來的那一包、還有幾筆沒送到手機。
/// 手錶不碰資料庫：記一筆就是把金額和分類交給系統排隊，手機沒在旁邊也會留著，之後送到。
/// 兩包資料的型別在 FinanceCore 的 WatchPayload.swift（那個檔直接編進這個 target）。
@MainActor
@Observable
final class WatchStore {
    static let shared = WatchStore()

    /// 現在該顯示哪一種畫面。
    enum Status: Equatable {
        /// 還沒收到手機送來的資料。
        case waiting
        /// 手機送來的這支手錶 app 讀不懂。
        case needsUpdate
        /// 還沒買完整版。
        case locked
        case ready
    }

    /// 手機最後送來的那一包。系統會留著，重開手錶 app 也讀得到。
    private(set) var context: WatchContext?
    /// 記了、還沒送到手機的筆數。
    private(set) var pending = 0

    /// WCSession 只弱參考它的 delegate，這裡要留著。
    @ObservationIgnored private var receiver = WatchSessionReceiver()
    /// 連線還沒準備好時記的（剛打開的那一瞬間），準備好就交出去。
    @ObservationIgnored private var backlog: [WatchEntry] = []

    private init() {}

    var status: Status {
        guard let context else { return .waiting }
        guard context.isReadable else { return .needsUpdate }
        guard context.isUnlocked else { return .locked }
        // 買了但一個分類都沒有（手機那邊把支出分類全收起來了）：沒辦法記，請他回手機看。
        return context.categories.isEmpty ? .waiting : .ready
    }

    /// 開 app 時叫一次。
    func start() {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        session.delegate = receiver
        session.activate()
    }

    /// 連線好了、回到前景、有一筆送完了：把手上的對一次。
    func sync() {
        let session = WCSession.default
        guard session.activationState == .activated else { return }
        for entry in backlog { send(entry, on: session) }
        backlog = []
        if let latest = WatchWire.context(from: session.receivedApplicationContext) { context = latest }
        count(session)
    }

    /// 手機剛送來新的一包。
    func apply(_ latest: WatchContext) {
        context = latest
    }

    /// 記一筆：交給系統排隊，震一下。回傳有沒有記下。
    @discardableResult
    func record(amount: Int, category: WatchCategory) -> Bool {
        guard amount > 0, let context else { return false }
        let entry = WatchEntry(
            amount: amount, categoryId: category.id, createdAt: Date().timeIntervalSince1970,
            ledgerId: context.ledgerId
        )
        let session = WCSession.default
        if session.activationState == .activated {
            send(entry, on: session)
        } else {
            backlog.append(entry)
        }
        count(session)
        WKInterfaceDevice.current().play(.success)
        return true
    }

    private func send(_ entry: WatchEntry, on session: WCSession) {
        guard let packed = WatchWire.pack(entry) else { return }
        session.transferUserInfo(packed)
    }

    private func count(_ session: WCSession) {
        let queued = session.activationState == .activated
            ? session.outstandingUserInfoTransfers.filter(\.isTransferring).count
            : 0
        pending = backlog.count + queued
    }
}

/// WatchConnectivity 的回呼。都在背景執行緒叫，讀好內容再回主執行緒。
final class WatchSessionReceiver: NSObject, WCSessionDelegate {
    func session(
        _ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: (any Error)?
    ) {
        Task { @MainActor in WatchStore.shared.sync() }
    }

    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        guard let latest = WatchWire.context(from: applicationContext) else { return }
        Task { @MainActor in WatchStore.shared.apply(latest) }
    }

    /// 一筆送到手機了（或系統放棄了），重數還剩幾筆。
    func session(_ session: WCSession, didFinish userInfoTransfer: WCSessionUserInfoTransfer, error: (any Error)?) {
        Task { @MainActor in WatchStore.shared.sync() }
    }
}
