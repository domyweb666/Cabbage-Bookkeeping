import FinanceCore

// 缸內頁點魚的字（多米 2026-12-22）。
// 記帳小魚的名字在 Words.SmallFish，孵出來的魚的名字和介紹在 Words.AquariumDex，這裡不另外取。

extension Words.Aquarium {
    /// 缸下面還沒點魚時的那一句。
    static let fishHint = "點缸裡的小魚，看牠是哪一筆帳。"

    /// 這個分類的記帳小魚叫什麼。自己加的分類沒有編號，沒有名字。
    static func fishName(_ category: TxCategory) -> String? {
        guard let number = category.number else { return nil }
        return Words.SmallFish.name(number: number)
    }

    /// 「120 元」
    static func fishAmount(_ amount: Int) -> String { "\(Money.grouped(amount)) 元" }

    /// 一條記帳小魚給讀螢幕念的：「茶金，咖啡，120 元，12 月 3 日 週四」。沒有魚名就從分類開始。
    /// day 給已經寫成字的日期（今天、昨天、12 月 3 日 週四）。
    /// 稀有色的在最前面多一句「稀有色」；size 有給（資訊卡）就在最後多一句多大。
    static func fishSpoken(
        category: TxCategory, amount: Int, day: String, note: String = "", isRare: Bool = false, size: String = ""
    ) -> String {
        var parts: [String] = []
        if isRare { parts.append(Words.SmallFish.rareTag) }
        if let name = fishName(category) { parts.append(name) }
        parts += [category.name, fishAmount(amount), day]
        if !note.isEmpty { parts.append(note) }
        if !size.isEmpty { parts.append(size) }
        return parts.joined(separator: "，")
    }

    /// 孵出來的魚給讀螢幕念的：名字加圖鑑那句介紹。
    static func residentSpoken(_ fish: Fish) -> String {
        let intro: String = Words.AquariumDex.intro(fish)
        if intro.isEmpty { return Words.AquariumDex.name(fish) }
        return "\(Words.AquariumDex.name(fish))，\(intro)"
    }
}
