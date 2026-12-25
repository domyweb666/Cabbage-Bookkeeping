import Foundation

// 旅行帳本（多米 2026-12-25）：出國時開一本，用當地的錢記，隨時看得到約合台幣多少。
//
// 做法：幣別和匯率掛在帳本上（Ledger.travel），不掛在每一筆帳上。
// - Txn 的格式不動。旅行帳本裡的 amount 就是當地的錢，一樣是正整數（第一版不記小數）。
// - 這一本自己的畫面、預算、分析、分帳都用當地的錢算，不換算。
// - 換成台幣只在「顯示約合多少」和「照金額大小決定東西」（記帳小魚的大小）時做，都走這個檔的 twd()。
// - 匯率不用浮點數：存成整數，單位是百萬分之一元。0.21 存 210000。兩支手機算出來一定一樣。
// - 匯率手動填，不連網路。改了之後，整本的台幣金額當場跟著重算（因為沒有存台幣金額）。

/// 旅行帳本用的錢：哪一國的、1 塊當地的錢等於多少台幣。
public struct TravelMoney: Codable, Hashable, Sendable {
    /// 幣別代碼，三個大寫英文字，例如 JPY。
    public let code: String
    /// 1 塊當地的錢等於幾個「百萬分之一元」台幣。1 日圓 = 0.21 元就是 210000。
    public let rateMicros: Int

    /// 代碼或匯率不能用就是 nil：匯率要大於 0，也不能大到離譜。
    public init?(code: String, rateMicros: Int) {
        guard let cleaned = Travel.cleanCode(code), Travel.isUsable(rate: rateMicros) else { return nil }
        self.code = cleaned
        self.rateMicros = rateMicros
    }

    /// 從存檔或同步讀進來的不會經過上面那個 init，所以用之前再看一次。
    public var isValid: Bool { Travel.cleanCode(code) == code && Travel.isUsable(rate: rateMicros) }

    /// 這個金額約合台幣多少，四捨五入到元。
    public func twd(_ amount: Int) -> Int { Travel.twd(amount, rateMicros: rateMicros) }

    /// 這一種錢的名字和記號。
    public var currency: TravelCurrency { Travel.currency(code) }

    /// 同一種錢，換一個匯率。匯率不能用就是 nil。
    public func rated(_ rateMicros: Int) -> TravelMoney? { TravelMoney(code: code, rateMicros: rateMicros) }
}

/// 一種外國的錢。
public struct TravelCurrency: Hashable, Identifiable, Sendable {
    public let code: String
    /// 「日圓」。清單以外的就是代碼本身。
    public let name: String
    /// 金額前面的記號：「¥」。清單以外的是代碼加一個空白（「CHF 」）。
    public let sign: String
    /// 平常會用到小數（美元的分）。第一版只記整數，記帳時要提醒。
    public let hasCents: Bool

    public var id: String { code }
}

public enum Travel {
    /// 台幣的代碼。匯出時一般帳本寫這個。
    public static let homeCode = "TWD"
    /// 匯率的單位：百萬分之一元。
    public static let unit = 1_000_000
    /// 匯率最多填到小數第幾位。
    public static let rateDigits = 6
    /// 匯率最大到 1 塊 = 一百萬元台幣。再大一定是填錯。
    public static let maxRate = 1_000_000 * unit

    /// 開旅行帳本時給人選的，常去的排前面。
    public static let common: [TravelCurrency] = [
        TravelCurrency(code: "JPY", name: "日圓", sign: "¥", hasCents: false),
        TravelCurrency(code: "KRW", name: "韓元", sign: "₩", hasCents: false),
        TravelCurrency(code: "USD", name: "美元", sign: "US$", hasCents: true),
        TravelCurrency(code: "EUR", name: "歐元", sign: "€", hasCents: true),
        TravelCurrency(code: "THB", name: "泰銖", sign: "฿", hasCents: true),
        TravelCurrency(code: "HKD", name: "港幣", sign: "HK$", hasCents: true),
        TravelCurrency(code: "CNY", name: "人民幣", sign: "CN¥", hasCents: true),
        TravelCurrency(code: "VND", name: "越南盾", sign: "₫", hasCents: false),
        TravelCurrency(code: "SGD", name: "新加坡幣", sign: "S$", hasCents: true),
        TravelCurrency(code: "GBP", name: "英鎊", sign: "£", hasCents: true),
        TravelCurrency(code: "AUD", name: "澳幣", sign: "A$", hasCents: true),
        TravelCurrency(code: "MYR", name: "馬來西亞幣", sign: "RM", hasCents: true),
    ]

    /// 代碼對到哪一種錢。清單以外的（自己打的代碼）用代碼當名字和記號。
    public static func currency(_ code: String) -> TravelCurrency {
        common.first { $0.code == code }
            ?? TravelCurrency(code: code, name: code, sign: code + " ", hasCents: true)
    }

    /// 自己打的代碼整理成三個大寫英文字。不是三個英文字、或打的是台幣，就是 nil。
    public static func cleanCode(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var letters = ""
        for scalar in trimmed.unicodeScalars {
            switch scalar.value {
            case 0x41...0x5A: letters.unicodeScalars.append(scalar)
            case 0x61...0x7A: letters.unicodeScalars.append(Unicode.Scalar(scalar.value - 0x20) ?? scalar)
            // 全形英文字。
            case 0xFF21...0xFF3A: letters.unicodeScalars.append(Unicode.Scalar(scalar.value - 0xFEE0) ?? scalar)
            case 0xFF41...0xFF5A: letters.unicodeScalars.append(Unicode.Scalar(scalar.value - 0xFF00) ?? scalar)
            default: return nil
            }
        }
        guard letters.count == 3, letters != homeCode, letters != "NTD" else { return nil }
        return letters
    }

    public static func isUsable(rate rateMicros: Int) -> Bool { rateMicros > 0 && rateMicros <= maxRate }

    // MARK: - 換算

    /// 當地的金額約合台幣多少：乘上匯率，四捨五入到元（剛好一半進位）。
    /// 全部用整數算，不經過浮點數。匯率不能用（0、負的）回 0；大到放不下就停在最大的整數，不會溢位當掉。
    /// 負的金額（例如收入減支出）照正的算完再加回負號。
    public static func twd(_ amount: Int, rateMicros: Int) -> Int {
        guard isUsable(rate: rateMicros), amount != 0 else { return 0 }
        let rate = UInt(rateMicros)
        let size = amount.magnitude
        let unit = UInt(Self.unit)
        // 拆成「幾個一百萬」和「零頭」：前面那段乘完一定是整數，只有零頭要四捨五入。零頭乘匯率不會超過 10 的 18 次方。
        let whole = size / unit
        let rest = size % unit
        let (big, bigOverflow) = whole.multipliedReportingOverflow(by: rate)
        let small = (rest * rate + unit / 2) / unit
        let (sum, sumOverflow) = big.addingReportingOverflow(small)
        let capped: Int = bigOverflow || sumOverflow || sum > UInt(Int.max) ? Int.max : Int(sum)
        return amount < 0 ? -capped : capped
    }

    // MARK: - 匯率怎麼打、怎麼寫

    /// 解析匯率欄打的字：「0.21」→ 210000。接受全形數字、全形句點、前後空白；逗號當小數點（不當千分位）。
    /// 小數超過六位的後面不看。0、負的、空的、太大的、有別的字的，都是 nil。
    public static func parseRate(_ text: String) -> Int? {
        var whole = ""
        var fraction = ""
        var seenDot = false
        for scalar in text.unicodeScalars {
            var digit: Unicode.Scalar?
            switch scalar.value {
            case 0x30...0x39: digit = scalar
            case 0xFF10...0xFF19: digit = Unicode.Scalar(scalar.value - 0xFEE0)
            // 小數點。有些地區的數字鍵盤給的是逗號，也當小數點。
            case 0x2E, 0xFF0E, 0x2C, 0xFF0C:
                if seenDot { return nil }
                seenDot = true
            case 0x20, 0x3000: continue
            default: return nil
            }
            guard let digit else { continue }
            if seenDot {
                if fraction.unicodeScalars.count < rateDigits { fraction.unicodeScalars.append(digit) }
            } else {
                whole.unicodeScalars.append(digit)
            }
        }
        guard !(whole.isEmpty && fraction.isEmpty), whole.count <= 7 else { return nil }
        while fraction.count < rateDigits { fraction.append("0") }
        guard let high = Int(whole.isEmpty ? "0" : whole), let low = Int(fraction) else { return nil }
        let micros = high * unit + low
        return isUsable(rate: micros) ? micros : nil
    }

    /// 匯率寫給人看：210000 →「0.21」，32000000 →「32」。後面多的 0 不寫。
    public static func rateText(_ rateMicros: Int) -> String {
        let safe = max(0, rateMicros)
        let whole = safe / unit
        var fraction = String(safe % unit)
        while fraction.count < rateDigits { fraction = "0" + fraction }
        while fraction.hasSuffix("0") { fraction.removeLast() }
        return fraction.isEmpty ? Money.grouped(whole) : Money.grouped(whole) + "." + fraction
    }

    // MARK: - 帳本

    /// 每一本旅行帳本用的錢。一般的帳本不在裡面。匯率壞掉的也不在（當一般的帳本，不換算）。
    public static func table(_ ledgers: [Ledger]) -> [UUID: TravelMoney] {
        var table: [UUID: TravelMoney] = [:]
        for ledger in ledgers {
            if let money = ledger.travel, money.isValid { table[ledger.id] = money }
        }
        return table
    }

    /// 換到這一本時，金額前後的記號跟著換。一般的帳本（nil）換回台幣。
    public static func use(_ money: TravelMoney?) {
        guard let money, money.isValid else {
            Money.sign = Money.home
            Money.word = "元"
            return
        }
        let currency = money.currency
        Money.sign = currency.sign
        Money.word = currency.name
    }

    /// 一本帳某一段的支出加起來，當地的和約合台幣的。一般的帳本兩個一樣。
    public static func spent(_ rows: [Txn], money: TravelMoney?) -> (local: Int, twd: Int) {
        var total = 0
        for row in rows where row.deletedAt == nil && row.type == .expense {
            let (sum, overflow) = total.addingReportingOverflow(row.amount)
            total = overflow ? Int.max : sum
        }
        return (total, money?.twd(total) ?? total)
    }
}

extension Ledger {
    /// 是不是旅行帳本。
    public var isTravel: Bool { travel != nil }

    /// 同步收到的這一份沒有幣別、手機上原本那一份有：留著手機上的。
    /// 舊版 app 不認得幣別那一欄，它改過名字再送回來時那一欄會不見；不留的話這一本會突然變成台幣。
    /// 旅行帳本不能變回一般的帳本，所以「對方故意拿掉」這件事不會發生。
    public func keepingTravel(from old: Ledger?) -> Ledger {
        guard travel == nil, let kept = old?.travel else { return self }
        return withTravel(kept)
    }
}
