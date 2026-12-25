import FinanceCore
import Foundation

// 共用帳本：把一本帳交出去、把別人的改動收進來（多米 2026-12-22）。
// 送和收由 Features/Shared 處理，這裡只管手機上的資料。

extension LedgerModel {
    /// 自己記的。沒有共用帳本時就是全部。成就、水族館、圖鑑只算這些。
    var myTransactions: [Txn] {
        let others = SharedLedgers.shared.authors
        guard !others.isEmpty else { return allTransactions }
        return allTransactions.filter { others[$0.id] == nil }
    }

    /// 這一筆現在的樣子。畫面手上那份可能是舊的。
    func latest(_ row: Txn) -> Txn { allTransactions.first { $0.id == row.id } ?? row }
    func latest(_ item: FixedExpense) -> FixedExpense { allFixed.first { $0.id == item.id } ?? item }
    /// 那本還在不在。共用帳本可能在畫面開著時消失。
    func hasLedger(_ id: UUID) -> Bool { ledgerList.contains { $0.id == id } }

    /// 一本帳裡要一起用的東西。對帳紀錄和收據照片不送。
    func sharedItems(of id: UUID) -> [SharedItem] {
        guard !loadFailed, let ledger = savedLedgers.first(where: { $0.id == id }) else { return [] }
        var items: [SharedItem] = [.ledger(ledger)]
        var categories = Set<UUID>()
        for row in allTransactions where row.belongs(to: id) {
            items.append(.txn(row))
            categories.insert(row.categoryId)
        }
        for budget in allBudgets where budget.belongs(to: id) {
            items.append(.budget(budget))
            if let category = budget.categoryId { categories.insert(category) }
        }
        for item in allFixed where item.belongs(to: id) {
            items.append(.fixed(item))
            categories.insert(item.categoryId)
        }
        for goal in allGoals where goal.belongs(to: id) { items.append(.savings(goal)) }
        for category in categories {
            if let own = book.shared(category) { items.append(.category(own)) }
        }
        return items
    }

    /// 自己開的共用帳本上記著「我買了完整版沒」，一起記的人靠它進分帳。跟現在不一樣的才寫，寫了會跟著同步出去。
    func markOwnerFull(_ bought: Bool, ledgers ids: [UUID]) {
        guard !loadFailed else { return }
        var didWrite = false
        for id in ids {
            guard let place = savedLedgers.firstIndex(where: { $0.id == id && $0.deletedAt == nil }),
                  savedLedgers[place].ownerFull != bought else { continue }
            let ledger = savedLedgers[place].withOwnerFull(bought)
            guard (try? store.save(ledger)) != nil else { continue }
            savedLedgers[place] = ledger
            didWrite = true
        }
        if didWrite { changed() }
    }

    /// 別人開的共用帳本：開這本的人買了完整版沒。照上次同步到的；從沒收到過、自己開的、沒共用的都是 false。
    func ownerBoughtFull(_ id: UUID) -> Bool {
        let shared = SharedLedgers.shared
        guard shared.isShared(id), !shared.isOwner(id) else { return false }
        return ledgerList.first { $0.id == id }?.ownerFull == true
    }

    /// 把收到的寫進手機。編號跟別本帳的東西撞到的不收，別人不能改到這本以外的資料。
    /// 同步進度跟帳一次存：分開存的話，中間 app 被關掉，下次會把舊的當成新改的。
    /// 沒存成回傳 false，手機上的不變。
    func takeShared(_ items: [SharedItem], ledger id: UUID, progress: SharedProgress) -> Bool {
        guard !loadFailed else { return false }
        var nextBook = book
        var accepted: [SharedItem] = []
        let elsewhere = Set(allTransactions.filter { !$0.belongs(to: id) }.map(\.id))
            .union(allBudgets.filter { !$0.belongs(to: id) }.map(\.id))
            .union(allFixed.filter { !$0.belongs(to: id) }.map(\.id))
            .union(allGoals.filter { !$0.belongs(to: id) }.map(\.id))
        for item in items {
            switch item {
            case .category(let category):
                nextBook.adopt(category)
                accepted.append(item)
            case .txn(let row) where elsewhere.contains(row.id): continue
            case .budget(let budget) where elsewhere.contains(budget.id): continue
            case .fixed(let fixed) where elsewhere.contains(fixed.id): continue
            case .savings(let goal) where elsewhere.contains(goal.id): continue
            // 舊版 app 送回來的帳本沒有幣別那一欄，手機上原本有的留著，不然旅行帳本會變回台幣。
            // 「主人買了沒」那一欄：自己開的留自己寫的，別人開的照收到的（Ledger.keepingOwnerFull）。
            case .ledger(let ledger):
                let old = savedLedgers.first { $0.id == ledger.id }
                let isOwner = SharedLedgers.shared.isOwner(ledger.id)
                accepted.append(.ledger(ledger.keepingTravel(from: old).keepingOwnerFull(from: old, isOwner: isOwner)))
            default: accepted.append(item)
            }
        }
        do {
            try store.saveShared(accepted, book: nextBook == book ? nil : nextBook, progress: progress)
        } catch {
            return false
        }
        guard !accepted.isEmpty else { return true }
        book = nextBook
        var rows: [Txn] = []
        for item in accepted {
            switch item {
            case .ledger(let ledger): Self.put([ledger], into: &savedLedgers)
            case .txn(let row): rows.append(row)
            case .budget(let budget): Self.put([budget], into: &allBudgets)
            case .fixed(let fixed): Self.put([fixed], into: &allFixed)
            case .savings(let goal): Self.put([goal], into: &allGoals)
            // 分帳的結清跟同步進度存在一起（SharedLedgers.settled），不在這裡。
            case .category, .settlement: break
            }
        }
        Self.put(rows, into: &allTransactions)
        changed()
        publish()
        return true
    }

    private static func put<Item: Identifiable>(_ items: [Item], into list: inout [Item]) {
        guard !items.isEmpty else { return }
        var places = Dictionary(list.enumerated().map { ($0.element.id, $0.offset) }, uniquingKeysWith: { first, _ in first })
        for item in items {
            if let place = places[item.id] {
                list[place] = item
            } else {
                places[item.id] = list.count
                list.append(item)
            }
        }
    }

    /// 離開別人的共用帳本，或被移出去：那本從這支手機上消失。別本不受影響。
    func dropLedger(_ id: UUID) -> Bool {
        guard !loadFailed, id != Ledger.mainID else { return false }
        var ids: Set<UUID> = [id]
        ids.formUnion(allTransactions.filter { $0.belongs(to: id) }.map(\.id))
        ids.formUnion(allBudgets.filter { $0.belongs(to: id) }.map(\.id))
        ids.formUnion(allFixed.filter { $0.belongs(to: id) }.map(\.id))
        ids.formUnion(allGoals.filter { $0.belongs(to: id) }.map(\.id))
        ids.formUnion(allReconciliations.filter { $0.belongs(to: id) }.map(\.id))
        // 手機上只剩這一本的話，把「我的帳本」放回來。
        let isLast = !ledgerList.contains { $0.id != id }
        do {
            if isLast { try store.save(Ledger.main) }
            try store.purge(ids)
        } catch {
            fail(Words.Failure.saveToast)
            return false
        }
        if isLast { Self.put([Ledger.main], into: &savedLedgers) }
        savedLedgers.removeAll { $0.id == id }
        allTransactions.removeAll { $0.belongs(to: id) }
        allBudgets.removeAll { $0.belongs(to: id) }
        allFixed.removeAll { $0.belongs(to: id) }
        allGoals.removeAll { $0.belongs(to: id) }
        allReconciliations.removeAll { $0.belongs(to: id) }
        if currentLedgerId == id {
            moveTo(ledgerList.first { $0.id != id }?.id ?? Ledger.mainID)
        }
        changed()
        publish()
        return true
    }
}
