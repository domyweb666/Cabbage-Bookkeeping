import Foundation

/// 台灣電子發票證明聯左邊那個 QR 碼讀出來的內容。
///
/// 前 77 碼是固定欄位：發票號碼 10、開立日期 7（民國 yyyMMdd）、隨機碼 4、
/// 銷售額 8（十六進位）、總計額 8（十六進位）、買方統編 8、賣方統編 8、加密驗證 24。
/// 後面用冒號隔開：營業人自用區、這張 QR 的品目筆數、總品目筆數、中文編碼（0 Big5、1 UTF-8、2 Base64），
/// 接著每三格一組：品名、數量、單價。右邊那個 QR 碼以 ** 開頭，裝左邊放不下的品項，這裡不讀，只認得出是它。
/// 規格：財政部「電子發票證明聯一維及二維條碼規格說明」Ver 1.9（111 年 5 月 10 日）貳、二。
public struct InvoiceQR: Hashable, Sendable {
    public struct Item: Hashable, Sendable {
        public let name: String
        public let quantity: String
        public let unitPrice: String
    }

    /// 字軌加號碼，例如 AB12345678。
    public let number: String
    /// 開立日期，換成西元 yyyy-MM-dd。
    public let day: String
    public let randomCode: String
    /// 未稅的銷售額（元）。
    public let salesAmount: Int
    /// 含稅的總計額（元），記帳用這個。
    public let total: Int
    public let buyerId: String
    public let sellerId: String
    /// 左邊 QR 碼裝得下的品項，可能是空的。
    public let items: [Item]

    /// 第一個品名，沒有就是 nil。
    public var firstItemName: String? { items.first?.name }

    static let fixedLength = 77

    /// 讀不出來的原因。畫面照這個決定要說哪一句。
    public enum ReadError: Error, Hashable, Sendable {
        /// 右邊那個（** 開頭），只裝接下去的品項。要掃左邊的。
        case rightCode
        /// 不是電子發票的 QR 碼。
        case notInvoice
        /// 開頭像發票，可是不到 77 碼。
        case tooShort
        /// 隨機碼或統編不是數字。
        case badField
        /// 銷售額或總計額不是十六進位。
        case badAmount
        /// 開立日期不存在，或早到不可能有電子發票。
        case badDay
    }

    /// 解不出來一律回傳 nil。要知道原因用 read。
    public static func parse(_ text: String) -> InvoiceQR? {
        try? read(text).get()
    }

    /// 是不是右邊那個 QR 碼。
    public static func isRightCode(_ text: String) -> Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("**")
    }

    /// 讀左邊那個 QR 碼。品項讀不出來不算失敗，items 是空的而已。
    public static func read(_ text: String) -> Result<InvoiceQR, ReadError> {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.hasPrefix("**") else { return .failure(.rightCode) }
        let chars = Array(trimmed)
        // 先看開頭十碼像不像字軌號碼，不像就不是發票；像了才談長度夠不夠。
        guard chars.count >= 10 else { return .failure(.notInvoice) }
        let number = String(chars[0..<10])
        guard number.prefix(2).allSatisfy({ $0.isASCII && $0.isUppercase && $0.isLetter }),
              isDigits(number.dropFirst(2))
        else { return .failure(.notInvoice) }
        guard chars.count >= fixedLength else { return .failure(.tooShort) }
        guard chars[0..<fixedLength].allSatisfy(\.isASCII) else { return .failure(.notInvoice) }

        func field(_ start: Int, _ length: Int) -> String { String(chars[start..<(start + length)]) }

        guard let day = westernDay(field(10, 7)) else { return .failure(.badDay) }
        let randomCode = field(17, 4)
        guard isDigits(randomCode[...]) else { return .failure(.badField) }
        guard let sales = hex(field(21, 8)), let total = hex(field(29, 8)) else { return .failure(.badAmount) }
        let buyer = field(37, 8)
        let seller = field(45, 8)
        guard isDigits(buyer[...]), isDigits(seller[...]) else { return .failure(.badField) }

        let rest = String(chars[fixedLength...])
        return .success(InvoiceQR(
            number: number, day: day, randomCode: randomCode, salesAmount: sales, total: total,
            buyerId: buyer, sellerId: seller, items: items(in: rest)
        ))
    }

    /// 八碼十六進位。Int(_:radix:) 會收正負號，這裡只收 0-9、A-F。
    private static func hex(_ text: String) -> Int? {
        guard text.allSatisfy({ $0.isASCII && $0.isHexDigit }) else { return nil }
        return Int(text, radix: 16)
    }

    private static func isDigits(_ text: Substring) -> Bool {
        !text.isEmpty && text.allSatisfy { $0.isASCII && $0.isNumber }
    }

    /// 民國 yyyMMdd 換成西元 yyyy-MM-dd，日期不存在就是 nil。
    static func westernDay(_ text: String) -> String? {
        guard text.count == 7, isDigits(text[...]),
              let year = Int(text.prefix(3)),
              let month = Int(text.dropFirst(3).prefix(2)),
              let day = Int(text.suffix(2))
        else { return nil }
        // 電子發票民國 95 年才開始試辦，再早的一定是讀錯。
        guard year >= 95 else { return nil }
        let western = year + 1911
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let parts = DateComponents(year: western, month: month, day: day)
        guard parts.isValidDate(in: calendar) else { return nil }
        return String(format: "%04d-%02d-%02d", western, month, day)
    }

    /// 冒號後面那段。格式不對就當沒有品項，固定欄位照樣能用。
    static func items(in rest: String) -> [Item] {
        guard rest.hasPrefix(":") else { return [] }
        // 第一格是冒號前面的空字串。
        var fields = rest.split(separator: ":", omittingEmptySubsequences: false).dropFirst().map(String.init)
        // 營業人自用區、品目筆數、總品目筆數、中文編碼。
        guard fields.count >= 4 else { return [] }
        let encoding = fields[3]
        fields = Array(fields.dropFirst(4))
        if encoding == "2" {
            // Base64：後面整段是編過的，解開後一樣是冒號隔開。
            guard let decoded = decodeBase64(fields.joined(separator: ":")) else { return [] }
            fields = decoded.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        }
        var items: [Item] = []
        var i = 0
        while i < fields.count {
            let name = fields[i].trimmingCharacters(in: .whitespacesAndNewlines)
            // 左邊裝不下時會斷在一半（數量、單價在右邊那個），有品名就先收。
            let quantity = i + 1 < fields.count ? fields[i + 1].trimmingCharacters(in: .whitespaces) : ""
            let unitPrice = i + 2 < fields.count ? fields[i + 2].trimmingCharacters(in: .whitespaces) : ""
            if !name.isEmpty, encoding != "0" || name.allSatisfy(\.isASCII) {
                // Big5（0）：字串到這裡已經被相機猜過編碼，中文認不回來，只留英數的品名，其他略過。
                items.append(Item(name: name, quantity: quantity, unitPrice: unitPrice))
            }
            i += 3
        }
        return items
    }

    /// 左邊那個可能把 Base64 切在一半：解不開就從尾巴四碼四碼丟，最多丟兩次。
    private static func decodeBase64(_ text: String) -> String? {
        var chars = Array(text.trimmingCharacters(in: .whitespacesAndNewlines))
        chars.removeLast(chars.count % 4)
        for _ in 0..<3 {
            guard !chars.isEmpty else { return nil }
            if let data = Data(base64Encoded: String(chars)), let decoded = String(data: data, encoding: .utf8) {
                return decoded
            }
            chars.removeLast(4)
        }
        return nil
    }
}
