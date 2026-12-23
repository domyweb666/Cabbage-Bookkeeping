import Foundation

// 共用帳本的字。
//
// 詞彙表（補）
// | 東西或動作 | 定下來的名字 | 不叫 |
// |---|---|---|
// | 一本帳好幾個人記 | 一起記 | 協作、同步、共享群組 |
// | 開這本的人 | 主人 | 擁有者、管理員 |

extension Words {
    enum Shared {
        static let title = "一起記"
        static let invite = "邀請一起記"
        static let manage = "邀請或移出"
        static let owner = "主人"
        static let me = "我"
        static let someone = "成員"
        static let waiting = "還沒加入"
        static let people = "一起記的人"
        static let intro = "這本的紀錄、預算、固定支出和存錢會一起看、一起改。其他帳本不會給對方看到。"
        static let need = "雙方都要用 iPhone，也都要登入 iCloud。"
        static let leave = "離開這本"
        static let stop = "不再一起記"
        static let leaveTitle = "離開這本？"
        static let stopTitle = "不再一起記？"
        static let leaveMessage = "這本會從你的手機消失，其他人照常記。"
        static let stopMessage = "這本會從其他人的手機消失，你的手機上還在。"
        static let joining = "正在下載帳本"
        static let failedTitle = "沒有成功"
        static let noAccount = "這支手機還沒登入 iCloud，或 iCloud 關著。到系統的「設定」登入後再試一次。"
        static let failedInvite = "現在連不上 iCloud，等一下再試一次。"
        static let failedJoin = "沒有加入成功。確認網路後，再點一次對方傳來的連結。"
        static let fullMine = "你的 iCloud 滿了，新的改動還沒送給其他人。帳都在手機上，清出空間後重開 App 會再送。"
        static let fullOther = "主人的 iCloud 滿了，你的改動還沒送出去。帳都在手機上，他清出空間後重開 App 會再送。"
        /// 主人的訂閱到期（多米 2026-12-23 定的字）。
        static let paused = "訂閱到期，先不同步。帳都在手機上。"
        static let localOnly = "紀錄、預算、固定支出、帳本、存錢目標和分類設定都存在這支手機上，不會上傳。"
        static let privacyLines = [
            "紀錄、預算、固定支出、帳本、存錢目標和分類設定都存在這支手機上。沒有共用的帳本不會上傳。",
            "你邀請別人一起記、或加入別人的帳本時，那一本的紀錄（含備註）、預算、固定支出、存錢和用到的自訂分類，"
                + "會存進開那本帳的人的 iCloud，一起記的人都看得到、改得了，也看得到彼此在 iCloud 上的名字。"
                + "多米看不到這些內容。收據照片不會送。",
        ]

        static func wrote(_ name: String) -> String { "\(name)記的" }
        static func with(_ names: [String]) -> String { "和\(names.joined(separator: "、"))一起記" }
        static func buttonSpoken(_ ledger: String) -> String { "「\(ledger)」一起記" }
        static func deleteOwned(_ people: Int) -> String {
            "這本有 \(people) 個人和你一起記，刪掉後他們的手機上也會消失。刪了就救不回來。"
        }
        static func eraseOwned(_ people: Int) -> String { "你開的共用帳本也會刪掉，會影響另外 \(people) 個人。" }
        static let eraseJoined = "也會離開別人邀你一起記的帳本。"
        static func joined(_ name: String) -> String { "已加入「\(name)」" }
    }
}
