import Foundation

/// 存在 UserDefaults 的幾個值。裡面沒有使用者的資料，只有版本號、日期和一個開關。
public struct UpdateNoticeStore {
    private let defaults: UserDefaults
    private let prefix: String

    public init(defaults: UserDefaults = .standard, prefix: String) {
        self.defaults = defaults
        self.prefix = prefix
    }

    /// 設定頁「產品更新」開關存在哪個鍵，給 @AppStorage 用。沒存過算開著。
    public static func enabledKey(prefix: String) -> String { "\(prefix).enabled" }

    private var enabledKey: String { Self.enabledKey(prefix: prefix) }
    private var lastCheckDayKey: String { "\(prefix).lastCheckDay" }
    private var promptedVersionKey: String { "\(prefix).promptedVersion" }
    private var latestVersionKey: String { "\(prefix).latestVersion" }
    private var latestURLKey: String { "\(prefix).latestURL" }
    private var lastOpenedVersionKey: String { "\(prefix).lastOpenedVersion" }

    /// 「產品更新」開關。關掉就不查、不跳「有新版本」。
    public var isEnabled: Bool {
        get { defaults.object(forKey: enabledKey) as? Bool ?? true }
        nonmutating set { defaults.set(newValue, forKey: enabledKey) }
    }

    /// 上次查詢是哪一天（yyyy-MM-dd，使用者所在時區的日曆日）。成功失敗都算。
    public var lastCheckDay: String? {
        get { defaults.string(forKey: lastCheckDayKey) }
        nonmutating set { write(newValue, lastCheckDayKey) }
    }

    /// 已經提示過的最新版本號。
    public var promptedVersion: String? {
        get { defaults.string(forKey: promptedVersionKey) }
        nonmutating set { write(newValue, promptedVersionKey) }
    }

    /// 上次查到的 App Store 版本。查到了但提示還沒機會出來（例如記一筆開著就被關掉），下次打開不用再連網也能提示。
    public var latestVersion: String? {
        get { defaults.string(forKey: latestVersionKey) }
        nonmutating set { write(newValue, latestVersionKey) }
    }

    /// 上次查到的 App Store 頁面網址。
    public var latestURL: String? {
        get { defaults.string(forKey: latestURLKey) }
        nonmutating set { write(newValue, latestURLKey) }
    }

    /// 上次打開時的版本。沒有這個紀錄代表全新安裝，或是從沒有這個模組的舊版更新上來。
    public var lastOpenedVersion: String? {
        get { defaults.string(forKey: lastOpenedVersionKey) }
        nonmutating set { write(newValue, lastOpenedVersionKey) }
    }

    /// 查詢和提示的紀錄清掉（開關、上次打開的版本不動）。
    public func clearRecords() {
        for key in [lastCheckDayKey, promptedVersionKey, latestVersionKey, latestURLKey] {
            defaults.removeObject(forKey: key)
        }
    }

    /// 全部清掉，包括開關。
    public func clearAll() {
        clearRecords()
        defaults.removeObject(forKey: enabledKey)
        defaults.removeObject(forKey: lastOpenedVersionKey)
    }

    private func write(_ value: String?, _ key: String) {
        if let value {
            defaults.set(value, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }
}
