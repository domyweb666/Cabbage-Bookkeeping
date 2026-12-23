import FinanceCore
import Observation
import UIKit

/// 完整版：有沒有訂閱、價格、訂閱和恢復。整個 App 只有這一份。
/// 狀態不存在手機上，打開和回到前景都重問一次。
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
    private(set) var offers: [FullOffer] = []
    /// 付費頁選的那一種。先放每月，扣得少；要年繳自己點。
    var plan = FullPlan.monthly
    private(set) var isLoadingOffers = false
    /// 正在買或恢復，按鈕先不能點。
    private(set) var isBusy = false
    private(set) var message: Message?

    /// 這次打開問過一次了，問不到也算。共用帳本等到這時才決定要不要同步。
    @ObservationIgnored private(set) var hasAsked = false
    /// 每次問完叫一次。共用帳本用它暫停和接上。
    @ObservationIgnored var onAnswer: (() -> Void)?

    @ObservationIgnored private let shop: FullVersionShop
    @ObservationIgnored private var checking: Task<Void, Never>?
    @ObservationIgnored private var hasStarted = false

    var isSubscribed: Bool { status == .subscribed }
    /// 按鈕現在會訂的那一個。選的那種讀不到，就用讀得到的。
    var offer: FullOffer? { offers.first { $0.plan == plan } ?? offers.first }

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

    /// 問 Apple 有沒有訂閱。正在問就等那一次，不疊。
    func refresh() async {
        if let checking {
            await checking.value
            return
        }
        let task = Task { settle(await shop.status()) }
        checking = task
        await task.value
        checking = nil
    }

    /// 有新的交易進來：正在問的那次可能是舊的，等它完再問一次。
    private func recheck() async {
        if let checking { await checking.value }
        await refresh()
    }

    private func settle(_ answer: FullStatus?) {
        status = FullAccess.next(status, answer: answer)
        hasAsked = true
        onAnswer?()
    }

    /// 付費頁打開時。能不能試用會變，每次重讀。
    func open() async {
        message = nil
        guard !isSubscribed, !isLoadingOffers else { return }
        offers = []
        await loadOffers()
    }

    func loadOffers() async {
        guard !isLoadingOffers else { return }
        isLoadingOffers = true
        message = nil
        offers = await shop.offers()
        isLoadingOffers = false
        if offers.isEmpty { message = Message(text: Words.Store.noPrice, isProblem: true) }
    }

    func buy() async {
        guard !isBusy, !isSubscribed, let offer else { return }
        isBusy = true
        defer { isBusy = false }
        message = nil
        switch await shop.buy(offer.plan) {
        case .subscribed:
            // 買之前就在問的那一次，不能晚到把訂好的蓋掉。
            if let checking { await checking.value }
            settle(.subscribed)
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
        if let checking { await checking.value }
        settle(answer)
        switch answer {
        case .subscribed: message = Message(text: Words.Store.restored)
        case .expired: message = Message(text: Words.Store.restoreExpired)
        case .free, .unknown: message = Message(text: Words.Store.restoreNothing)
        }
    }
}
