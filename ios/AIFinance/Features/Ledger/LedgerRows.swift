import FinanceCore
import SwiftUI

// 帳本每天那一段的零件：一天的標題、一筆紀錄的列、分類色塊、提示條。從 LedgerView.swift 搬出來的，內容沒變。

/// 一天的標題：日期粗、星期灰，右邊是小計。只有一筆的時候小計跟那筆一樣，不重複寫。
/// 水族館開著時，小計移到日期旁邊，右邊換成那天拿到的材料和門票；共用帳本那天都是別人記的，寫一句沒有材料。
struct DayHeader: View {
    @Environment(LedgerModel.self) private var model

    let section: DaySection

    /// 設定頁一關水族館，標題要跟著變。
    @AppStorage(GameLayer.storageKey) private var aquariumOn = true

    var body: some View {
        let label = model.days.sectionLabel(for: section.day, today: model.today)
        let extra = MuseumLayer.shows(aquariumOn) ? model.ledgerDayExtra(section) : .nothing
        Group {
            if extra == .nothing {
                plain(label)
            } else {
                marked(label, extra)
            }
        }
        .textCase(nil)
        .listRowInsets(EdgeInsets(top: 0, leading: Gap.cardPad, bottom: Gap.item, trailing: Gap.cardPad))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("ledgerDay_\(section.day)")
    }

    /// 字放大到一排放不下時，小計換到下一排。
    private func plain(_ label: (title: String, detail: String)) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: Gap.item) {
                date(label)
                Spacer(minLength: Gap.item)
                totals
            }
            VStack(alignment: .leading, spacing: Gap.tight) {
                date(label)
                totals
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// 一排放不下時，材料先換到下一排，再不行小計也換。
    private func marked(_ label: (title: String, detail: String), _ extra: LedgerDayExtra) -> some View {
        ViewThatFits(in: .horizontal) {
            // 不固定寬度的話，HStack 會先擠右邊的門票張數，把位子留給中間的空白。
            HStack(spacing: Gap.item) {
                date(label).fixedSize(horizontal: true, vertical: false)
                totals.fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: Gap.item)
                extraView(extra).fixedSize(horizontal: true, vertical: false)
            }
            VStack(alignment: .leading, spacing: Gap.tight) {
                HStack(alignment: .firstTextBaseline, spacing: Gap.item) {
                    date(label)
                    Spacer(minLength: Gap.item)
                    totals
                }
                extraView(extra)
            }
            VStack(alignment: .leading, spacing: Gap.tight) {
                date(label)
                totals
                extraView(extra)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private func extraView(_ extra: LedgerDayExtra) -> some View {
        switch extra {
        case .nothing: EmptyView()
        case .marks(let log): LedgerDayMarks(log: log)
        case .note(let text):
            Text(text)
                .font(Typo.footnote.font)
                .foregroundStyle(Theme.secondaryText)
        }
    }

    private func date(_ label: (title: String, detail: String)) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Gap.item) {
            Text(label.title)
                .font(Typo.title3.font.monospacedDigit())
                .foregroundStyle(Theme.primaryText)
            Text(label.detail)
                .font(Typo.footnote.font.monospacedDigit())
                .foregroundStyle(Theme.secondaryText)
        }
        .lineLimit(1)
    }

    @ViewBuilder
    private var totals: some View {
        if section.items.count > 1 {
            HStack(alignment: .firstTextBaseline, spacing: Gap.item) {
                if section.incomeTotal > 0 {
                    Text(Money.listed(section.incomeTotal, type: .income)).foregroundStyle(Theme.income)
                }
                if section.expenseTotal > 0 {
                    Text(Words.Ledger.dayTotal(section.expenseTotal)).foregroundStyle(Theme.secondaryText)
                }
            }
            .font(Typo.subheadline.font.monospacedDigit())
            .lineLimit(1)
        }
    }
}

/// 一筆紀錄的列。
struct TxnRow: View {
    @Environment(LedgerModel.self) private var model

    let item: Txn
    /// 在分類明細裡要顯示日期，在每天的明細裡不用。
    var dayText: String?
    /// 剛記下的那一筆，要「掉進今天」（Landing）。只有主畫面的明細會給。
    var isFresh = false

    private var category: TxCategory { model.category(of: item) }

    @Environment(\.dynamicTypeSize) private var typeSize

    /// 共用帳本裡別人記的，寫是誰。自己記的、沒共用的帳本是 nil。
    private var writer: String? { SharedLedgers.shared.writer(of: item).map(Words.Shared.wrote) }

    private var subtitle: String {
        var parts: [String] = []
        if let dayText { parts.append(dayText) }
        if !item.note.isEmpty, dayText == nil { parts.append(category.name) }
        if let source = AnalysisText.source(of: item) { parts.append(source) }
        // 每年固定的一定是一次性，不重複寫。
        if item.isOneOff, item.fixed?.isYearly != true { parts.append(Words.Ledger.oneOff) }
        if let writer { parts.append(writer) }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        HStack(spacing: Gap.group) {
            CategoryIcon(category: category)
            VStack(alignment: .leading, spacing: Gap.tight) {
                Text(model.title(of: item))
                    .font(Typo.headline.font)
                    .foregroundStyle(Theme.primaryText)
                    .lineLimit(1)
                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(Typo.footnote.font)
                        .foregroundStyle(Theme.secondaryText)
                        // 字放大時日期和「一次性」會排不下，不限行數。
                        .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
                }
            }
            Spacer(minLength: Gap.item)
            AmountText(
                text: Money.listed(item.amount, type: item.type),
                color: item.type == .income ? Theme.income : Theme.primaryText,
                font: Typo.headline.font
            )
        }
        .modifier(Landing(isFresh: isFresh))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            ["\(model.title(of: item))，\(category.name)，\(item.type.label) \(Money.format(item.amount))", writer]
                .compactMap { $0 }.joined(separator: "，")
        )
    }
}

/// 分類色塊。顏色照大組，圖示照分類。
struct CategoryIcon: View {
    let category: TxCategory

    var body: some View {
        Image(systemName: category.icon)
            .font(Typo.body.font)
            // 色塊大小固定，圖示放大到這裡為止，不撐出去。
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .foregroundStyle(Theme.onTint)
            .frame(width: Theme.Part.badge, height: Theme.Part.badge)
            .background(
                Theme.tint(category.tint), in: RoundedRectangle(cornerRadius: Theme.badgeRadius, style: .continuous)
            )
            .accessibilityHidden(true)
    }
}

/// 提示條的位置。每個會動到紀錄的畫面底部放一個。
struct ToastSlot: View {
    @Environment(LedgerModel.self) private var model
    /// 主畫面被別的頁推到後面時，它的提示條不出來，免得同一則提示有兩條、復原按鈕有兩顆。
    @Environment(\.isCurrentPage) private var isCurrentPage

    var body: some View {
        Group {
            if isCurrentPage, let toast = model.toast {
                HStack(spacing: Gap.group) {
                    Text(toast.message)
                        .font(Typo.subheadline.font)
                        .foregroundStyle(Theme.primaryText)
                        .accessibilityIdentifier("toastText")
                    Spacer(minLength: 0)
                    if toast.undo != nil {
                        Button(Words.Ledger.undo) { model.undo(toast) }
                            .font(Typo.subheadline.font.weight(.semibold))
                            .frame(minHeight: Metric.touch)
                            .accessibilityIdentifier("undoButton")
                    }
                }
                .padding(.horizontal, Gap.cardPad)
                .frame(minHeight: Metric.field)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
                // 提示條浮在內容上面。分析頁底下常常也是白卡，白疊白分不出來，看起來像字直接寫在圖上，
                // 所以加一圈細線和陰影，讓它看得出是浮起來的一張（深色時陰影看不到，靠細線）。
                .overlay {
                    RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                        .strokeBorder(Theme.separator, lineWidth: Metric.hairline)
                }
                .shadow(
                    color: DomyTokens.Neutral.shadow.opacity(DomyTokens.Elevation.level2.opacity),
                    radius: DomyTokens.Elevation.level2.radius,
                    y: DomyTokens.Elevation.level2.y
                )
                .transition(.opacity)
            }
        }
        .animation(Motion.change, value: model.toast)
    }
}
