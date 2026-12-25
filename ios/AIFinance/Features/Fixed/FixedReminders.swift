import FinanceCore
import Observation
import UIKit
import UserNotifications

// 固定支出到期前的提醒（完整版的功能）。全部在這支手機上排，不經過伺服器。
// 哪一天、幾點、寫什麼由 FinanceCore 的 FixedReminderPlan 算，這裡只負責存設定和排進系統。

/// 編輯頁上選的：開不開、提前幾天。
struct FixedReminderChoice: Equatable {
    var isOn = false
    var lead = FixedReminderLead.oneDay
}

/// 哪幾項開了提醒。另外存一張表（固定支出的編號 → 提前幾天），不放進固定支出本身：
/// 固定支出會跟共用帳本同步，提醒是各人各自手機的事。舊資料沒有這張表，就是全部關著。
@MainActor
enum FixedReminderStore {
    static let storageKey = "baicai.fixedReminders"

    static var all: [UUID: FixedReminderLead] {
        let saved = UserDefaults.standard.dictionary(forKey: storageKey) ?? [:]
        var out: [UUID: FixedReminderLead] = [:]
        for (key, value) in saved {
            guard let id = UUID(uuidString: key), let days = value as? Int,
                  let lead = FixedReminderLead(rawValue: days) else { continue }
            out[id] = lead
        }
        return out
    }

    static func choice(for id: UUID?) -> FixedReminderChoice {
        guard let id, let lead = all[id] else { return FixedReminderChoice() }
        return FixedReminderChoice(isOn: true, lead: lead)
    }

    static func set(_ choice: FixedReminderChoice, for id: UUID) {
        var saved = UserDefaults.standard.dictionary(forKey: storageKey) ?? [:]
        if choice.isOn {
            saved[id.uuidString] = choice.lead.rawValue
        } else {
            saved.removeValue(forKey: id.uuidString)
        }
        write(saved)
    }

    /// 已經不在手機上的固定支出，設定跟著拿掉。
    static func keep(only ids: Set<UUID>) {
        let saved = UserDefaults.standard.dictionary(forKey: storageKey) ?? [:]
        let kept = saved.filter { row in
            guard let id = UUID(uuidString: row.key) else { return false }
            return ids.contains(id)
        }
        if kept.count != saved.count { write(kept) }
    }

    private static func write(_ saved: [String: Any]) {
        if saved.isEmpty {
            UserDefaults.standard.removeObject(forKey: storageKey)
        } else {
            UserDefaults.standard.set(saved, forKey: storageKey)
        }
    }
}

/// 通知開了沒有。
enum ReminderPermission {
    case allowed
    case denied
    /// 還沒問過。
    case notAsked
}

/// 系統的通知。畫面測試換成假的，才不會跳系統的詢問視窗。
@MainActor
protocol ReminderCenter {
    func permission() async -> ReminderPermission
    /// 跳系統的詢問視窗，回傳使用者准不准。
    func ask() async -> Bool
    func pendingIDs() async -> [String]
    func remove(_ ids: [String])
    func add(_ reminder: FixedReminder) async
}

/// 排提醒的那一個。固定支出有變、買了或退款、回到前景，都把這個 app 排的提醒整批重排。
@MainActor
final class FixedReminders {
    static let shared = FixedReminders()

    let center: any ReminderCenter
    private weak var model: LedgerModel?
    private var watching = false
    private var job: Task<Void, Never>?

    private init() {
        #if DEBUG
        if AppConfig.current.inMemory || AppConfig.current.wipe {
            center = DemoReminderCenter(arguments: ProcessInfo.processInfo.arguments)
        } else {
            center = AppleReminderCenter()
        }
        #else
        center = AppleReminderCenter()
        #endif
    }

    /// 資料讀好時叫一次。
    func start(_ model: LedgerModel) {
        self.model = model
        refresh()
        guard !watching else { return }
        watching = true
        watch(model)
        NotificationCenter.default.addObserver(
            forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { _ in
            Task { @MainActor in FixedReminders.shared.refresh() }
        }
    }

    /// 編輯頁按了存：記下這一項的設定，重排。id 是 nil（找不到剛存的那一項）就不動。
    func save(_ choice: FixedReminderChoice, for id: UUID?) {
        guard let id else { return }
        FixedReminderStore.set(choice, for: id)
        refresh()
    }

    /// 整批重排。上一次還沒排完就等它停下來再排，不會兩次疊在一起。
    func refresh() {
        let previous = job
        previous?.cancel()
        job = Task { [weak self] in
            await previous?.value
            await self?.reschedule()
        }
    }

    /// 等資料變。onChange 只會叫一次，而且是在值要變之前叫，所以排到這一輪做完再算，算完重新等下一次。
    private func watch(_ model: LedgerModel) {
        withObservationTracking {
            _ = model.allFixed
            _ = model.book
            _ = model.today
            _ = FullVersion.shared.isUnlocked
        } onChange: {
            Task { @MainActor [weak self, weak model] in
                guard let self, let model else { return }
                self.refresh()
                self.watch(model)
            }
        }
    }

    /// 現在該排哪些。沒買（或退款了）就是空的，排好的會被清掉。
    private func wanted() -> [FixedReminder] {
        guard let model, !model.loadFailed else { return [] }
        FixedReminderStore.keep(only: Set(model.allFixed.map(\.id)))
        guard FullVersion.shared.isUnlocked else { return [] }
        let leads = FixedReminderStore.all
        guard !leads.isEmpty else { return [] }
        return FixedReminderPlan.upcoming(
            items: model.allFixed, leads: leads, now: Date(), days: model.days, title: { model.title(of: $0) },
            // 旅行帳本的固定支出寫當地的錢，其他的一律寫台幣（不看現在開著哪一本）。
            money: { model.moneyText($0.amount, of: $0.ledgerKey) }
        )
    }

    private func reschedule() async {
        let rows = wanted()
        let old = await center.pendingIDs().filter { $0.hasPrefix(FixedReminderPlan.idPrefix) }
        guard !Task.isCancelled else { return }
        if !old.isEmpty { center.remove(old) }
        guard !rows.isEmpty, await center.permission() == .allowed else { return }
        for row in rows {
            guard !Task.isCancelled else { return }
            await center.add(row)
        }
    }
}

/// 真的系統通知。
@MainActor
final class AppleReminderCenter: ReminderCenter {
    func permission() async -> ReminderPermission {
        switch await SystemReminders.status() {
        case .authorized, .provisional, .ephemeral: return .allowed
        case .notDetermined: return .notAsked
        case .denied: return .denied
        @unknown default: return .denied
        }
    }

    func ask() async -> Bool { await SystemReminders.ask() }

    func pendingIDs() async -> [String] { await SystemReminders.pendingIDs() }

    func remove(_ ids: [String]) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids)
    }

    func add(_ reminder: FixedReminder) async {
        await SystemReminders.add(
            id: reminder.id, body: reminder.body,
            year: reminder.year, month: reminder.month, day: reminder.day, hour: reminder.hour
        )
    }
}

/// 系統回呼不在主執行緒上，這幾個函式不綁主執行緒，只把簡單的值帶回去。
private enum SystemReminders {
    static func status() async -> UNAuthorizationStatus {
        await withCheckedContinuation { done in
            UNUserNotificationCenter.current().getNotificationSettings { settings in
                done.resume(returning: settings.authorizationStatus)
            }
        }
    }

    static func ask() async -> Bool {
        await withCheckedContinuation { done in
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, _ in
                done.resume(returning: granted)
            }
        }
    }

    static func pendingIDs() async -> [String] {
        await withCheckedContinuation { done in
            UNUserNotificationCenter.current().getPendingNotificationRequests { requests in
                done.resume(returning: requests.map(\.identifier))
            }
        }
    }

    /// 那一天的那個鐘點發一次，照手機當時的時區。
    static func add(id: String, body: String, year: Int, month: Int, day: Int, hour: Int) async {
        let content = UNMutableNotificationContent()
        content.body = body
        content.sound = .default
        var at = DateComponents()
        at.year = year
        at.month = month
        at.day = day
        at.hour = hour
        at.minute = 0
        let trigger = UNCalendarNotificationTrigger(dateMatching: at, repeats: false)
        let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            UNUserNotificationCenter.current().add(request) { _ in done.resume() }
        }
    }
}

/// app 開著的時候，到期提醒也要跳出來。沒有這個，系統在前景不顯示通知。
/// 只管固定支出的提醒（編號開頭是 FixedReminderPlan.idPrefix），其他通知照系統原本的：前景不顯示。
final class ForegroundReminders: NSObject, UNUserNotificationCenterDelegate {
    private static let shared = ForegroundReminders()

    /// app 啟動時叫一次（AppDelegate）。通知中心只弱參考委派，所以用 shared 留著。
    static func install() {
        UNUserNotificationCenter.current().delegate = shared
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        let isReminder = notification.request.identifier.hasPrefix(FixedReminderPlan.idPrefix)
        completionHandler(isReminder ? [.banner, .sound, .list] : [])
    }
}

#if DEBUG
/// 畫面測試用的假通知：不碰系統，不會跳詢問視窗。
/// `-reminderDemo denied` 是使用者關了通知；沒帶就是開著。
@MainActor
final class DemoReminderCenter: ReminderCenter {
    private let isDenied: Bool
    private var pending: Set<String> = []

    init(arguments: [String]) {
        if let i = arguments.firstIndex(of: "-reminderDemo"), i + 1 < arguments.count {
            isDenied = arguments[i + 1] == "denied"
        } else {
            isDenied = false
        }
    }

    func permission() async -> ReminderPermission { isDenied ? .denied : .allowed }

    func ask() async -> Bool { !isDenied }

    func pendingIDs() async -> [String] { Array(pending) }

    func remove(_ ids: [String]) { pending.subtract(ids) }

    func add(_ reminder: FixedReminder) async { pending.insert(reminder.id) }
}
#endif
