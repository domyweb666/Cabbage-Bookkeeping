import Foundation

// 分帳結算：誰給誰，筆數最少。
// 做法：先把人分成幾組，每一組裡多付的和少付的加起來剛好是 0。一組 k 個人只要 k-1 筆，
// 所以組分得越多，筆數越少。人數在 exactLimit 以內時，每一種分法都試過，保證最少。

extension SplitSettle {
    /// 幾個人以內保證筆數最少。超過就用「欠最多的先給多付最多的」，一樣對得上，只是不保證最少。
    static let exactLimit = 12

    private struct Balance {
        let id: String
        var net: Int
    }

    /// balances：每個人「付的減掉該分攤的」，全部加起來要是 0。加起來不是 0 就回空的。
    /// 結果照「給的人、收的人」的編號排，每支手機算出來一樣。
    public static func transfers(balances: [String: Int]) -> [SplitTransfer] {
        let rows = balances
            .filter { $0.value != 0 }
            .map { Balance(id: $0.key, net: $0.value) }
            .sorted { $0.id < $1.id }
        guard !rows.isEmpty, rows.reduce(0, { $0 + $1.net }) == 0 else { return [] }
        let groups = rows.count <= exactLimit
            ? zeroSumGroups(rows.map { $0.net })
            : [Array(rows.indices)]
        var list: [SplitTransfer] = []
        for group in groups {
            list += pairUp(group.map { rows[$0] })
        }
        return list.sorted { ($0.from, $0.to) < ($1.from, $1.to) }
    }

    /// 把人分成最多組，每一組加起來是 0。回傳每一組裡的人是第幾個。
    /// best[mask]：mask 裡的這些人，最多可以湊出幾組加起來是 0 的。
    static func zeroSumGroups(_ nets: [Int]) -> [[Int]] {
        let size = nets.count
        guard size > 0, size <= exactLimit else { return size > 0 ? [Array(0..<size)] : [] }
        let full = (1 << size) - 1
        var sums = [Int](repeating: 0, count: full + 1)
        var best = [Int](repeating: 0, count: full + 1)
        for mask in 1...full {
            sums[mask] = sums[mask & (mask - 1)] + nets[mask.trailingZeroBitCount]
            var top = 0
            var rest = mask
            while rest != 0 {
                let bit = rest & -rest
                top = max(top, best[mask ^ bit])
                rest ^= bit
            }
            best[mask] = top + (sums[mask] == 0 ? 1 : 0)
        }
        // 從全部的人往回一個一個拿掉，剩下的人加起來又變回 0 的時候，剛剛拿掉的那幾個就是一組。
        var groups: [[Int]] = []
        var current: [Int] = []
        var mask = full
        while mask != 0 {
            let need = best[mask] - (sums[mask] == 0 ? 1 : 0)
            var pick: Int?
            for index in 0..<size where mask & (1 << index) != 0 && best[mask ^ (1 << index)] == need {
                pick = index
                break
            }
            guard let index = pick else { break }
            current.append(index)
            mask ^= 1 << index
            if sums[mask] == 0 {
                groups.append(current)
                current = []
            }
        }
        // 走不到這裡；真的發生就把剩下的人當一組，錢還是對得上。
        if mask != 0 {
            for index in 0..<size where mask & (1 << index) != 0 { current.append(index) }
        }
        if !current.isEmpty { groups.append(current) }
        return groups
    }

    /// 一組裡面：欠最多的先給多付最多的，給完一個換下一個。k 個人最多 k-1 筆。
    private static func pairUp(_ group: [Balance]) -> [SplitTransfer] {
        func bigger(_ left: Balance, _ right: Balance) -> Bool {
            left.net != right.net ? left.net > right.net : left.id < right.id
        }
        var givers = group.filter { $0.net < 0 }.map { Balance(id: $0.id, net: -$0.net) }.sorted(by: bigger)
        var takers = group.filter { $0.net > 0 }.sorted(by: bigger)
        var list: [SplitTransfer] = []
        var giver = 0
        var taker = 0
        while giver < givers.count, taker < takers.count {
            let amount = min(givers[giver].net, takers[taker].net)
            list.append(SplitTransfer(from: givers[giver].id, to: takers[taker].id, amount: amount))
            givers[giver].net -= amount
            takers[taker].net -= amount
            if givers[giver].net == 0 { giver += 1 }
            if takers[taker].net == 0 { taker += 1 }
        }
        return list
    }
}
