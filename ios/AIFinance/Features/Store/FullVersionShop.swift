import FinanceCore
import Foundation
import StoreKit

/// 兩種訂法。rawValue 是商品編號，建了就不能改（docs/不能改的字串.md）。
enum FullPlan: String, CaseIterable, Identifiable {
    case yearly = "org.domyweb.baicai.plus.yearly"
    case monthly = "org.domyweb.baicai.plus.monthly"

    var id: String { rawValue }
}

/// 免費試用多長，從商品的介紹優惠讀出來。
enum FullTrial: Equatable {
    case days(Int), months(Int), years(Int)
}

/// 付費頁的一格：哪一種、App Store 給的價格字串、這個帳號還能不能免費試用。
struct FullOffer: Equatable, Identifiable {
    let plan: FullPlan
    let price: String
    /// 沒有優惠、試用過、問不到能不能試用都是 nil。
    let trial: FullTrial?

    var id: String { plan.id }
}

/// 購買的結果。
enum FullPurchase {
    case subscribed, cancelled, pending, blocked, failed
}

/// 跟商店說話的地方。正式版是 Apple，畫面測試是假的。
@MainActor
protocol FullVersionShop: AnyObject {
    /// 讀得到的商品，年在前面；讀不到是空的。
    func offers() async -> [FullOffer]
    /// 現在算哪一種；沒問到、不能確定是 nil。
    func status() async -> FullStatus?
    func buy(_ plan: FullPlan) async -> FullPurchase
    /// 恢復購買；沒連上是 nil。
    func restore() async -> FullStatus?
    /// 不是在付費頁按出來的變動：家長同意了、別台裝置買的、自動續訂、退款。
    func listen(_ changed: @escaping @MainActor () async -> Void)
}

/// Apple 的商店。只認 Apple 驗過、編號對、沒被撤銷的交易。
@MainActor
final class AppleShop: FullVersionShop {
    nonisolated private static let ids = FullPlan.allCases.map(\.rawValue)

    private var products: [Product] = []

    /// StoreKit 有時一直不回，豆鍵因為價格轉圈轉不停被退過：每次最多等 10 秒，沒拿到再試一次。
    func offers() async -> [FullOffer] {
        for _ in 0..<2 where products.isEmpty {
            let found = await StoreTimeout.run(seconds: 10) {
                (try? await Product.products(for: AppleShop.ids)) ?? []
            }
            products = found ?? []
        }
        var offers: [FullOffer] = []
        for plan in FullPlan.allCases {
            guard let product = products.first(where: { $0.id == plan.rawValue }) else { continue }
            offers.append(FullOffer(plan: plan, price: product.displayPrice, trial: await trial(of: product)))
        }
        return offers
    }

    /// 沒有免費試用就不用問資格。問不到資格當沒有：寧可少說，不能說了免費卻扣款。
    private func trial(of product: Product) async -> FullTrial? {
        guard let subscription = product.subscription, let offer = subscription.introductoryOffer,
              offer.paymentMode == .freeTrial else { return nil }
        let canTry = await StoreTimeout.run(seconds: 10) { await subscription.isEligibleForIntroOffer }
        guard canTry == true else { return nil }
        let count = offer.period.value * offer.periodCount
        switch offer.period.unit {
        case .day: return .days(count)
        case .week: return .days(count * 7)
        case .month: return .months(count)
        case .year: return .years(count)
        @unknown default: return nil
        }
    }

    func status() async -> FullStatus? {
        let answer = await StoreTimeout.run(seconds: 10) { await AppleShop.ask() }
        return answer ?? nil
    }

    /// 先看手上有沒有還算數的交易（寬限期也在裡面）。沒有再問 Apple 訂閱紀錄，分出沒訂過和到期。
    nonisolated private static func ask() async -> FullStatus? {
        for await result in Transaction.currentEntitlements where counts(result) { return .subscribed }
        guard let products = try? await Product.products(for: ids),
              let subscription = products.compactMap({ $0.subscription }).first,
              let records = try? await subscription.status else { return nil }
        return FullAccess.answer(records.map { record(of: $0) })
    }

    /// 沒網路時 StoreKit 可能拿舊資料照時間算成到期，所以要看 Apple 是不是在到期之後才簽的。
    nonisolated private static func record(of status: Product.SubscriptionInfo.Status) -> FullRecord {
        guard case .verified(let transaction) = status.transaction else { return .unsure }
        if status.state == .subscribed || status.state == .inGracePeriod { return .active }
        // 退款、撤銷：撤銷日期是 Apple 簽在交易裡的，不用再比時間。
        if transaction.revocationDate != nil { return .ended }
        guard case .verified(let renewal) = status.renewalInfo, let end = transaction.expirationDate else { return .unsure }
        return renewal.expirationReason != nil || renewal.signedDate >= end ? .ended : .unsure
    }

    /// 付款視窗要等人按，不設時限。
    func buy(_ plan: FullPlan) async -> FullPurchase {
        guard AppStore.canMakePayments else { return .blocked }
        guard let product = products.first(where: { $0.id == plan.rawValue }) else { return .failed }
        do {
            switch try await product.purchase() {
            case .success(let result):
                guard case .verified(let transaction) = result else { return .failed }
                await transaction.finish()
                return AppleShop.counts(result) ? .subscribed : .failed
            case .pending: return .pending
            case .userCancelled: return .cancelled
            @unknown default: return .failed
            }
        } catch StoreKitError.userCancelled {
            return .cancelled
        } catch {
            return .failed
        }
    }

    /// 可能要使用者登入 Apple 帳號，這一步不設時限；後面讀訂閱狀態照樣有。
    func restore() async -> FullStatus? {
        do { try await AppStore.sync() } catch { return nil }
        return await status()
    }

    func listen(_ changed: @escaping @MainActor () async -> Void) {
        Task {
            for await result in Transaction.updates {
                // 驗不過的不收、不算數。
                guard case .verified(let transaction) = result else { continue }
                await transaction.finish()
                await changed()
            }
        }
    }

    nonisolated private static func counts(_ result: VerificationResult<Transaction>) -> Bool {
        guard case .verified(let transaction) = result else { return false }
        return ids.contains(transaction.productID) && transaction.revocationDate == nil
    }
}

/// 最多等幾秒，逾時是 nil。StoreKit 不理會取消，用 task group 等於沒設時限；
/// 改成兩個工作搶著回，先到的算數（抄自豆鍵 ThemePurchases.swift）。
enum StoreTimeout {
    static func run<T>(seconds: Double, _ work: @escaping () async -> T) async -> T? {
        await withCheckedContinuation { continuation in
            let reply = ReplyOnce(continuation)
            Task { await reply.send(work()) }
            Task {
                try? await Task.sleep(for: .seconds(seconds))
                reply.send(nil)
            }
        }
    }
}

/// 只讓第一個回覆送出去（continuation 回覆兩次會閃退）。
private final class ReplyOnce<T>: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<T?, Never>?

    init(_ continuation: CheckedContinuation<T?, Never>) { self.continuation = continuation }

    func send(_ value: T?) {
        lock.lock()
        let pending = continuation
        continuation = nil
        lock.unlock()
        pending?.resume(returning: value)
    }
}

#if DEBUG
/// 畫面測試用的假商店，不連 Apple。Release 版沒有這一段。
/// - `-fullVersion`：一打開就是訂閱中。
/// - `-storeDemo`：`offline` 什麼都問不到、`pending`／`failed`／`blocked` 買不成的三種、`restorable` 恢復得到、
///   `used` 試用過、`expired` 到期、`grace` 扣款失敗的寬限期。沒帶就是沒訂過、買得成。
@MainActor
final class DemoShop: FullVersionShop {
    private let mode: String
    /// 假裝 Apple 給的紀錄，跟正式版走同一套判斷。
    private var records: [FullRecord]

    init(arguments: [String]) {
        if let i = arguments.firstIndex(of: "-storeDemo"), i + 1 < arguments.count {
            mode = arguments[i + 1]
        } else {
            mode = ""
        }
        if arguments.contains("-fullVersion") || mode == "grace" {
            records = [.active]
        } else {
            records = mode == "expired" ? [.ended] : []
        }
    }

    func offers() async -> [FullOffer] {
        if mode == "offline" { return [] }
        let trial: FullTrial? = mode == "used" || !records.isEmpty ? nil : .days(14)
        return [
            FullOffer(plan: .yearly, price: "$示範年價", trial: trial),
            FullOffer(plan: .monthly, price: "$示範月價", trial: trial),
        ]
    }

    func status() async -> FullStatus? { mode == "offline" ? nil : FullAccess.answer(records) }

    func buy(_ plan: FullPlan) async -> FullPurchase {
        switch mode {
        case "pending": return .pending
        case "failed": return .failed
        case "blocked": return .blocked
        default:
            records = [.active]
            return .subscribed
        }
    }

    func restore() async -> FullStatus? {
        if mode == "restorable" { records = [.active] }
        return await status()
    }

    func listen(_ changed: @escaping @MainActor () async -> Void) {}
}
#endif
