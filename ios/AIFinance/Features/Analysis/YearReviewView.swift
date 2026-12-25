import FinanceCore
import SwiftUI

/// 年度回顧：全年花多少、花在哪幾類，接著改每月預算（多米 2026-12-23 選 A）。
/// 從分析頁推進來，用外面那個 NavigationStack。要不要先買完整版由入口判斷，這頁不管。
struct YearReviewView: View {
    @Environment(LedgerModel.self) private var model

    /// 有回顧可以看的年份，舊的在前。
    @State private var years: [Int] = []
    /// 正在看的那一年。還沒算、或哪一年都不夠三個月就是 nil。
    @State private var review: YearReview?
    /// 算過了沒。沒算之前什麼都不放，免得先閃一下「記滿三個月」。
    @State private var isReady = false
    @State private var showAll = false
    @State private var showBudget = false

    var body: some View {
        DomyPage(background: Theme.background, bottomInset: Theme.pageBottom) {
            if model.loadFailed {
                EmptyMessage(title: Words.Failure.loadTitle, message: Words.Failure.loadMessage)
            } else if let review {
                yearSwitcher(review)
                LongViewHead(
                    title: LongViewText.yearHeadline(review), titleID: "yearHeadline",
                    details: [LongViewText.yearTop(review), LongViewText.yearNote(review)].compactMap { $0 }
                )
                if !review.lines.isEmpty { categoryCard(review) }
                budgetCard(review)
            } else if isReady {
                LongViewHead(
                    title: LongViewText.yearNeeds(
                        LongView.firstReviewYear(today: model.today, transactions: model.transactions)
                    ),
                    titleID: "yearNeeds", details: []
                )
            }
        }
        .navigationTitle(Words.LongView.yearTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .safeAreaInset(edge: .bottom) {
            // 預算沒存成的時候說一聲。
            ToastSlot()
                .padding(.horizontal, Gap.screenMargin)
                .padding(.bottom, Gap.group)
        }
        .sheet(isPresented: $showBudget) { BudgetSheet() }
        .recalculates(model) { calculate(review?.year) }
    }

    /// 算那一年。沒指定、或那一年不能看了，就回到打開時的那一年。
    private func calculate(_ wanted: Int?) {
        years = LongView.reviewYears(today: model.today, transactions: model.transactions, days: model.days)
        let year = years.first { $0 == wanted } ?? LongView.openingYear(in: years, today: model.today)
        review = year.map {
            LongView.review(
                year: $0, today: model.today, transactions: model.transactions, book: model.book, days: model.days
            )
        }
        isReady = true
    }

    // MARK: - 哪一年

    private func yearSwitcher(_ review: YearReview) -> some View {
        let previous = years.last { $0 < review.year }
        let next = years.first { $0 > review.year }
        return HStack {
            arrow("chevron.left", to: previous)
                .accessibilityLabel(Words.LongView.previousYear)
                .accessibilityIdentifier("previousYear")
            Spacer()
            Text(LongViewText.yearTitle(review.year))
                .font(Typo.headline.font)
                .foregroundStyle(Theme.primaryText)
                .accessibilityIdentifier("yearTitle")
            Spacer()
            arrow("chevron.right", to: next)
                .accessibilityLabel(Words.LongView.nextYear)
                .accessibilityIdentifier("nextYear")
        }
    }

    private func arrow(_ symbol: String, to year: Int?) -> some View {
        Button {
            showAll = false
            calculate(year)
        } label: {
            Image(systemName: symbol)
                .font(Typo.headline.font)
                .foregroundStyle(year == nil ? Theme.disabledText : Theme.accent)
                .frame(width: Metric.touch, height: Metric.touch)
                .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .disabled(year == nil)
    }

    // MARK: - 花在哪一類

    private func categoryCard(_ review: YearReview) -> some View {
        // 後面剩一類時直接列出來，不為了一類多按一下（圓餅也是這樣）。
        let isShort = showAll || review.lines.count <= LongView.topYearLines + 1
        let shown = isShort ? review.lines : Array(review.lines.prefix(LongView.topYearLines))
        let scale = max(1, review.lines.first?.total ?? 1)
        return VStack(alignment: .leading, spacing: Gap.group) {
            AnalysisCardTitle(AnalysisText.categoryTitle)
            ForEach(shown) { line in
                VStack(alignment: .leading, spacing: Gap.tight) {
                    LongViewRowTitle(
                        name: line.category.name, tint: line.category.tint, value: Money.format(line.total)
                    )
                    PlainBar(value: line.total, scale: scale, isHollow: false)
                        .accessibilityHidden(true)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("yearLine_\(line.category.name)")
            }
            if !isShort {
                LongViewLink(text: LongViewText.yearRest(Array(review.lines.dropFirst(shown.count)))) { showAll = true }
                    .accessibilityIdentifier("yearShowAll")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    // MARK: - 接到預算

    private func budgetCard(_ review: YearReview) -> some View {
        VStack(alignment: .leading, spacing: Gap.group) {
            AnalysisCardTitle(LongViewText.budgetTitle(review, today: model.today))
            if let text = LongViewText.yearRange(review) { AnalysisAnswer(text, id: "yearRange") }
            LongViewLink(text: Words.AnalysisModes.changeBudget, showsArrow: true) { showBudget = true }
                .accessibilityIdentifier("yearBudget")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}
