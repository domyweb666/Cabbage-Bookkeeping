import FinanceCore
import Foundation

// 接手水族館（多米 2026-12-27）：欠款、裝修、星等、開場的信。規則在 FinanceCore 的 MuseumTakeover，這裡只管存。
// 都走 updateMuseum：規則說不行、沒存成都當沒做，館不動。

extension LedgerModel {
    /// 欠款現在的樣子。
    var museumDebt: MuseumDebt { MuseumTakeover.debt(museum, today: today, days: days) }

    /// 還一期，回傳亮了哪一塊。這週的還過了、門票不夠、已經還完、沒存成都是 nil。
    func payMuseumDebt() -> MuseumPiece? {
        let day = today
        let calendar = days
        var piece: MuseumPiece?
        let saved = updateMuseum { state in
            let next = MuseumTakeover.debt(state, today: day, days: calendar).nextPiece
            guard MuseumTakeover.payDebt(&state, today: day, days: calendar) else { return false }
            piece = next
            return true
        }
        return saved ? piece : nil
    }

    /// 做一項裝修。欠款沒還完、做過了、門票不夠、沒存成都回 false。
    func refitMuseum(_ refit: MuseumRefit) -> Bool {
        updateMuseum { state in MuseumTakeover.refit(refit, state: &state) }
    }

    /// 信（或舊玩家的說明）看過了。已經看過、沒存成回 false，沒存成的下次進館還會再出來。
    @discardableResult
    func markMuseumIntroSeen() -> Bool {
        updateMuseum { state in MuseumTakeover.markIntroSeen(&state) }
    }

    /// 星等比慶祝過的高就記下來，回傳升到幾星。沒升、沒存成是 nil。
    @discardableResult
    func noteMuseumStars() -> Int? {
        var level: Int?
        let saved = updateMuseum { state in
            level = MuseumTakeover.noteStars(&state)
            return level != nil
        }
        return saved ? level : nil
    }
}
