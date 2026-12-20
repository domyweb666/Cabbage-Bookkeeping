import Foundation

/// 要不要查、要不要提示、要不要顯示新功能：只看傳進來的值，不碰網路和存檔，單元測試直接測這裡。
public enum UpdateNoticeLogic {
    /// 使用者所在時區的日曆日，寫成 yyyy-MM-dd。
    public static func dayStamp(_ date: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// 今天還沒查過、而且開關開著才查。上次查詢成功或失敗都算查過。
    public static func shouldCheck(enabled: Bool, lastCheckDay: String?, today: String) -> Bool {
        enabled && lastCheckDay != today
    }

    /// App Store 的版本比現在的新、而且這一版還沒提示過才提示。之後出了更新的版本會再提示一次。
    public static func shouldPrompt(enabled: Bool, latest: String?, current: String, prompted: String?) -> Bool {
        guard enabled, let latest, AppVersion.isNewer(latest, than: current) else { return false }
        guard let prompted else { return true }
        if let result = AppVersion.compare(latest, prompted) {
            return result == .orderedDescending
        }
        return latest != prompted
    }

    /// 這一版寫的新功能文字。版本號用數字比（1.2 找得到寫成 1.2.0 的），空白的句子拿掉，一句都沒有就是 nil。
    public static func notes(for version: String, in all: [String: [String]]) -> [String]? {
        var raw = all[version]
        if raw == nil {
            raw = all.first(where: { AppVersion.isSame($0.key, version) })?.value
        }
        let lines = (raw ?? [])
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return lines.isEmpty ? nil : lines
    }

    /// 這次打開要不要顯示「新功能」頁，要的話回那幾句。
    /// - 有「上次打開的版本」：現在的版本比較新，而且這一版有寫文字，才顯示。
    /// - 沒有紀錄：全新安裝不顯示。但 app 裡已經有資料的話，是從還沒有這個模組的舊版更新上來的，照樣顯示。
    public static func whatsNew(
        lastOpened: String?,
        current: String,
        notes all: [String: [String]],
        hasExistingData: Bool
    ) -> [String]? {
        guard let lines = notes(for: current, in: all) else { return nil }
        guard let lastOpened else {
            return hasExistingData ? lines : nil
        }
        return AppVersion.isNewer(current, than: lastOpened) ? lines : nil
    }
}
