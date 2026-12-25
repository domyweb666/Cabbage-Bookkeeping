import Foundation

// 記一筆的畫面要問水族館的事：這一類拿哪一種材料、下一筆會拿到幾份。

extension MuseumKind {
    /// 這個分類拿哪一種材料。自己新增的看使用者選它算在哪一組（TxCategory.bidGroup），沒選是 nil（自選）。
    /// 收入、住家、身體這些也是 nil。
    public init?(category: TxCategory) {
        guard let group = WeeklyBidGroup.of(category) else { return nil }
        self.init(group: group.categoryGroup)
    }
}

extension MuseumGain {
    /// 自選材料幾份。「今天沒花錢」的提示用。
    public init(free count: Int) {
        self.init(kind: nil, count: count)
    }
}

extension MuseumRules {
    /// 今天自己記了幾筆，算法跟發材料的一樣。
    public static func entryCount(
        today: String, transactions: [Txn], reconciliations: [Reconciliation], days: Days
    ) -> Int {
        entries(writtenOn: today, transactions: transactions, reconciliations: reconciliations, days: days).count
    }

    /// 今天發過材料的那幾筆各拿了什麼，照記下的先後。今天還沒拿過是空的。
    /// 刪掉的那幾筆不在了，只回還在的，所以可能比 today.credited 少。
    /// 分類照現在的算：拿完才改分類的，這裡會跟當初拿到的不一樣。
    public static func todayGains(
        _ state: MuseumState, today: String, transactions: [Txn], reconciliations: [Reconciliation] = [],
        days: Days, params: MuseumParams = .standard, kindOf: (Txn) -> MuseumKind? = MuseumRules.builtInKind(of:)
    ) -> [MuseumGain] {
        guard let current = state.today, current.day == today, current.credited > 0 else { return [] }
        let rows = entries(writtenOn: today, transactions: transactions, reconciliations: reconciliations, days: days)
        return zip(rows.prefix(current.credited), params.perEntry).map { row, count in
            MuseumGain(kind: kindOf(row), count: count)
        }
    }

    /// 現在再記一筆會拿到幾份。written 是今天已經記了幾筆（entryCount）。
    /// 刪掉再記的那幾筆已經拿過了，是 0。
    public static func nextGain(
        _ state: MuseumState, today: String, written: Int, params: MuseumParams = .standard
    ) -> Int {
        guard today > (state.lastDay ?? "") else { return 0 }
        var credited = 0
        if let current = state.today {
            guard current.day <= today else { return 0 }
            if current.day == today {
                guard !current.noSpend else { return 0 }
                credited = current.credited
            }
        }
        guard written >= credited, params.perEntry.indices.contains(written) else { return 0 }
        return params.perEntry[written]
    }
}
