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
        static let manage = "找人進來或請人離開"
        static let owner = "開帳本的人"
        static let me = "我"
        static let someone = "一起記的人"
        static let waiting = "還沒加入"
        static let people = "一起記的人"
        static let intro = "這本的紀錄、預算、固定要付的錢和存錢，大家一起看、一起改。別本帳本他們看不到。"
        static let need = "兩個人都要用 iPhone，也都要登入 iCloud。"
        static let leave = "離開這本"
        static let stop = "不再一起記"
        static let leaveTitle = "離開這本？"
        static let stopTitle = "不再一起記？"
        static let leaveMessage = "這本會從你的手機不見，其他人還是可以記。"
        static let stopMessage = "這本會從其他人的手機不見，你的手機上還在。"
        static let joining = "正在下載帳本"
        static let failedTitle = "沒有成功"
        static let noAccount = "這支手機還沒登入 iCloud，或 iCloud 關著。到系統的「設定」登入後再試一次。"
        static let failedInvite = "現在連不上 iCloud，等一下再試一次。"
        static let failedJoin = "沒有加入成功。看看有沒有網路，再點一次他傳來的連結。"
        static let fullMine = "你的 iCloud 滿了，剛剛改的還沒送給其他人。帳都還在手機上。清出空間，再打開 App 就會送。"
        static let fullOther = "開帳本的人 iCloud 滿了，你剛剛改的還沒送出去。帳都還在手機上。等他清出空間，你再打開 App 就會送。"
        static let localOnly = "你記的帳、預算、固定要付的錢、帳本、存錢和分類，都存在這支手機上，不會傳到網路上。"
        static let privacyLines = [
            "你記的帳、預算、固定要付的錢、帳本、存錢和分類，都存在這支手機上。沒有和別人一起記的帳本，不會傳到網路上。",
            "你找別人一起記，或加入別人的帳本時，那一本的紀錄（連小筆記）、預算、固定要付的錢、存錢，還有用到的自己加的分類，"
                + "會存進開帳本的人的 iCloud。一起記的人都看得到，也可以改，還看得到大家在 iCloud 上的名字。"
                + "多米看不到這些。收據照片不會送出去。",
        ]

        static func wrote(_ name: String) -> String { "\(name)記的" }
        static func with(_ names: [String]) -> String { "和\(names.joined(separator: "、"))一起記" }
        static func buttonSpoken(_ ledger: String) -> String { "「\(ledger)」一起記" }
        static func deleteOwned(_ people: Int) -> String {
            "這本有 \(people) 個人和你一起記，刪掉後他們的手機上也會消失。刪了就救不回來。"
        }
        static func eraseOwned(_ people: Int) -> String { "你開的、大家一起記的帳本也會刪掉。另外 \(people) 個人也看不到了。" }
        static let eraseJoined = "別人找你一起記的帳本，你也會離開。"
        static func joined(_ name: String) -> String { "已加入「\(name)」" }
    }
}
