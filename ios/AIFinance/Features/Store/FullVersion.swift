import FinanceCore
import Observation
import UIKit

/// 完整版：買了沒、價格、買和恢復。整個 App 只有這一份。
/// 買了沒不存在手機上，打開和回到前景都重問一次。
@MainActor
@Observable
final class FullVersion {
    static let shared = FullVersion()

    /// 付費頁按鈕上面那一行。
    struct Message: Equatable {
        let text: String
        var isProblem = false
    }

    private(set) var status = FullStatus.unknown
    private(set) var price: String?
    private(set) var isLoadingPrice = false
    /// 正在買或恢復，按鈕先不能點。
    private(set) var isBusy = false
    private(set) var message: Message?

    @ObservationIgnored private let shop: FullVersionShop
    @ObservationIgnored private var checking: Task<Void, Never>?
    @ObservationIgnored private var hasStarted = false

    var isOwned: Bool { status == .owned }
    var showsAds: Bool { FullAccess.showsAds(status) }

    private init() {
        #if DEBUG
        let isTest = AppConfig.current.inMemory || AppConfig.current.wipe
        shop = isTest ? DemoShop(arguments: ProcessInfo.processInfo.arguments) : AppleShop()
        #else
        shop = AppleShop()
        #endif
    }

    /// 開 App 時叫一次。
    func start() {
        guard !hasStarted else { return }
        hasStarted = true
        shop.listen { [weak self] in await self?.recheck() }
        NotificationCenter.default.addObserver(
            forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main
        ) { _ in
            Task { @MainActor in await FullVersion.shared.refresh() }
        }
        Task { await refresh() }
    }

    /// 問 Apple 買了沒。正在問就等那一次，不疊。
    func refresh() async {
        if let checking {
            await checking.value
            return
        }
        let task = Task {
            let answer = await shop.owned()
            status = FullAccess.next(status, answer: answer)
        }
        checking = task
        await task.value
        checking = nil
    }

    /// 有新的交易進來：正在問的那次可能是舊的，等它完再問一次。
    private func recheck() async {
        if let checking { await checking.value }
        await refresh()
    }

    /// 付費頁打開時。
    func open() async {
        message = nil
        await loadPrice()
    }

    func loadPrice() async {
        guard price == nil, !isLoadingPrice else { return }
        isLoadingPrice = true
        message = nil
        price = await shop.price()
        isLoadingPrice = false
        if price == nil { message = Message(text: Words.Store.noPrice, isProblem: true) }
    }

    func buy() async {
        guard !isBusy, !isOwned else { return }
        isBusy = true
        defer { isBusy = false }
        message = nil
        switch await shop.buy() {
        case .owned: status = .owned
        case .cancelled: break
        case .pending: message = Message(text: Words.Store.pending)
        case .blocked: message = Message(text: Words.Store.blocked, isProblem: true)
        case .failed: message = Message(text: Words.Store.failed, isProblem: true)
        }
    }

    /// 結果那一句放在 message，付費頁和設定頁都讀它。
    func restore() async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        message = nil
        guard let answer = await shop.restore() else {
            message = Message(text: Words.Store.restoreFailed, isProblem: true)
            return
        }
        status = FullAccess.next(status, answer: answer)
        message = Message(text: answer ? Words.Store.restored : Words.Store.restoreNothing)
    }
}
