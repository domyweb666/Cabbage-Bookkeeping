import FinanceCore
import SwiftUI

/// 水族館頁下面的兩張卡（白菜水族館第三段，多米 2026-12-20）：上個月過完了還沒月結的那張、這個月的訪客。
/// 沒有要講的那張就不出現。月結視窗掛在這個 View 自己身上：
/// 月結完那張卡馬上不見，視窗要留著看結果，所以外面這一層 VStack 一直在，不跟著卡片消失。
struct AquariumMonthCards: View {
    @Environment(LedgerModel.self) private var model

    @State private var closing: MonthCloseTarget?

    var body: some View {
        VStack(alignment: .leading, spacing: Gap.group) {
            if let month = model.pendingMonthClose {
                MonthCloseCard(month: month, onOpen: { closing = MonthCloseTarget(month: month) })
            }
            if let visitor = model.monthVisitor {
                VisitorCard(visitor: visitor)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .sheet(item: $closing) { MonthCloseSheet(month: $0.month) }
    }
}

/// 要月結哪個月（yyyy-MM）。
struct MonthCloseTarget: Identifiable {
    let month: String

    var id: String { month }
}

/// 「11 月過完了」：整張都能點，打開月結視窗。
private struct MonthCloseCard: View {
    let month: String
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: Gap.group) {
                VStack(alignment: .leading, spacing: Gap.tight) {
                    Text(Words.AquariumMonth.over(month))
                        .font(Typo.headline.font)
                        .foregroundStyle(Theme.primaryText)
                    Text(Words.AquariumMonth.review)
                        .font(Typo.subheadline.font)
                        .foregroundStyle(Theme.secondaryText)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: Gap.item)
                Image(systemName: "chevron.right")
                    .font(Typo.footnote.font.weight(.semibold))
                    .foregroundStyle(Theme.accent)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
            .contentShape(Rectangle())
        }
        .buttonStyle(.row)
        .accessibilityIdentifier("monthCloseCard")
    }
}
