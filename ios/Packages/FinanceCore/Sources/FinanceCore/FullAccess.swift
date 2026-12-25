/// 完整版買了沒有（一次買斷，docs/收費規劃-2026-12-23.md）。
/// rawValue 會存在手機上當「上次知道的」，改名字等於忘掉。
public enum FullStatus: String, Sendable, Equatable {
    /// 還沒問到，手機上也沒有上次的答案。
    case unknown
    /// Apple 說沒買過。
    case free
    /// 買了。
    case owned
    /// 買過，後來退款或被 Apple 撤銷。
    case revoked
}

/// 哪些事要完整版。只看狀態，不碰 StoreKit，畫面只問這裡的結果。
public enum FullAccess {
    /// 完整版的功能能不能用。確定買了才算；沒買、退款、還沒問到都不算。
    public static func isUnlocked(_ status: FullStatus) -> Bool { status == .owned }

    /// 主人按「邀請一起記」前要不要先買。已經共用的那本不用：
    /// 退款之後，已經開的照常同步、照樣能移出人，只是不能再開新的。
    public static func needsPurchaseToInvite(_ status: FullStatus, isShared: Bool) -> Bool {
        !isShared && !isUnlocked(status)
    }

    /// Apple 給的紀錄換成狀態。hasEntitlement：手上有驗過、沒被撤銷的那一筆；
    /// wasRevoked：最後一筆交易有撤銷日期。
    public static func answer(hasEntitlement: Bool, wasRevoked: Bool) -> FullStatus {
        if hasEntitlement { return .owned }
        return wasRevoked ? .revoked : .free
    }

    /// 問完 Apple 之後的狀態。answer 是 nil 代表沒問到：照上次知道的，不會突然鎖起來，也不會變成買了。
    public static func next(_ status: FullStatus, answer: FullStatus?) -> FullStatus { answer ?? status }
}
