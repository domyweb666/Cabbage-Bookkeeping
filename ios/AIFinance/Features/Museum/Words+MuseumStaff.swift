import FinanceCore

// 員工的字。目前只有館上面那一條「下一樣」要用的，員工的視窗做了再補。
extension Words {
    enum Staff {
        static func name(_ kind: MuseumStaffKind) -> String {
            switch kind {
            case .clerk: "售票員"
            case .keeper: "飼育員"
            case .guide: "導覽員"
            case .buyer: "採購員"
            }
        }

        /// 「下一樣：請售票員」「下一樣：售票員培訓到 2 級」
        static func chipNext(_ kind: MuseumStaffKind, level: Int) -> String {
            level <= 1 ? "下一樣：請\(name(kind))" : "下一樣：\(name(kind))培訓到 \(level) 級"
        }

        /// 「可以請售票員了」「售票員可以培訓到 2 級了」
        static func chipReady(_ kind: MuseumStaffKind, level: Int) -> String {
            level <= 1 ? "可以請\(name(kind))了" : "\(name(kind))可以培訓到 \(level) 級了"
        }
    }
}
