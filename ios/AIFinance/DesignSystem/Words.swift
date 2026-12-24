import FinanceCore

// 畫面上的字集中在三個地方：這個檔、FinanceCore/AnalysisText.swift（有數字的句子）、VeggieText（全家共用的列名）。
// 分類的名字在 FinanceCore/Categories.swift。改字先對詞彙表。
//
// 詞彙表
// | 東西或動作 | 定下來的名字 | 不叫 |
// |---|---|---|
// | 新增一筆 | 記一筆、記下 | 新增、儲存 |
// | 一筆資料 | 紀錄 | 交易、項目、流水 |
// | 記帳畫面上的格子 | 分類 | 類別、標籤 |
// | 勾起來會顯示的那些分類 | 常用分類、顯示中 | 我的分類、最愛 |
// | 錢出去、錢進來 | 支出、收入 | 花費、入帳 |
// | 跟平常比不算的那一筆 | 一次性 | 非常態、特殊 |
// | 每個月打算花多少 | 每月預算 | 目標、額度 |
// | 到那天自己記一筆的 | 固定支出 | 定期、週期、自動扣款 |
// | 把剛才的動作收回來 | 復原 | 還原、恢復 |

enum Words {
    static let cancel = "取消"
    static let done = "完成"
    static let close = "關閉"
    static let ok = "好"
    static let currency = "NT$"

    enum Tab {
        static let entry = "記一筆"
        static let ledger = "紀錄"
        static let analysis = "分析"
        static let settings = "設定"
    }

    enum Failure {
        static let storeTitle = "打不開紀錄"
        static let storeMessage = "紀錄還在，沒有被刪掉。先把 App 整個關掉再開一次。手機空間不夠時也會這樣，清出空間後再試。"
        static let loadTitle = "紀錄讀不出來"
        static let loadMessage = "紀錄還在，沒有被刪掉。先把 App 整個關掉再開一次。"
        static let loadToast = "紀錄還在，這次讀不出來。把 App 關掉再開一次。"
        static let saveToast = "這次沒有存成，原本的紀錄沒有變。"
        static let saveTitle = "沒有存成功"
        static let saveMessage = "填好的內容還在這一頁。手機空間可能不夠，清出空間後再按一次。"
        static let export = "紀錄還在，這次沒有存成檔案。手機空間可能不夠。"
        static let eraseAll = "這次沒有刪成，資料還在。"
    }

    enum Ledger {
        static let monthTotal = "這個月花了"
        static let add = "記一筆"

        static func dayTotal(_ amount: Int) -> String { "共 \(Money.grouped(amount))" }
        static func monthSpoken(total: Int, budget: String?) -> String {
            [monthTotal + " " + Money.format(total), budget].compactMap { $0 }.joined(separator: "，")
        }

        static let undo = "回到剛才"
        static let emptyTitle = "還沒有記帳"
        static let emptyMessage = "按下面的「記一筆」，打上多少錢，再選花在哪一類。"
        static let delete = "刪除"
        static let otherCategory = "其他"
        static let oneOff = "偶爾一次"

        static func deleted(_ title: String) -> String { "「\(title)」刪掉了" }

        static func savedEarlier(_ category: TxCategory, _ amount: Int) -> String {
            "記好了。\(category.name) \(Money.format(amount))"
        }
    }

    enum Entry {
        static let kind = "花錢還是收錢"
        static let save = "記下"
        static let backspace = "刪一個數字"
        static let date = "日期"
        static let note = "小筆記"

        /// 備註欄裡的問句：看分類問一句，讓人順手回答。不寫「可以不填」（多米 2026-11-26 QC-0015 #126）。
        static func notePrompt(_ category: TxCategory?) -> String {
            guard let category else { return "這筆是什麼？" }
            switch category.tint {
            case .food: return "吃了什麼？"
            case .transport: return "去哪裡？"
            case .home: return "家裡用在哪？"
            case .shopping: return "買了什麼？"
            case .other: return "這筆花在哪？"
            case .income: return "哪裡來的？"
            }
        }
        /// 開著的時候，記下之後留在記一筆接著記（多米 2026-12-09）。
        static let continuous = "一直記"
        static let continuousHint = "打開後，記好一筆會留在這一頁，可以馬上記下一筆"
        static let delete = "刪除"
        static let deleteTitle = "要刪掉這筆嗎？"
        static let deleteConfirm = "刪掉這筆"
        static let category = "分類"
        static let pickCategory = "選分類"
        static let editCategories = "修改"

        static func picked(_ name: String) -> String { "分類，\(name)" }
        static let editCategoriesSpoken = "修改常用分類"
    }

    enum Categories {
        static let title = "常用分類"
        static let hint = "深色的會出現在「記一筆」。點一下可以放進去或拿出來。按住可以改名字和小圖。"
        static let keepOne = "最少要留一個。"
        static let add = "加一個分類"
        static let reset = "變回原本的"

        static func edit(_ name: String) -> String { "修改\(name)" }
        /// 分組標題右邊：這組放進記一筆的有幾個。
        static func picked(_ count: Int) -> String { "放了 \(count) 個" }
        static func resetTitle(_ kind: TxType) -> String { "「\(kind.label)」的分類要變回原本的嗎？" }
        static func resetMessage(_ kind: TxType) -> String {
            "放了哪些、排的順序、本來就有的名字和小圖，都會變回原本的。你自己加的分類還在，只是先不顯示。"
        }
    }

    enum CategoryEdit {
        static let newTitle = "加一個分類"
        static let editTitle = "修改分類"
        static let save = "存起來"
        static let nameSection = "名字"
        static let namePrompt = "1 到 8 個字"
        static let iconSection = "小圖"
        static let restore = "變回原本的名字和小圖"
        static let delete = "刪掉這個分類"
        static let deleteMessage = "以前記的都還在，也看得到這個名字。以後就不能選它了。"
        static let lastOne = "現在剩這一個。先放別的進來，才能刪掉它。"

        static func icon(_ number: Int) -> String { "小圖 \(number)" }
        static func deleteTitle(_ name: String) -> String { "要刪掉「\(name)」嗎？" }

        /// 名字裡有這兩個字，就提醒刷卡和繳卡費不要各記一次。
        static let cardBill = "卡費"
        static let cardBillHint = "刷卡那天記過了，付卡費時就不用再記。"

        static func problem(_ problem: CategoryNameProblem) -> String {
            switch problem {
            case .empty: return "要取一個名字。"
            case .tooLong: return "最多 \(CategoryBook.maxNameLength) 個字。"
            case .duplicate: return "這個名字有人用了，換一個。"
            }
        }
    }

    enum Analysis {
        static let title = "分析"
        static let previousMonth = "上個月"
        static let nextMonth = "下個月"
        static let setBudget = "訂一個月的預算"
        static let noBudget = "這個月還沒訂預算。預算就是你打算最多花多少。"

        static func income(_ amount: Int) -> String { "收到 \(Money.format(amount))" }
        static let estimateAmount = "大概花了多少"
        static let estimateNote = "會先放在「其他」，以後可以改。"
        static let estimateSave = "補上"

        static func savedEstimate(_ amount: Int) -> String { "記好了。大概 \(Money.format(amount))" }
        static func showAll(_ count: Int) -> String { "看全部 \(count) 類" }

        static func detailHeader(month: String, count: Int, total: Int) -> String {
            "\(Days.shortMonth(of: month)) \(count) 筆，共 \(Money.format(total))"
        }
    }

    enum Budget {
        static let title = "每月預算"
        static let save = "存預算"
        static let clear = "不訂預算"
        static let fixedHint = "預算就是你打算最多花多少。房租這種每個月都要付的錢，設一次就好，會先幫你扣掉。"
    }

    /// 如果少花一點：從分析頁「還能花」那張卡進去（多米 2026-12-09）。
    /// 有數字的句子在 FinanceCore/WhatIf.swift 的 WhatIfText。
    enum WhatIf {
        static let title = "如果少花一點"
        static let fixedTitle = "固定要付的錢，關掉就是不付了"
        static let cutLabel = "每月少花"
        /// 還沒調的時候，金額下面那一句。
        static let hint = "按減號試試看，這裡會幫你算。"
    }

    enum Fixed {
        static let title = "固定要付的錢"
        static let add = "加一個固定要付的錢"
        static let editTitle = "改固定要付的錢"
        static let monthly = "每月"
        static let yearly = "每年"
        static let emptyTitle = "還沒有固定要付的錢"
        static let emptyMessage = "像房租、電話費，設一次就好。到了那天會自動幫你記，還能花多少也會先扣掉。"
        static let kind = "多久一次"
        static let amount = "多少錢"
        static let name = "名字，可以不寫"
        static let day = "哪一天"
        static let monthLabel = "月"
        static let dayLabel = "日"
        static let category = "分類"
        static let lateDay = "如果那個月沒有這一天，就記在最後一天。"
        static let save = "存"
        static let delete = "刪掉這個"
        static let deleteNote = "以前記的都還在，以後不會再自動記。"

        static func count(_ count: Int) -> String { count == 0 ? "還沒設" : "\(count) 個" }
        static func month(_ number: Int) -> String { "\(number) 月" }
        static func monthDay(_ number: Int) -> String { "\(number) 號" }
        static func yearDay(_ number: Int) -> String { "\(number) 日" }
    }

    enum Settings {
        static let title = "設定"
        static let appSection = "記帳"
        // 這三列不用 VeggieKit 的字：觸覺回饋、匯出資料、清除所有資料小孩看不懂。
        static let haptics = "按了會震動"
        static let exportData = "把帳存成檔案"
        static let eraseAll = "刪掉所有資料"
        static let otherApps = "多米的其他 app"
        static let privacy = "你的資料放在哪裡"
        static let eraseTitle = "要把資料全部刪掉嗎？"
        static let eraseMessage = "記過的帳、預算、固定要付的錢和收據照片，都會從這支手機刪掉。設定也會變回第一次打開的樣子。刪了就救不回來。"
        static let exportFirst = "先存成檔案"
        static let eraseContinue = "繼續"
        static let eraseAgainTitle = "真的要全部刪掉？"
        static let eraseConfirm = "全部刪掉"
        static let erased = "資料全部刪掉了。"
        /// 有開放共用帳本的版本才多一句共用的。
        static let privacyLines = (SharedLedgers.isOffered ? Words.Shared.privacyLines : [Words.Shared.localOnly]) + [
            "在設定的「支援對話」寫訊息給多米時，你寫的字、附上的截圖、App 版本、iOS 版本、機型代號和手機語言"
                + "會送到多米的網站 domyweb.org。你記的帳不會送出去。",
            "設定的「新版本提醒」開著時，記帳水族館每天最多一次向 Apple 的 App Store 查有沒有新版本。"
                + "查的時候只會送出記帳水族館在 App Store 的代號，不會送你的任何資料。關掉就不查。",
            "「分析」那一頁的數字，全部在你的手機上算。",
            "收據照片和掃過的發票號碼，也只存在這支手機上。按「掃發票」或拍收據時，才會問你能不能用相機。"
                + "選照片用的是手機自己的畫面，App 看不到相簿裡的其他照片。",
            "如果手機有開 iCloud 備份，記過的帳、預算、固定要付的錢和分類，會跟著整支手機一起備份。",
            "你刪掉的一筆帳，還會留在手機裡，只是看不到、也不會算進去。按「刪掉所有資料」才會真的全部清掉。",
            "在設定可以把全部的帳存成檔案，也可以全部刪掉。把 App 刪掉，帳也會跟著不見。",
            "小工具要用的數字，App 會在這支手機上另外放一份：這個月每筆花了多少、哪一天、哪一類，還有預算、固定要付的錢、想存多少錢和哪一天前存到。"
                + "裡面沒有小筆記。按「刪掉所有資料」會一起清掉。",
            "小工具放在鎖定畫面，別人拿起手機可能看得到數字。",
            "在「多米的其他 app」點一個 App，手機會打開 App Store 或網頁。"
                + "點設定頁最下面的小圖，手機會打開 DOMYWEB 的網站、Facebook 或 Instagram。",
            "在設定頁最下面長按版本號，記帳水族館會把 App 版本、iOS 版本、機型代號和手機語言放進剪貼簿，"
                + "裡面沒有紀錄。記帳水族館不會把這段字傳出去。",
        ]

        static func exportName(_ day: String) -> String { "記帳水族館_\(day).csv" }
    }
}
