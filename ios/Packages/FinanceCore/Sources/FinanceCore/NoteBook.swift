import Foundation

/// 備註欄下面可以直接點的一句：以前寫過的備註，和它上次記在哪一類。
public struct NoteSuggestion: Identifiable, Hashable, Sendable {
    public let note: String
    /// 最近一次寫這句時記的分類。還沒選分類的話，點了順便選它。
    public let categoryId: UUID
    /// 寫過幾次。
    public let count: Int

    public var id: String { note }
}

/// 備註字典：記得以前寫過哪些備註，打字的時候拿出來直接選（多米 2026-12-15）。
/// 用一批紀錄建一次，同一句合成一筆、照最近用過的排好；之後每打一個字只在這份清單裡找，不回頭掃全部紀錄。
public struct NoteBook: Sendable {
    struct Entry: Hashable, Sendable {
        let note: String
        /// 比對用的：英文一律小寫，打 uber 找得到 Uber。
        let folded: String
        let type: TxType
        /// 最近一次記在哪一類。
        var categoryId: UUID
        /// 記過的每一類。選了分類時，用這個判斷「這一類寫過這句」。
        var categories: Set<UUID>
        var lastDay: String
        var lastCreatedAt: Date
        var count: Int

        /// 這一筆是不是比目前記得的那次更近：先比日期，同一天再比記下的時間。
        func isOlder(than row: Txn) -> Bool {
            if row.occurredOn != lastDay { return row.occurredOn > lastDay }
            return row.createdAt > lastCreatedAt
        }
    }

    /// 支出的「紅包」和收入的「紅包」是兩句，各記各的。
    private struct Key: Hashable {
        let type: TxType
        let note: String
    }

    /// 最近用過的在前面。
    let entries: [Entry]

    /// 只看沒刪掉、有寫備註的。固定支出自動記的不算：那句是設定時取的名字，不是記帳時打的。
    public init(_ rows: [Txn] = []) {
        var found: [Key: Entry] = [:]
        for row in rows where row.deletedAt == nil && row.fixed == nil {
            let note = Self.trimmed(row.note)
            if note.isEmpty { continue }
            let key = Key(type: row.type, note: note)
            guard var entry = found[key] else {
                found[key] = Entry(
                    note: note, folded: note.lowercased(), type: row.type, categoryId: row.categoryId,
                    categories: [row.categoryId], lastDay: row.occurredOn, lastCreatedAt: row.createdAt, count: 1
                )
                continue
            }
            entry.count += 1
            entry.categories.insert(row.categoryId)
            if entry.isOlder(than: row) {
                entry.categoryId = row.categoryId
                entry.lastDay = row.occurredOn
                entry.lastCreatedAt = row.createdAt
            }
            found[key] = entry
        }
        entries = found.values.sorted(by: Self.moreRecent)
    }

    /// 這一種（支出或收入）有沒有寫過備註。沒有的話，建議那一排整個不用出現。
    public func hasNotes(_ type: TxType) -> Bool {
        entries.contains { $0.type == type }
    }

    /// 備註欄現在的字對得上的句子，最多 limit 句。
    /// - 只給同一種（支出或收入）的。
    /// - 還沒打字：已經選了分類，那一類寫過的排前面，其他的接後面。
    /// - 有打字：開頭對上的排前面，中間包含的接後面；跟打的字一模一樣的不用列。
    /// 每一段裡面都是最近用過的先。
    public func suggestions(
        matching query: String, type: TxType, categoryId: UUID?, limit: Int = 8
    ) -> [NoteSuggestion] {
        guard limit > 0 else { return [] }
        let typed = Self.trimmed(query)
        let same = entries.filter { $0.type == type }
        let ordered: [Entry]
        if typed.isEmpty {
            ordered = Self.categoryFirst(same, categoryId)
        } else {
            let key = typed.lowercased()
            let others = same.filter { $0.note != typed }
            let leading = others.filter { $0.folded.hasPrefix(key) }
            let inside = others.filter { !$0.folded.hasPrefix(key) && $0.folded.contains(key) }
            ordered = leading + inside
        }
        return ordered.prefix(limit).map {
            NoteSuggestion(note: $0.note, categoryId: $0.categoryId, count: $0.count)
        }
    }

    private static func categoryFirst(_ entries: [Entry], _ categoryId: UUID?) -> [Entry] {
        guard let categoryId else { return entries }
        let mine = entries.filter { $0.categories.contains(categoryId) }
        let rest = entries.filter { !$0.categories.contains(categoryId) }
        return mine + rest
    }

    /// 最近用過的排前面。完全同時的照字排，每次順序才一樣。
    private static func moreRecent(_ first: Entry, _ second: Entry) -> Bool {
        if first.lastDay != second.lastDay { return first.lastDay > second.lastDay }
        if first.lastCreatedAt != second.lastCreatedAt { return first.lastCreatedAt > second.lastCreatedAt }
        return first.note < second.note
    }

    private static func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
