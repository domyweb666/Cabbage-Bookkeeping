import Foundation
import StoreKit

/// 購買的結果。
enum FullPurchase {
    case owned, cancelled, pending, blocked, failed
}

/// 跟商店說話的地方。正式版是 Apple，畫面測試是假的。
@MainActor
protocol FullVersionShop: AnyObject {
    /// 商店給的價格字串；讀不到是 nil。
    func price() async -> String?
    /// 買了沒；沒問到是 nil。
    func owned() async -> Bool?
    func buy() async -> FullPurchase
    /// 恢復購買；沒連上是 nil。
    func restore() async -> Bool?
    /// 不是在付費頁按出來的變動：家長同意了、別台裝置買的、退款。
    func listen(_ changed: @escaping @MainActor () async -> Void)
}

/// Apple 的商店。只認 Apple 驗過、編號對、沒被撤銷的交易。
@MainActor
final class AppleShop: FullVersionShop {
    /// 建了就不能改（docs/不能改的字串.md）。
    nonisolated static let productID = "org.domyweb.baicai.full"

    private var product: Product?

    /// StoreKit 有時一直不回，豆鍵因為價格轉圈轉不停被退過：每次最多等 10 秒，沒拿到再試一次。
    func price() async -> String? {
        for _ in 0..<2 where product == nil {
            let found = await StoreTimeout.run(seconds: 10) {
                try? await Product.products(for: [AppleShop.productID]).first
            }
            product = found ?? nil
        }
        return product?.displayPrice
    }

    func owned() async -> Bool? {
        await StoreTimeout.run(seconds: 10) {
            for await result in Transaction.currentEntitlements where AppleShop.counts(result) { return true }
            return false
        }
    }

    func buy() async -> FullPurchase {
        guard AppStore.canMakePayments else { return .blocked }
        guard let product else { return .failed }
        do {
            switch try await product.purchase() {
            case .success(let result):
                guard case .verified(let transaction) = result else { return .failed }
                await transaction.finish()
                return AppleShop.counts(result) ? .owned : .failed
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

    /// 可能要使用者登入 Apple 帳號，這一步不設時限；後面讀購買紀錄照樣有。
    func restore() async -> Bool? {
        do { try await AppStore.sync() } catch { return nil }
        return await owned()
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
        return transaction.productID == productID && transaction.revocationDate == nil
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
/// - `-fullVersion`：一打開就是買過的。
/// - `-storeDemo offline／pending／failed／blocked／restorable`：各種結果；沒帶就是買得成。
@MainActor
final class DemoShop: FullVersionShop {
    private let mode: String
    private var isOwned: Bool

    init(arguments: [String]) {
        isOwned = arguments.contains("-fullVersion")
        if let i = arguments.firstIndex(of: "-storeDemo"), i + 1 < arguments.count {
            mode = arguments[i + 1]
        } else {
            mode = ""
        }
    }

    func price() async -> String? { mode == "offline" ? nil : "$示範價" }
    func owned() async -> Bool? { isOwned }

    func buy() async -> FullPurchase {
        switch mode {
        case "pending": return .pending
        case "failed": return .failed
        case "blocked": return .blocked
        default:
            isOwned = true
            return .owned
        }
    }

    func restore() async -> Bool? {
        if mode == "offline" { return nil }
        if mode == "restorable" { isOwned = true }
        return isOwned
    }

    func listen(_ changed: @escaping @MainActor () async -> Void) {}
}
#endif
