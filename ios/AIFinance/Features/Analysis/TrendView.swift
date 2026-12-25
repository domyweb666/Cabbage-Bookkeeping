import FinanceCore
import SwiftUI

/// 長期趨勢：最近三個月比前三個月，哪一類變多（多米 2026-12-23 選 B）。
/// 從分析頁推進來，用外面那個 NavigationStack。要不要先買完整版由入口判斷，這頁不管。
struct TrendView: View {
    @Environment(LedgerModel.self) private var model

    /// 還沒算是 nil，畫面出來之前就會算好。
    @State private var status: TrendStatus?
    @State private var showAll = false

    var body: some View {
        DomyPage(background: Theme.background, bottomInset: Theme.pageBottom) {
            if model.loadFailed {
                EmptyMessage(title: Words.Failure.loadTitle, message: Words.Failure.loadMessage)
            } else {
                switch status {
                case .ready(let report): content(report)
                case .notEnough(let months): notEnough(months)
                case nil: EmptyView()
                }
            }
        }
        .navigationTitle(Words.LongView.trendTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .recalculates(model, calculate)
    }

    private func calculate() {
        status = LongView.trend(
            today: model.today, transactions: model.transactions, book: model.book, days: model.days
        )
    }

    private func notEnough(_ months: Int) -> some View {
        LongViewHead(
            title: LongViewText.trendNeeds(months), titleID: "trendNeeds", details: [LongViewText.trendNeedsDetail]
        )
    }

    @ViewBuilder
    private func content(_ report: TrendReport) -> some View {
        LongViewHead(
            title: LongViewText.trendHeadline(report), titleID: "trendHeadline",
            details: [LongViewText.trendLead(report)].compactMap { $0 }
        )
        VStack(alignment: .leading, spacing: Gap.tight) {
            row(report.all, in: report)
            TrendPeriodLabels(report: report)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        if !report.lines.isEmpty { linesCard(report) }
        AnalysisSmall(Words.LongView.oneOffNote)
    }

    private func linesCard(_ report: TrendReport) -> some View {
        let hasMore = !showAll && report.lines.count > LongView.topTrendLines
        let shown = hasMore ? Array(report.lines.prefix(LongView.topTrendLines)) : report.lines
        let isTopFour = !showAll && report.lines.count >= LongView.topTrendLines
        return VStack(alignment: .leading, spacing: Gap.group) {
            AnalysisCardTitle(isTopFour ? Words.LongView.topLines : Words.LongView.allLines)
            ForEach(shown) { line in
                if line.id != shown.first?.id { RowDivider() }
                row(line, in: report)
            }
            if hasMore {
                LongViewLink(text: Words.Analysis.showAll(report.lines.count)) { showAll = true }
                    .accessibilityIdentifier("trendShowAll")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    /// 一排：名字、差多少、每個月一根。讀螢幕時整排是一項，念差多少，圖表功能聽得到每個月。
    private func row(_ line: TrendLine, in report: TrendReport) -> some View {
        let name = line.category?.name ?? Words.LongView.all
        let spoken = LongViewText.trendSpoken(line, name: name)
        return VStack(alignment: .leading, spacing: Gap.item) {
            LongViewRowTitle(name: name, tint: line.category?.tint, value: LongViewText.difference(line.difference))
            TrendBars(amounts: line.amounts, periods: report.periods)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityChartDescriptor(
            TrendChartInfo(title: name, summary: spoken, months: report.months, amounts: line.amounts)
        )
        .accessibilityIdentifier(line.category == nil ? "trendAll" : "trendLine_\(name)")
    }
}
