import FinanceCore
import SwiftUI

/// 分析頁最下面的入口：長期趨勢、年度回顧。過完的月份滿三個才出現，太早放進來點了沒東西看。
/// 沒有完整版點了先開付費頁，買好自己關掉，接著打開剛才點的那一頁。
struct LongViewEntryCard: View {
    @Environment(LedgerModel.self) private var model

    private enum Page: Hashable {
        case trend
        case year
    }

    /// 推進去的那一頁。
    @State private var page: Page?
    @State private var gate = FullGate()
    /// 年度回顧打開會是哪一年。
    @State private var year: Int?

    private var needsFull: Bool { !FullVersion.shared.isUnlocked }

    /// 用「最近幾個月」已經算好的，不重掃紀錄。
    private var hasEnoughMonths: Bool {
        !model.loadFailed && model.recentMonths.filter { !$0.isCurrent }.count >= LongView.minReviewMonths
    }

    var body: some View {
        if hasEnoughMonths {
            card
                .recalculates(model, findYear)
                .navigationDestination(item: $page) { page in
                    switch page {
                    case .trend: TrendView()
                    case .year: YearReviewView()
                    }
                }
                .fullVersionGate($gate)
        }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            AnalysisCardTitle(needsFull ? Words.Store.title : Words.LongView.entryTitle)
            VStack(spacing: 0) {
                row(.trend, title: Words.LongView.trendTitle, detail: Words.LongView.trendEntry)
                    .accessibilityIdentifier("trendEntry")
                RowDivider()
                row(.year, title: Words.LongView.yearTitle, detail: year.map(Words.LongView.yearEntry))
                    .accessibilityIdentifier("yearReviewEntry")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func row(_ target: Page, title: String, detail: String?) -> some View {
        Button {
            gate.run { page = target }
        } label: {
            HStack(spacing: Gap.group) {
                VStack(alignment: .leading, spacing: Gap.tight) {
                    Text(title)
                        .font(Typo.subheadline.font)
                        .foregroundStyle(Theme.primaryText)
                    if let detail { AnalysisSmall(detail) }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(Typo.footnote.font)
                    .foregroundStyle(Theme.accent)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, Gap.item)
            .frame(minHeight: Metric.row)
            .contentShape(Rectangle())
        }
        .buttonStyle(.row)
    }

    private func findYear() {
        let years = LongView.reviewYears(today: model.today, transactions: model.transactions, days: model.days)
        year = LongView.openingYear(in: years, today: model.today)
            ?? LongView.firstReviewYear(today: model.today, transactions: model.transactions)
    }
}
