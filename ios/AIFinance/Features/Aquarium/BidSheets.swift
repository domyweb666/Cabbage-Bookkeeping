import FinanceCore
import SwiftUI

// 每週喊價的三種視窗從這裡開（多米 2026-12-23），主畫面和水族館頁共用。

/// 要開哪一種。視窗要用的東西都放在裡面，揭曉後階段變了，開著的視窗也不會變空。
enum BidSheetKind: Identifiable, Hashable {
    /// 喊這一週。
    case bid
    /// 改喊一次。
    case change
    /// 看那一週的魚有沒有留下來。
    case reveal(WeeklyBid, isLastWeek: Bool)

    var id: String {
        switch self {
        case .bid: return "bid"
        case .change: return "change"
        case .reveal(let bid, _): return "reveal-" + bid.weekStart
        }
    }
}

extension WeeklyBidHomeRow {
    /// 點主畫面那一行要開的視窗。進行中是 nil：去水族館頁。
    var sheetKind: BidSheetKind? {
        switch self {
        case .canBid: return .bid
        case .running: return nil
        case .canChange: return .change
        case .waitingReveal(let bid, let isLastWeek): return .reveal(bid, isLastWeek: isLastWeek)
        }
    }
}

extension View {
    /// 掛在整頁的外層。不要掛在會跟著階段消失的那一行上，不然視窗會跟著被收掉。
    func bidSheets(_ kind: Binding<BidSheetKind?>) -> some View {
        modifier(BidSheets(kind: kind))
    }
}

private struct BidSheets: ViewModifier {
    @Binding var kind: BidSheetKind?
    /// 揭曉完要接著開的那一個。
    @State private var next: BidSheetKind?

    func body(content: Content) -> some View {
        content.sheet(item: $kind, onDismiss: openNext) { kind in
            switch kind {
            case .bid:
                BidSheet(isChanging: false)
            case .change:
                BidSheet(isChanging: true)
            case .reveal(let bid, let isLastWeek):
                BidRevealSheet(bid: bid, isLastWeek: isLastWeek, onAgain: bidAgain)
            }
        }
    }

    /// 揭曉的視窗還沒收完就換成喊價，系統會吃掉第二個。先記著，等 onDismiss 再開。
    private func bidAgain() {
        next = .bid
        kind = nil
    }

    private func openNext() {
        guard let next else { return }
        self.next = nil
        kind = next
    }
}
