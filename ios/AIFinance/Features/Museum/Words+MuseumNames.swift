import FinanceCore

// 經營水族館裡每樣東西的名字，全館共用。別的畫面要加字，開自己的 Words.Museum〇〇，不放這裡。
// 魚名沿用圖鑑（Words.AquariumDex）和記帳小魚（Words.SmallFish），這裡只負責用代號去找，不另外抄一份。
//
// 詞彙表（補）
// | 東西或動作 | 定下來的名字 | 不叫 |
// |---|---|---|
// | 記帳拿到、蓋缸要用的 | 材料 | 資源、飼料 |
// | 收門票拿到、買魚要用的 | 門票 | 金幣、珍珠 |
// | 哪一種材料都可以當的 | 自選材料 | 萬用、任意 |

extension Words {
    enum Museum {
        /// 材料。nil 是自選。
        static func material(_ kind: MuseumKind?) -> String {
            switch kind {
            case .food?: "海藻"
            case .ride?: "礁石"
            case .fun?: "珊瑚"
            case .shop?: "貝殼"
            case nil: "自選材料"
            }
        }

        /// 用那種材料蓋出來的缸。
        static func tank(_ kind: MuseumKind) -> String {
            switch kind {
            case .food: "海藻林"
            case .ride: "岩礁"
            case .fun: "珊瑚礁"
            case .shop: "沙地"
            }
        }

        private static let halls = ["淺海館", "珊瑚館", "洄游館", "夜行館", "深海館"]

        /// 第幾個館，0 是淺海館。
        static func hall(_ index: Int) -> String {
            halls[min(max(index, 0), halls.count - 1)]
        }

        /// 魚名，用 MuseumFish.id 找。認不得的（比這一版新的存檔）只寫「魚」。
        static func fish(_ id: String) -> String {
            if let fish = Fish.named(id) { return AquariumDex.name(fish) }
            if id.hasPrefix("s"), let number = Int(id.dropFirst()), let name = SmallFish.name(number: number) {
                return name
            }
            return "魚"
        }

        static func guest(_ guest: MuseumGuest) -> String {
            switch guest {
            case .school: "校外教學"
            case .photo: "攝影社"
            case .date: "約會的人"
            }
        }
    }
}
