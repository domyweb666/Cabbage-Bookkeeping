import Foundation

/// 記了一年多的示範資料（2025-12-01 到 2027-01-05），畫面測試看長期趨勢和年度回顧用，要配 -today 2027-01-05。
/// 跟 design/analysis-plus/index.html 同一套產生方式，每一筆金額都一樣，截圖可以直接跟設計稿對。
/// 亂數和四捨五入的寫法不要改，改了數字就對不上（LongViewTests 有對）。
extension DemoData {
    public static func wholeYearRows(today: String, days: Days) -> [Txn] {
        var maker = WholeYearMaker(days: days)
        return maker.make().filter { $0.occurredOn <= today }
    }
}

private struct WholeYearMaker {
    let days: Days
    private var seed = 20_261_223.0
    private var rows: [Txn] = []

    /// 每個月不一樣的地方：午晚餐、衣服、電影。從 2025 年 12 月起。
    private static let meals = [235, 240, 250, 225, 230, 240, 235, 240, 235, 250, 275, 285, 300, 280]
    private static let clothes = [1900, 1200, 2600, 900, 700, 1500, 2200, 1100, 900, 1300, 2100, 2800, 2400, 600]
    private static let movies = [900, 600, 1100, 500, 700, 900, 650, 1200, 500, 800, 700, 600, 1300, 400]

    init(days: Days) { self.days = days }

    mutating func make() -> [Txn] {
        for index in Self.meals.indices {
            addMonth(days.adding(months: index, toMonthOf: "2025-12-01"), index: index)
        }
        addSpecials()
        return rows
    }

    private mutating func addMonth(_ month: String, index: Int) {
        let prefix = String(month.prefix(8))
        let number = Int(month.dropFirst(5).prefix(2)) ?? 1
        func day(_ value: Int) -> String { prefix + String(format: "%02d", value) }

        add(day(1), "居住", 9000, "房租")
        add(day(28), "居住", 699, "網路")
        add(day(6), "訂閱", 390, "影音月費")
        if number % 2 == 0 {
            let power = near([6, 8, 10].contains(number) ? 1900 : 1050)
            add(day(18), "居住", power, "電費")
        }
        for value in 1...max(1, days.length(ofMonth: month)) {
            let isOdd = value % 2 == 1
            let meal = near(Self.meals[index])
            add(day(value), "飲食", meal, isOdd ? "午餐" : "晚餐")
            if value % 3 == 0 {
                let ride = near(210)
                add(day(value), "交通", ride, isOdd ? "捷運" : "油錢")
            }
            if value % 8 == 0 {
                let supplies = near(320)
                add(day(value), "日用", supplies, "超市")
            }
        }
        let shirt = near(Self.clothes[index])
        add(day(12), "購物", shirt, "衣服")
        let movie = near(Self.movies[index])
        add(day(20), "娛樂", movie, "電影")
    }

    private mutating func addSpecials() {
        add("2025-12-24", "人情", 1500, "交換禮物")
        add("2026-02-16", "人情", 7200, "紅包")
        add("2026-03-15", "保險", 6800, "車險", oneOff: true)
        add("2026-04-09", "醫療", 1350, "洗牙和補牙")
        add("2026-05-10", "人情", 2400, "母親節聚餐")
        add("2026-06-22", "交通", 4650, "機車維修", oneOff: true)
        add("2026-08-14", "旅行", 12800, "花蓮機票和住宿", oneOff: true)
        add("2026-08-15", "旅行", 3200, "賞鯨")
        add("2026-09-07", "學習", 4500, "日文課")
        add("2026-10-17", "人情", 3600, "朋友結婚")
        add("2026-11-11", "購物", 15900, "換手機", oneOff: true)
        add("2026-12-24", "人情", 1800, "交換禮物")
    }

    /// 金額在 0.8 到 1.2 倍之間跳，取到 5 元。
    private mutating func near(_ amount: Int) -> Int {
        seed = (seed * 1_103_515_245 + 12_345).truncatingRemainder(dividingBy: 2_147_483_648)
        let ratio = 0.8 + seed / 2_147_483_648 * 0.4
        return Int((Double(amount) * ratio / 5).rounded()) * 5
    }

    private mutating func add(_ day: String, _ name: String, _ amount: Int, _ note: String, oneOff: Bool = false) {
        let base = days.date(of: day) ?? Date(timeIntervalSince1970: 0)
        rows.append(Txn(
            fields: TxnFields(
                type: .expense, amount: amount, occurredOn: day, categoryId: Categories.named(name).id,
                note: note, isOneOff: oneOff
            ),
            createdAt: base.addingTimeInterval(Double(rows.count)),
            timeZone: days.timeZone.identifier
        ))
    }
}
