import FinanceCore
import Observation
import UIKit

/// 完整版：買了沒有、價格、購買和恢復。整個 App 只有這一份。
///
/// 要鎖一個功能，畫面只要兩樣：
/// - 問買了沒：`FullVersion.shared.isUnlocked`（畫面會跟著變）。
/// - 沒買就開付費頁、買好接著做：`FullGate` 加 `.fullVersionGate($gate)`（FullGate.swift）。
///
/// 打開和回到前景都重問 Apple 一次。問不到就照上次知道的走，上次的答案存在手機上；
/// Apple 一說沒買或退款，馬上照 Apple 的。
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
    /// App Store 給的價格字串。還沒讀到是 nil。
    private(set) var price: String?
    private(set) var isLoadingPrice = false
    /// 正在買或恢復，按鈕先不能點。
    private(set) var isBusy = false
    private(set) var message: Message?

    @ObservationIgnored private let shop: any FullVersionShop
    /// 上次知道的狀態放哪裡。畫面測試不存，每次都從頭。
    @ObservationIgnored private let memory: UserDefaults?
    @ObservationIgnored private var checking: Task<Void, Never>?
    @ObservationIgnored private var hasStarted = false

    private static let memoryKey = "fullVersion.lastKnown"

    /// 完整版的功能能不能用。之後的功能都問這一個。
    var isUnlocked: Bool { FullAccess.isUnlocked(status) }

    private init() {
        #if DEBUG
        let isTest = AppConfig.current.inMemory || AppConfig.current.wipe
        if isTest {
            shop = DemoShop(arguments: ProcessInfo.processInfo.arguments)
            memory = nil
        } else {
            shop = AppleShop()
            memory = .standard
        }
        #else
        shop = AppleShop()
        memory = .standard
        #endif
        if let known = memory?.string(forKey: Self.memoryKey).flatMap(FullStatus.init(rawValue:)) {
            status = known
        }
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

    /// 問 Apple 買了沒有。正在問就等那一次，不疊。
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

    /// answer 是 nil：沒問到，留著上次知道的。
    private func settle(_ answer: FullStatus?) {
        let before = status
        status = FullAccess.next(status, answer: answer)
        // 自己開的共用帳本上記著買了沒，一起記的人靠它進分帳。
        if status != before { SharedLedgers.shared.fullVersionChanged() }
        if let answer { memory?.set(answer.rawValue, forKey: Self.memoryKey) }
    }

    /// 付費頁打開時。
    func open() async {
        message = nil
        guard !isUnlocked, price == nil else { return }
        await loadPrice()
    }

    func loadPrice() async {
        guard !isLoadingPrice else { return }
        isLoadingPrice = true
        message = nil
        price = await shop.price()
        isLoadingPrice = false
        if price == nil { message = Message(text: Words.Store.noPrice, isProblem: true) }
    }

    func buy() async {
        guard !isBusy, !isUnlocked, price != nil else { return }
        isBusy = true
        defer { isBusy = false }
        message = nil
        switch await shop.buy() {
        case .owned:
            // 買之前就在問的那一次，不能晚到把買好的蓋掉。
            if let checking { await checking.value }
            settle(.owned)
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
        message = Message(text: answer == .owned ? Words.Store.restored : Words.Store.restoreNothing)
    }
}
