import CoreGraphics
import FinanceCore
import Foundation

// 記帳小魚照金額畫大小、偶爾是稀有色（多米 2026-12-22）。規則都在這一個檔，數字要改就改這裡。
// - 大小：看那一筆花了多少。不照金額直接放大，不然一萬的房租會是五十塊飲料的兩百倍大，所以分四階。
//   門檻是固定的金額，不跟別筆比，同一條魚不會因為又記了別筆就變大變小。
// - 稀有色：每一筆帳從自己的 id 算，二十條裡大約一條。算法是固定的（FNV-1a），同一筆每次開 app 都一樣。
//   不能用 Swift 內建的 hashValue／Hasher：那個每次啟動的種子不同。
// 這裡只有算法，不碰畫面，哪裡都能叫。

enum SmallFishRules {
    /// 花到多少畫成中的、大的、特大的。不到 200 是小的。
    static let mediumFrom: Int = 200
    static let largeFrom: Int = 1_000
    static let hugeFrom: Int = 5_000
    /// 幾條裡有一條是稀有色。
    static let rareOneIn: UInt64 = 20
    /// 地圖上的小缸（還有調缸視窗那一缸）最大只畫到幾倍：缸才 96 點高，12 條都畫 2 倍會擠成一團。
    /// 缸內頁照實畫到 2.5 倍。
    static let mapScaleCap: CGFloat = 1.5
    /// 稀有色那張圖的名字：一般版的名字後面接這個（Fish-Small-3-Rare、FishSheet-Small-3-Rare）。
    static let rareSuffix: String = "-Rare"

    /// 畫成哪一階。
    enum Size: Int {
        case small
        case medium
        case large
        case huge

        /// 缸裡畫成幾倍。
        var scale: CGFloat {
            switch self {
            case .small: return 1
            case .medium: return 1.5
            case .large: return 2
            case .huge: return 2.5
            }
        }
    }

    /// 這個金額是哪一階。
    static func size(amount: Int) -> Size {
        if amount >= hugeFrom { return .huge }
        if amount >= largeFrom { return .large }
        if amount >= mediumFrom { return .medium }
        return .small
    }

    // MARK: - 稀有色

    /// 這一筆是不是稀有色。只有支出有魚，收入一律不是。
    /// 正式版照那一筆的 id 算。畫面測試（資料放記憶體、或帶 -wipeStore）的 id 每次跑都不一樣，
    /// 所以預設沒有稀有色（別的測試才不會偶爾多跳一張小卡）；帶 -rareFish 才有，而且改照日期、分類、金額算，每次跑都一樣。
    /// AppConfig 的參數只有 Debug 版才認，正式版走不到測試那一段。
    static func isRare(_ row: Txn) -> Bool {
        guard row.type == .expense else { return false }
        let config: AppConfig = AppConfig.current
        if config.inMemory || config.wipe {
            guard config.rareFish else { return false }
            return isRare(key: testKey(row))
        }
        return isRare(key: row.id.uuidString)
    }

    /// 這串字算出來是不是稀有色。
    static func isRare(key: String) -> Bool {
        stableHash(key) % rareOneIn == 0
    }

    /// FNV-1a（64 位元）再把高低兩半折在一起。同一串字永遠算出同一個數字，跟哪一次啟動、哪一支手機都無關。
    static func stableHash(_ text: String) -> UInt64 {
        var value: UInt64 = 14_695_981_039_346_656_037
        let prime: UInt64 = 1_099_511_628_211
        for byte in text.utf8 {
            value ^= UInt64(byte)
            value = value &* prime
        }
        return value ^ (value >> 32)
    }

    /// 畫面測試用的那串字：前綴、日期、分類編號、金額。
    /// 前綴是挑過的：示範資料 byCategory（今天 11/25）裡 11/12 那筆購物 800 剛好是稀有色，
    /// 今天記一筆日用 100 也是，娛樂 100 不是。改了前綴或格式，AquariumTests、AquariumDexTests 的稀有色測試要跟著改。
    private static func testKey(_ row: Txn) -> String {
        let number: Int = Categories.find(row.categoryId)?.number ?? 0
        return "demo327|\(row.occurredOn)|\(number)|\(row.amount)"
    }
}

/// 缸裡的一條記帳小魚要怎麼畫。
struct TankSmallFish {
    /// 轉身圖的名字。nil 就用共用的灰階小魚，乘上分類的顏色。
    let sheet: String?
    /// 畫成幾倍（1、1.5、2、2.5）。
    let scale: CGFloat
}
