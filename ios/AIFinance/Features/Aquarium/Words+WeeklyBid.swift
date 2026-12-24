import FinanceCore

// 每週喊價的字（多米 2026-12-23）。照畫面草稿 design/aquarium/bid-ui/index.html。
// 這個 enum 不叫 WeeklyBid：在 Words 裡面寫 WeeklyBid 要指得到 FinanceCore 的那一個。
//
// 詞彙表（補）。
// | 東西或動作 | 定下來的名字 | 不叫 |
// |---|---|---|
// | 週一週二選一個金額 | 喊價，喊 1,890 | 下注、挑戰 |
// | 週四週五改一次 | 改喊 | 加碼、放棄 |
// | 花不超過喊的金額 | 守住 | 成功、贏 |
// | 花超過了 | 沒守住，魚游走 | 失敗、輸 |

extension Words {
    enum Bid {
        /// 「吃喝」「交通」「玩樂」「購物」
        static func name(_ group: WeeklyBidGroup) -> String { group.categoryGroup }

        static func levelName(_ level: WeeklyBidLevel) -> String {
            switch level {
            case .small: return "小魚影"
            case .medium: return "中魚影"
            case .large: return "大魚影"
            }
        }

        static let saveFailed = "這次沒有存成，什麼都沒有變。手機空間可能不夠，清出空間後再按一次。"

        // 分類的編輯頁。

        static let categoryGroup = "每週喊價算在"
        static let categoryNone = "不算"
        static let categoryNote = "選了之後，記在這一類的錢會算進那一組的喊價。"
    }
}

// MARK: - 主畫面那一行

extension Words.Bid {
    /// 粗的那一句。
    static func homeTitle(_ row: WeeklyBidHomeRow) -> String {
        switch row {
        case .canBid(let offer): return "這週要守\(name(offer.group))嗎？"
        case .running(let now): return left(now)
        case .canChange: return "要改喊嗎？"
        case .waitingReveal(let bid, let isLastWeek): return waiting(bid, isLastWeek: isLastWeek)
        }
    }

    /// 下面小字。ledger 給 LedgerModel.bidLedgerName，喊的是別本帳時前面多寫那本的名字。
    static func homeDetail(_ row: WeeklyBidHomeRow, ledger: String? = nil) -> String {
        let text: String
        switch row {
        case .canBid(let offer): return "平常一週花 \(Money.grouped(offer.usual))"
        case .running(let now): text = "\(weekday(now))，剩 \(now.daysLeft) 天"
        case .canChange(let now): text = "\(money(now))，剩 \(now.daysLeft) 天"
        case .waitingReveal: text = "去看看"
        }
        return ledger.map { "\($0)，\(text)" } ?? text
    }

    static func homeSpoken(_ row: WeeklyBidHomeRow, ledger: String? = nil) -> String {
        let body: String = "\(homeTitle(row))，\(homeDetail(row, ledger: ledger))"
        guard case .canChange(let now) = row else { return "每週喊價。" + body }
        return "每週喊價，\(name(now.bid.group))。" + body
    }

    static func homeHint(_ row: WeeklyBidHomeRow) -> String {
        switch row {
        case .canBid: return "點兩下選金額"
        case .running: return "點兩下打開水族館"
        case .canChange: return "點兩下改喊"
        case .waitingReveal: return "點兩下看結果"
        }
    }

    /// 「吃喝這週還能花 640」「吃喝這週超過 80」
    static func left(_ now: WeeklyBidProgress) -> String {
        let group: String = name(now.bid.group)
        return now.over > 0
            ? "\(group)這週超過 \(Money.grouped(now.over))"
            : "\(group)這週還能花 \(Money.grouped(now.left))"
    }

    private static func waiting(_ bid: WeeklyBid, isLastWeek: Bool) -> String {
        isLastWeek ? "上週的魚留下來了嗎？" : "\(Days.slash(bid.weekStart)) 那週的魚留下來了嗎？"
    }

    /// 「還能花 640」「超過 80」
    private static func money(_ now: WeeklyBidProgress) -> String {
        now.over > 0 ? "超過 \(Money.grouped(now.over))" : "還能花 \(Money.grouped(now.left))"
    }

    /// 含今天剩 7 天是週一，剩 1 天是週日。
    private static func weekday(_ now: WeeklyBidProgress) -> String {
        let names: [String] = ["週一", "週二", "週三", "週四", "週五", "週六", "週日"]
        return names[min(max(0, 7 - now.daysLeft), names.count - 1)]
    }
}

// MARK: - 喊價、改喊的視窗

extension Words.Bid {
    static let sheetTitle = "這週喊價"
    static let changeTitle = "改喊一次"
    /// 選哪一組那一排，讀螢幕念的。
    static let groupPicker = "要守哪一類"

    /// 「平常一週花 2,300，上週花了 1,980。」
    static func usual(_ offer: WeeklyBidOffer) -> String {
        "平常一週花 \(Money.grouped(offer.usual))，上週花了 \(Money.grouped(offer.lastWeekSpent))。"
    }

    /// 「吃喝已經花了 800，還有 4 天。」
    static func changeStatus(_ now: WeeklyBidProgress) -> String {
        "\(name(now.bid.group))已經花了 \(Money.grouped(now.spent))，還有 \(now.daysLeft) 天。"
    }

    /// 「喊 1,890」
    static func place(_ amount: Int) -> String { "喊 \(Money.grouped(amount))" }
    /// 「改喊 1,610」
    static func change(_ amount: Int) -> String { "改喊 \(Money.grouped(amount))" }
    /// 改喊時選的還是原本那一級。
    static let keep = "照原本的"

    /// 三級金額的一格：「中魚影，喊 1,890」。isOpen 是 false：已經花超過那一級了。
    static func levelSpoken(_ level: WeeklyBidLevel, amount: Int, isOpen: Bool = true) -> String {
        let base: String = "\(levelName(level))，\(place(amount))"
        return isOpen ? base : base + "，已經花超過，不能選"
    }
}

// MARK: - 記一筆那一行

extension Words.Bid {
    /// left 給 LedgerModel.bidLeft 的結果，amount 是現在打的金額。
    /// 還沒打金額：「這週還能花 640」；打了：「記下後這週還能花 450」「記下後超過 60」。
    static func entryLine(left: Int, amount: Int) -> String {
        if amount == 0 {
            return left < 0 ? "這週超過 \(Money.grouped(-left))" : "這週還能花 \(Money.grouped(left))"
        }
        return left < 0 ? "記下後超過 \(Money.grouped(-left))" : "記下後這週還能花 \(Money.grouped(left))"
    }

    static func entrySpoken(left: Int, amount: Int) -> String {
        "每週喊價，" + entryLine(left: left, amount: amount)
    }
}

// MARK: - 水族館頁，這週的缸

extension Words.Bid {
    /// 「這週的缸，吃喝」。還沒喊是「這週的缸」。
    static func tankTitle(_ group: WeeklyBidGroup?) -> String {
        group.map { "這週的缸，\(name($0))" } ?? "這週的缸"
    }

    /// 缸下面的小字。nil 是這一缸不用出現（資料夠了，但沒有常花的組）。
    static func tankDetail(_ stage: WeeklyBidStage) -> String? {
        switch stage {
        case .nothing: return "下週一可以喊價"
        case .unavailable(let short): return short > 0 ? weeksShort(short) : nil
        case .canBid: return "還沒喊價"
        case .running(let now), .canChange(let now, _): return "\(place(now.bid.limit))，\(money(now))"
        case .waitingReveal: return "那一週過完了，看魚有沒有留下來"
        }
    }

    /// 「再記 2 週就能喊價」
    static func weeksShort(_ count: Int) -> String { "再記 \(count) 週就能喊價" }

    /// 缸旁邊的按鈕。
    static let openBid = "喊這一週"
    static let openChange = "改喊一次"
    static let openReveal = "去看看"

    static func tankSpoken(_ stage: WeeklyBidStage) -> String {
        let group: WeeklyBidGroup?
        switch stage {
        case .running(let now), .canChange(let now, _): group = now.bid.group
        case .waitingReveal(let bid): group = bid.group
        case .nothing, .unavailable, .canBid: group = nil
        }
        return [tankTitle(group), tankDetail(stage)].compactMap { $0 }.joined(separator: "，")
    }
}

// MARK: - 揭曉

extension Words.Bid {
    /// 還沒翻開時的標題。
    static func revealTitle(_ bid: WeeklyBid, isLastWeek: Bool) -> String { waiting(bid, isLastWeek: isLastWeek) }

    /// 「鯖魚留下來了」「牠游走了」「牠還在外面游」
    static func resultTitle(_ shown: WeeklyBidReveal) -> String {
        switch shown.result.outcome {
        case .kept: return "\(shown.result.fish.map { fishName($0) } ?? "魚")留下來了"
        case .missed: return "牠游走了"
        case .tooFewRecords: return "牠還在外面游"
        }
    }

    /// 「喊 1,890，花了 1,820，還剩 70。」
    static func resultDetail(_ shown: WeeklyBidReveal) -> String {
        let spent: String = "\(place(shown.result.bid.limit))，花了 \(Money.grouped(shown.result.spent))"
        switch shown.result.outcome {
        case .kept:
            return shown.left > 0 ? "\(spent)，還剩 \(Money.grouped(shown.left))。" : "\(spent)，剛好守住。"
        case .missed:
            return "\(spent)，差 \(Money.grouped(shown.over))。"
        case .tooFewRecords:
            let need: Int = WeeklyBidParams.standard.minRecordedDays
            return "那週記得不多，只有 \(shown.result.recordedDays) 天。記滿 \(need) 天，才看得出有沒有守住。"
        }
    }

    /// 來過幾次。沒有魚來是 nil。
    static func resultTimes(_ shown: WeeklyBidReveal) -> String? {
        guard shown.fishTimes > 0 else { return nil }
        return shown.isNewFish ? "第一次來" : "第 \(shown.fishTimes) 次來"
    }

    /// 寄居蟹搬進來的那一句。這次沒有是 nil。
    static func crab(_ shown: WeeklyBidReveal) -> String? {
        shown.crabTimes == nil ? nil : "缸裡空出一個位子，寄居蟹搬進來了。"
    }

    /// 一個月守住 3 週多來的藍鯨。這次沒有是 nil。
    static func bonus(_ shown: WeeklyBidReveal) -> String? {
        shown.result.bonusFish.map {
            "這個月守住 \(WeeklyBidParams.standard.keepsForBonus) 週，\(fishName($0))也來了。"
        }
    }

    /// 揭曉完讀螢幕念的一整段。
    static func resultSpoken(_ shown: WeeklyBidReveal) -> String {
        let lines: [String?] = [
            resultTitle(shown) + "。", resultDetail(shown), resultTimes(shown).map { $0 + "。" }, bonus(shown), crab(shown),
        ]
        return lines.compactMap { $0 }.joined()
    }

    /// 揭曉完可以接著喊時的主按鈕，和旁邊那顆。不能喊時只放 Words.ok。
    static let again = "喊這一週"
    static let later = "先不用"
}

// MARK: - 圖鑑

extension Words.Bid {
    static let dexTitle = "喊價來的魚"

    /// 格子下面怎麼來的：「吃喝，喊小的」「一個月守住 3 週」。
    static func how(_ fish: WeeklyBidFish) -> String {
        guard let group = fish.group, let level = fish.level else {
            return "一個月守住 \(WeeklyBidParams.standard.keepsForBonus) 週"
        }
        let size: String
        switch level {
        case .small: size = "小"
        case .medium: size = "中"
        case .large: size = "大"
        }
        return "\(name(group))，喊\(size)的"
    }

    /// 「來過 2 次」「還沒來過」
    static func dexNote(_ item: WeeklyBidCatch) -> String {
        item.hasMet ? Words.AquariumDex.times(item.times) : Words.AquariumDex.notMet
    }

    static func dexSpoken(_ item: WeeklyBidCatch) -> String {
        "\(fishName(item.id))，\(dexNote(item))，\(how(item.fish))"
    }

    static func fishName(_ id: String) -> String { fishNames[id] ?? "魚" }

    private static let fishNames: [String: String] = [
        "B01": "鯖魚", "B02": "石斑魚", "B03": "黑鮪魚",
        "B04": "沙丁魚", "B05": "旗魚", "B06": "鯨鯊",
        "B07": "水母", "B08": "章魚", "B09": "海豚",
        "B10": "箱魨", "B11": "龍蝦", "B12": "大王烏賊",
        "B13": "藍鯨",
    ]
}
