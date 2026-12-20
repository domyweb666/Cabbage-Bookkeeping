import Foundation
import Observation

/// 執行中的 app 是哪一版、是不是 TestFlight 裝的。
public enum UpdateNoticeEnvironment {
    /// CFBundleShortVersionString，例如 1.3.0
    public static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }

    /// TestFlight 裝的 app，收據檔名是 sandboxReceipt；App Store 下載的是 receipt。
    /// 測試開關用這個決定要不要出現（Debug 版由 app 自己用 #if DEBUG 判斷）。
    public static var isTestFlight: Bool {
        Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt"
    }
}

/// 更新提示的狀態：現在排著哪些要給人看的（新功能頁、有新版本），什麼時候去查。
/// 畫面那邊（UpdateNoticeHost）等沒有別的視窗開著時，一次拿一張出來顯示。
@MainActor
@Observable
public final class UpdateNoticeCenter {
    /// 要給人看的一張。
    public enum Notice: Identifiable, Equatable, Sendable {
        /// 更新完第一次打開：這一版的新功能
        case whatsNew(version: String, lines: [String])
        /// App Store 上有比較新的版本
        case update(version: String, url: URL)

        public var id: String {
            switch self {
            case .whatsNew(let version, _): "whatsNew-\(version)"
            case .update(let version, _): "update-\(version)"
            }
        }
    }

    /// 連出去拿回應的那一下，測試時換成假的。
    public typealias Fetch = @Sendable (URL) async throws -> Data

    private struct Pending {
        let notice: Notice
        /// 顯示時要不要記下來「看過了」。測試開關模擬出來的不記。
        let persists: Bool
    }

    public let config: UpdateNoticeConfig
    public let currentVersion: String

    /// 排著的有變就加一，畫面用它知道要重新看一次。
    public private(set) var serial = 0

    private var pending: [Pending] = []
    private var started = false
    private var checking = false

    private let store: UpdateNoticeStore
    private let checksOnline: Bool
    private let fetch: Fetch
    private let now: () -> Date
    private let calendar: Calendar

    /// - checksOnline: false 的話永遠不連網（畫面測試用），其他照常。
    public init(
        config: UpdateNoticeConfig,
        currentVersion: String = UpdateNoticeEnvironment.currentVersion,
        defaults: UserDefaults = .standard,
        checksOnline: Bool = true,
        fetch: Fetch? = nil,
        now: @escaping () -> Date = { Date() },
        calendar: Calendar = .current
    ) {
        self.config = config
        self.currentVersion = currentVersion
        self.store = UpdateNoticeStore(defaults: defaults, prefix: config.keyPrefix)
        self.checksOnline = checksOnline
        if let fetch {
            self.fetch = fetch
        } else {
            let timeout = config.timeout
            self.fetch = { url in try await UpdateNoticeLookup.fetch(url, timeout: timeout) }
        }
        self.now = now
        self.calendar = calendar
    }

    public var hasPending: Bool { !pending.isEmpty }

    // MARK: - app 打開

    /// app 打開、主畫面出來時呼叫一次。決定要不要顯示新功能頁，並把上次查到、還沒提示的新版本排進去。不連網。
    /// - hasExistingData: app 裡是不是已經有使用者的資料。沒有「上次打開的版本」紀錄時，靠它分出全新安裝和舊版更新上來的人。
    public func start(hasExistingData: Bool) {
        guard !started else { return }
        started = true
        let lines = UpdateNoticeLogic.whatsNew(
            lastOpened: store.lastOpenedVersion,
            current: currentVersion,
            notes: config.whatsNew,
            hasExistingData: hasExistingData
        )
        if let lines {
            // 真的顯示出來才記「這一版開過了」（take 裡），還沒顯示就被關掉的話下次打開再給一次。
            enqueue(.whatsNew(version: currentVersion, lines: lines), persists: true)
        } else {
            store.lastOpenedVersion = currentVersion
        }
        enqueueKnownUpdate()
    }

    /// 今天還沒查過就查一次。app 打開、回到前景時呼叫；一天最多真的連出去一次。
    /// 沒網路、逾時、回應看不懂，一律什麼都不顯示，今天也不再試。
    public func checkIfDue() async {
        guard checksOnline, !checking else { return }
        let today = UpdateNoticeLogic.dayStamp(now(), calendar: calendar)
        guard UpdateNoticeLogic.shouldCheck(enabled: store.isEnabled, lastCheckDay: store.lastCheckDay, today: today),
              let url = UpdateNoticeLookup.url(bundleID: config.bundleID, country: config.country)
        else {
            return
        }
        checking = true
        defer { checking = false }
        store.lastCheckDay = today
        guard let data = try? await fetch(url),
              let listing = UpdateNoticeLookup.parse(data, country: config.country)
        else {
            return
        }
        store.latestVersion = listing.version
        store.latestURL = listing.url.absoluteString
        enqueueKnownUpdate()
    }

    /// 上次查到的版本比現在新、還沒提示過，就排一張「有新版本」。
    private func enqueueKnownUpdate() {
        guard let latest = store.latestVersion,
              let text = store.latestURL, let url = URL(string: text),
              UpdateNoticeLogic.shouldPrompt(
                  enabled: store.isEnabled, latest: latest, current: currentVersion, prompted: store.promptedVersion
              )
        else {
            return
        }
        enqueue(.update(version: latest, url: url), persists: true)
    }

    private func enqueue(_ notice: Notice, persists: Bool) {
        guard !pending.contains(where: { $0.notice.id == notice.id }) else { return }
        pending.append(Pending(notice: notice, persists: persists))
        // 新功能頁排在「有新版本」前面
        pending.sort { rank($0.notice) < rank($1.notice) }
        serial += 1
    }

    private func rank(_ notice: Notice) -> Int {
        switch notice {
        case .whatsNew: 0
        case .update: 1
        }
    }

    // MARK: - 畫面拿去顯示

    /// 拿下一張出來顯示，同時記下「看過了」：新功能頁記這一版開過了，有新版本記這一版提示過了。
    /// 之後不管按更新還是關掉，同一版都不再跳。
    public func take() -> Notice? {
        while !pending.isEmpty {
            let next = pending.removeFirst()
            // 排著的時候使用者把「產品更新」關掉了，就不跳
            if next.persists, case .update = next.notice, !store.isEnabled {
                continue
            }
            if next.persists {
                switch next.notice {
                case .whatsNew:
                    store.lastOpenedVersion = currentVersion
                case .update(let version, _):
                    store.promptedVersion = version
                }
            }
            return next.notice
        }
        return nil
    }

    /// 一張關掉之後呼叫：後面還有排著的就讓畫面再看一次。
    public func noticeClosed() {
        if hasPending {
            serial += 1
        }
    }

    // MARK: - 測試開關（只在 Debug 和 TestFlight 版出現）

    /// 假裝 App Store 的版本比現在高一版，馬上顯示提示。不管今天查過沒、這一版提示過沒，也不記下來。
    public func simulateUpdate() {
        let version = AppVersion.bumped(currentVersion) ?? "99.0"
        let known = store.latestURL.flatMap { URL(string: $0) }
        let fallback = URL(string: "https://apps.apple.com/\(config.country)/")
        guard let url = known ?? fallback else { return }
        pending.removeAll { $0.notice.id == Notice.update(version: version, url: url).id }
        enqueue(.update(version: version, url: url), persists: false)
    }

    /// 假裝上次打開的版本比現在舊，馬上顯示新功能頁。這一版還沒寫文字就用示範文字。不記下來。
    public func simulateWhatsNew() {
        let lines = UpdateNoticeLogic.notes(for: currentVersion, in: config.whatsNew) ?? UpdateNoticeText.sampleLines
        pending.removeAll { $0.notice.id == Notice.whatsNew(version: currentVersion, lines: lines).id }
        enqueue(.whatsNew(version: currentVersion, lines: lines), persists: false)
    }

    /// 清掉「今天查過了」「這一版提示過了」和上次查到的版本，下次打開會重新查。開關不動。
    public func clearRecords() {
        store.clearRecords()
    }

    // MARK: - 清除所有資料

    /// 回到剛裝好的樣子：開關回到開著、紀錄清掉、排著的丟掉。
    /// 「上次打開的版本」記成現在這一版，清完資料之後不會突然跳出新功能頁。
    public func reset() {
        store.clearAll()
        store.lastOpenedVersion = currentVersion
        pending = []
    }

    /// 畫面測試用：假裝上次打開的是哪一版（nil 是沒有紀錄）。要在 start 之前呼叫。
    public func setLastOpenedVersionForTesting(_ version: String?) {
        store.lastOpenedVersion = version
    }
}
