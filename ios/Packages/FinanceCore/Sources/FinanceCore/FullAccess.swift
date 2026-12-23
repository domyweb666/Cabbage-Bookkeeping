/// 完整版買了沒有（一次買斷，docs/收費規劃-2026-12-23.md）。
/// 狀態不存在手機上，每次開 App 問 Apple（準則第 6 章，多米 2026-11-21 定）。
public enum FullStatus: Sendable, Equatable {
    /// 還沒問到。
    case unknown
    case free
    case owned
}

/// 哪些事要完整版。只看狀態，不碰 StoreKit，畫面只問這裡的結果。
public enum FullAccess {
    /// 主人按「邀請一起記」前要不要先買。已經共用的那本不用：退款之後照樣能移出人、再邀請。
    public static func needsPurchaseToInvite(_ status: FullStatus, isShared: Bool) -> Bool {
        !isShared && status != .owned
    }

    /// 問完 Apple 之後的狀態。answer 是 nil 代表沒問到：這次打開已經確認買過的維持買過，其他當沒買。
    public static func next(_ status: FullStatus, answer: Bool?) -> FullStatus {
        guard let answer else { return status == .owned ? .owned : .free }
        return answer ? .owned : .free
    }
}
