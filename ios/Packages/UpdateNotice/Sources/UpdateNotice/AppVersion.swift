import Foundation

/// 版本號逐段比較：用「.」切開，每段當整數比，缺的段當 0。
/// 1.10 大於 1.9，1.2 等於 1.2.0。有任何一段不是數字就比不了（回 nil），呼叫的地方當作沒有新版本。
public enum AppVersion {
    /// 切成一段一段的整數。空字串、空的段、帶字母或符號的段都回 nil。
    public static func parts(_ text: String) -> [Int]? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        var result: [Int] = []
        for piece in trimmed.split(separator: ".", omittingEmptySubsequences: false) {
            guard !piece.isEmpty, piece.allSatisfy({ $0.isASCII && $0.isNumber }), let number = Int(piece) else {
                return nil
            }
            result.append(number)
        }
        return result
    }

    /// 左邊比右邊舊是 orderedAscending，一樣是 orderedSame，比較新是 orderedDescending。
    public static func compare(_ left: String, _ right: String) -> ComparisonResult? {
        guard let a = parts(left), let b = parts(right) else { return nil }
        for index in 0..<max(a.count, b.count) {
            let x = index < a.count ? a[index] : 0
            let y = index < b.count ? b[index] : 0
            if x != y {
                return x < y ? .orderedAscending : .orderedDescending
            }
        }
        return .orderedSame
    }

    /// candidate 是不是比 base 新。比不了算「不是」。
    public static func isNewer(_ candidate: String, than base: String) -> Bool {
        compare(candidate, base) == .orderedDescending
    }

    /// 兩個版本號是不是同一版（1.2 和 1.2.0 算同一版）。比不了時看字是不是一模一樣。
    public static func isSame(_ left: String, _ right: String) -> Bool {
        if let result = compare(left, right) {
            return result == .orderedSame
        }
        return left == right
    }

    /// 最後一段加一，給測試開關「模擬有新版本」用。看不懂的版本號回 nil。
    public static func bumped(_ text: String) -> String? {
        guard var numbers = parts(text), let last = numbers.last else { return nil }
        numbers[numbers.count - 1] = last + 1
        return numbers.map(String.init).joined(separator: ".")
    }
}
