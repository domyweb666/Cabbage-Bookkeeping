import Foundation

/// 金額一律是整數（新台幣元），不用浮點數。
public enum Money {
    /// 1234 → "1,234"。不依賴裝置語系。
    public static func grouped(_ amount: Int) -> String {
        let negative = amount < 0
        let digits = Array(String(abs(amount)))
        var out: [Character] = []
        for (i, ch) in digits.enumerated() {
            if i > 0 && (digits.count - i) % 3 == 0 { out.append(",") }
            out.append(ch)
        }
        return (negative ? "-" : "") + String(out)
    }

    /// 台幣的記號。
    public static let home = "NT$"
    /// 現在這本帳金額前面的記號。平常是 NT$；換到旅行帳本時 app 會換成當地的（Travel.use），例如 ¥。
    /// 只有 app 在主執行緒換帳本時改，小工具讀到快照時改。
    public static var sign = home
    /// 現在這本帳金額後面的字：「120 元」的元。旅行帳本是當地的錢的名字，例如日圓。
    public static var word = "元"

    /// 1234 → "NT$1,234"。旅行帳本裡是當地的寫法，例如 "¥1,234"。
    public static func format(_ amount: Int) -> String {
        sign + grouped(amount)
    }

    /// 一定寫成台幣："NT$1,234"。旅行帳本的「約合台幣」用。
    public static func twd(_ amount: Int) -> String {
        home + grouped(amount)
    }

    /// 「1,234 元」。旅行帳本裡是「1,234 日圓」。
    public static func worded(_ amount: Int) -> String {
        grouped(amount) + " " + word
    }

    /// 清單上的寫法：支出不加減號 "188"，收入 "+52,000"。
    public static func listed(_ amount: Int, type: TxType) -> String {
        (type == .expense ? "" : "+") + grouped(amount)
    }

    /// 解析使用者在金額欄輸入的文字：接受全形數字、千分位、前後空白；其他一律拒絕。
    public static func parse(_ text: String) -> Int? {
        var digits = ""
        for scalar in text.unicodeScalars {
            switch scalar.value {
            case 0x30...0x39:
                digits.unicodeScalars.append(scalar)
            case 0xFF10...0xFF19:
                digits.unicodeScalars.append(Unicode.Scalar(scalar.value - 0xFEE0)!)
            case 0x2C, 0xFF0C, 0x20, 0x3000:
                continue
            default:
                return nil
            }
        }
        guard !digits.isEmpty, digits.count <= 9, let value = Int(digits), value > 0 else { return nil }
        return value
    }
}
