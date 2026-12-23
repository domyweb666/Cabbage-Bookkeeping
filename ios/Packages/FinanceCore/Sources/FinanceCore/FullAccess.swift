/// 完整版（自動續訂，docs/收費規劃-2026-12-23.md）現在算哪一種。
/// 狀態不存在手機上，每次開 App 問 Apple（準則第 6 章，多米 2026-11-21 定）。
public enum FullStatus: Sendable, Equatable {
    /// 還沒問到，或這次打開一直問不到。
    case unknown
    /// Apple 說從來沒訂過。
    case free
    /// 訂閱中，試用和扣款失敗的寬限期也算。
    case subscribed
    /// Apple 說以前訂過、現在沒有了：到期、寬限期過了還扣不到款、退款、被撤銷。
    case expired
}

/// Apple 給的一筆訂閱紀錄，換成我們要分的幾種。
public enum FullRecord: Sendable, Equatable {
    case active
    /// Apple 在到期之後說它結束了。
    case ended
    /// 看起來過期了，但手上是到期之前的舊資料，說不定已經續訂。或是簽章驗不過。
    case unsure
}

/// 哪些事要完整版。只看狀態，不碰 StoreKit，畫面只問這裡的結果。
public enum FullAccess {
    /// 主人按「邀請一起記」前要不要先訂閱。已經共用的那本不用：到期之後照樣能把人移出去。
    public static func needsPurchaseToInvite(_ status: FullStatus, isShared: Bool) -> Bool {
        !isShared && status != .subscribed
    }

    /// 看長期趨勢和年度回顧前要不要先訂閱。跟邀請一樣，確定訂閱中才直接進去。
    public static func needsPurchaseForLongView(_ status: FullStatus) -> Bool { status != .subscribed }

    /// 自己開的共用帳本要不要先停。只有確定到期才停；沒訂過、問不到都照常同步。
    public static func pausesOwnLedgers(_ status: FullStatus) -> Bool { status == .expired }

    /// Apple 給的紀錄合起來是哪一種。nil 是沒辦法確定。
    public static func answer(_ records: [FullRecord]) -> FullStatus? {
        if records.contains(.active) { return .subscribed }
        if records.isEmpty { return .free }
        return records.contains(.unsure) ? nil : .expired
    }

    /// 問完 Apple 之後的狀態。answer 是 nil 代表沒問到：留著這次打開問到的，不會變成到期，也不會變成有訂。
    public static func next(_ status: FullStatus, answer: FullStatus?) -> FullStatus { answer ?? status }
}
