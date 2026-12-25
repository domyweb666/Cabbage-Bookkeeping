import Foundation

// 手錶記帳：手機和手錶之間傳的兩包資料，加上手機這邊防重複的規則。
//
// 這個檔只能用 Foundation，也不能用到 FinanceCore 別的型別：
// 手錶 target 是直接把這一個檔編進去的（project.yml 的 BaicaiWatch），沒有引用整包 FinanceCore。
// 手錶有 32 位元的機型，所以數字只放金額（最多八位數，放得下），時間用 Double，其他用字串。
//
// 要加欄位：加成「可以沒有」的（Optional），兩邊新舊版本混著也讀得懂，版本號不用動。
// 只有舊版讀了會記錯帳的改法才加版本號。

/// 手錶上的一顆分類按鈕。
public struct WatchCategory: Codable, Hashable, Identifiable, Sendable {
    public let id: UUID
    public let name: String
    /// SF Symbols 的名字。
    public let icon: String
    /// 色塊是哪一組：food、transport、home、shopping、other。手錶不認得的當 other。
    public let tint: String

    public init(id: UUID, name: String, icon: String, tint: String) {
        self.id = id
        self.name = name
        self.icon = icon
        self.tint = tint
    }
}

/// 手機給手錶的一小包：買了沒、現在哪一本帳、能選哪幾個分類、這個月還能花多少。
public struct WatchContext: Codable, Hashable, Sendable {
    public static let currentSchema = 1
    public static let maxCategories = 8

    public let schemaVersion: Int
    /// 買了完整版沒有。沒買的話下面的分類和預算都是空的。
    public let isUnlocked: Bool
    /// 手機現在開著的那一本。手錶記的帳會帶著它回來，之後手機換了本也不會記錯本。
    public let ledgerId: UUID
    public let ledgerName: String
    /// 金額前面的記號。平常是 NT$，旅行帳本是當地的，例如 ¥。
    public let sign: String
    public let categories: [WatchCategory]
    /// 「還能花 NT$3,200」那一行，手機寫好整句。沒訂預算是 nil。
    public let budgetLine: String?

    public init(
        isUnlocked: Bool, ledgerId: UUID, ledgerName: String, sign: String,
        categories: [WatchCategory], budgetLine: String?
    ) {
        self.schemaVersion = Self.currentSchema
        self.isUnlocked = isUnlocked
        self.ledgerId = ledgerId
        self.ledgerName = ledgerName
        self.sign = sign
        self.categories = Array(categories.prefix(Self.maxCategories))
        self.budgetLine = budgetLine
    }

    /// 這支手錶 app 讀不讀得懂。手機比手錶新很多的時候才會是 false。
    public var isReadable: Bool { schemaVersion <= Self.currentSchema }
}

/// 手錶記的一筆。只有支出，沒有備註。
public struct WatchEntry: Codable, Hashable, Identifiable, Sendable {
    public static let currentSchema = 1

    public let schemaVersion: Int
    /// 手錶產生的隨機編號。手機用它認同一筆，送到兩次也只記一次；記進帳本的那一筆也用這個編號。
    public let id: UUID
    public let amount: Int
    public let categoryId: UUID
    /// 在手錶上按下去的時間，1970 年起算的秒數。
    public let createdAt: Double
    /// 按下去時手錶上顯示的那一本。舊資料或讀不到是 nil，手機就記進現在那一本。
    public let ledgerId: UUID?

    public init(id: UUID = UUID(), amount: Int, categoryId: UUID, createdAt: Double, ledgerId: UUID?) {
        self.schemaVersion = Self.currentSchema
        self.id = id
        self.amount = amount
        self.categoryId = categoryId
        self.createdAt = createdAt
        self.ledgerId = ledgerId
    }

    /// 金額在 1 到八位數之間才收。
    public var isValid: Bool { amount > 0 && amount <= WatchAmount.maxAmount }
}

/// 手錶數字鍵的規則：最多八位數，跟手機的金額欄一樣。
public enum WatchAmount {
    public static let maxDigits = 8
    public static let maxAmount = 99_999_999

    /// 按了一個數字鍵。超過八位數就不動。
    public static func typing(_ digit: Int, after amount: Int) -> Int {
        guard (0...9).contains(digit), amount >= 0, amount <= maxAmount / 10 else { return amount }
        return amount * 10 + digit
    }

    /// 按了倒退鍵。
    public static func deleting(_ amount: Int) -> Int { max(amount, 0) / 10 }

    /// 1234 → "1,234"。
    public static func grouped(_ amount: Int) -> String {
        let digits = Array(String(max(amount, 0)))
        var out = ""
        for (i, ch) in digits.enumerated() {
            if i > 0, (digits.count - i) % 3 == 0 { out.append(",") }
            out.append(ch)
        }
        return out
    }
}

/// 兩包資料怎麼裝進 WatchConnectivity 的字典：轉成 JSON 放在一個欄位裡。
public enum WatchWire {
    public static let key = "payload"

    public static func pack<T: Encodable>(_ value: T) -> [String: Any]? {
        guard let data = try? JSONEncoder().encode(value) else { return nil }
        return [key: data]
    }

    /// 讀不懂回 nil。版本比這支新的也照樣回，要不要用由 isReadable 決定。
    public static func context(from dictionary: [String: Any]) -> WatchContext? {
        unpack(dictionary)
    }

    /// 讀不懂或金額不對回 nil。
    public static func entry(from dictionary: [String: Any]) -> WatchEntry? {
        guard let entry: WatchEntry = unpack(dictionary), entry.isValid else { return nil }
        return entry
    }

    private static func unpack<T: Decodable>(_ dictionary: [String: Any]) -> T? {
        guard let data = dictionary[key] as? Data else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }
}

/// 手機收到手錶的帳，先放這裡再記進帳本。
/// waiting：收下了、還沒記進帳本的。done：記過的編號，同一筆再送來就不收。
public struct WatchInbox: Codable, Hashable, Sendable {
    /// 記過的編號留最近幾筆。手錶重送只會發生在剛送的那幾筆，留這麼多很夠。
    public static let maxDone = 300

    public private(set) var waiting: [WatchEntry] = []
    public private(set) var done: [UUID] = []

    public init() {}

    /// 收下一筆。已經記過、已經在等、金額不對的都不收，回傳 false。
    @discardableResult
    public mutating func receive(_ entry: WatchEntry) -> Bool {
        guard entry.isValid, !done.contains(entry.id), !waiting.contains(where: { $0.id == entry.id }) else {
            return false
        }
        waiting.append(entry)
        return true
    }

    /// 這一筆記進帳本了（或帳本裡本來就有）：從等的那一排拿掉，編號記下來。
    public mutating func finish(_ id: UUID) {
        waiting.removeAll { $0.id == id }
        guard !done.contains(id) else { return }
        done.append(id)
        if done.count > Self.maxDone { done.removeFirst(done.count - Self.maxDone) }
    }
}
