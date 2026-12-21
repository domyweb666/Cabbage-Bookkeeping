import FinanceCore

// 水族館地圖頁、點缸的小卡、缸內頁的字（多米 2026-12-22）。
// 缸的名字、好擠、滿出來了都沿用 Words+Aquarium.swift 的，不另外取。

extension Words.Aquarium {
    /// 缸下面那一行：「還能花 1,200」；花超過了寫「超出 670」。
    static func tankLeft(_ tank: TankStatus) -> String {
        if tank.left < 0 { return "超出 \(Money.grouped(-tank.left))" }
        return "還能花 \(Money.grouped(tank.left))"
    }

    // 點一座缸升起來的小卡。

    static let peekEnter = "進去看"

    // 缸內頁最上面那一條。

    static let insideBudget = "預算"
    static let insideSpent = "已經花"
    static let insideLeft = "還能花"
    static let insideOver = "超出"

    /// 缸內頁「還能花」那一格的數字：超出時寫超出多少，不寫負的。
    static func insideLeftFigure(_ tank: TankStatus) -> String {
        Money.grouped(abs(tank.left))
    }

    /// 進去之後那一缸不見了（預算被清掉、換了帳本）。
    static let insideGone = "這一缸不在了"
    static let insideGoneNote = "回上一頁看看現在有哪幾缸。"
}
