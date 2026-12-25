import FinanceCore
import SwiftUI

// 查某一天上半部的月曆（多米 2026-12-25 介面重新規劃）：一格一天，寫那天花多少。
// 有帳的有底色，館沒開的是虛線框寫「沒開」。水族館關著、旅行帳本、共用帳本只分有帳和沒帳。

extension Theme.Part {
    /// 月曆一格的高，放得下日期和金額兩行。
    static let lookupCell: CGFloat = 50
    /// 選到的那一天外面那一圈。
    static let lookupRing: CGFloat = 2
    static let lookupClosed = StrokeStyle(lineWidth: 1.5, dash: [4, 3])
    /// 金額太長時最多縮到多小。
    static let lookupShrink: CGFloat = 0.6
}

struct LookupCalendar: View {
    @Environment(LedgerModel.self) private var model

    /// 現在看的月份，那個月 1 號。
    @Binding var month: String
    /// 選到的那一天。
    @Binding var day: String

    /// 月曆的一格。
    struct Cell: Identifiable {
        enum Kind {
            case record(DaySection)
            case quiet(isNoSpend: Bool)
            /// 還沒到，或沒有帳也不知道館有沒有開。
            case plain
        }

        let day: String
        let kind: Kind

        var id: String { day }
    }

    private var isThisMonth: Bool { month.prefix(7) >= model.today.prefix(7) }

    private func cells(_ quiet: [MuseumQuietDay]) -> [Cell] {
        let prefix = String(month.prefix(7))
        let sections = Dictionary(
            model.sections.filter { $0.day.hasPrefix(prefix) }.map { ($0.day, $0) }, uniquingKeysWith: { one, _ in one }
        )
        let quietDays = Dictionary(quiet.map { ($0.day, $0.isNoSpend) }, uniquingKeysWith: { one, _ in one })
        return (0..<model.days.length(ofMonth: month)).map { offset -> Cell in
            let day = model.days.adding(days: offset, to: month)
            if let section = sections[day] { return Cell(day: day, kind: .record(section)) }
            if let isNoSpend = quietDays[day] { return Cell(day: day, kind: .quiet(isNoSpend: isNoSpend)) }
            return Cell(day: day, kind: .plain)
        }
    }

    var body: some View {
        let quiet = model.museumQuietDays(month: month)
        VStack(alignment: .leading, spacing: Gap.group) {
            monthRow
                .padding(.horizontal, Gap.item)
            if let open = model.museumOpenDays(month: month) {
                openLine(open, missed: quiet.filter { !$0.isNoSpend }.count)
                    .padding(.horizontal, Gap.item)
            }
            MonthGrid(month: month, items: cells(quiet)) { item in
                LookupCell(item: item, isPicked: item.day == day) { day = item.day }
            }
        }
        .padding(.vertical, Gap.item)
    }

    private var monthRow: some View {
        HStack(spacing: Gap.tight) {
            Text(model.days.monthTitle(of: month))
                .font(Typo.headline.font.monospacedDigit())
                .foregroundStyle(Theme.primaryText)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("dayLookupMonth")
            Spacer(minLength: Gap.item)
            step(-1, symbol: "chevron.left", label: Words.LedgerDay.lastMonth, id: "dayLookupPrev")
            step(1, symbol: "chevron.right", label: Words.LedgerDay.nextMonth, id: "dayLookupNext")
                .disabled(isThisMonth)
        }
    }

    private func step(_ count: Int, symbol: String, label: String, id: String) -> some View {
        Button {
            month = model.days.adding(months: count, toMonthOf: month)
        } label: {
            LookupStepIcon(symbol: symbol)
        }
        .buttonStyle(.press)
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }

    private func openLine(_ open: MuseumMonthOpen, missed: Int) -> some View {
        MuseumFlow {
            Text(Words.LedgerDay.opened(open, month: month, today: model.today))
                .font(Typo.subheadline.font.weight(.semibold).monospacedDigit())
                .foregroundStyle(Theme.primaryText)
                .accessibilityIdentifier("dayLookupOpened")
            if missed > 0 {
                Text(Words.LedgerDay.missed(missed))
                    .font(Typo.subheadline.font.monospacedDigit())
                    .foregroundStyle(Theme.secondaryText)
                    .accessibilityIdentifier("dayLookupMissed")
            }
        }
    }
}

/// 換月份的箭頭。不能按的時候變淡。
private struct LookupStepIcon: View {
    @Environment(\.isEnabled) private var isEnabled
    let symbol: String

    var body: some View {
        Image(systemName: symbol)
            .font(Typo.headline.font)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .foregroundStyle(isEnabled ? Theme.accent : Theme.disabledText)
            .frame(width: Metric.touch, height: Metric.touch)
            .contentShape(Rectangle())
    }
}

/// 月曆的一格：日期，下面那天花多少。
private struct LookupCell: View {
    @Environment(LedgerModel.self) private var model

    let item: LookupCalendar.Cell
    let isPicked: Bool
    let action: () -> Void

    private var isToday: Bool { item.day == model.today }
    private var isFuture: Bool { item.day > model.today }

    /// 日期下面那一行。
    private var line: String? {
        switch item.kind {
        case .record(let section):
            section.expenseTotal > 0 || section.incomeTotal == 0
                ? Money.listed(section.expenseTotal, type: .expense) : Money.listed(section.incomeTotal, type: .income)
        case .quiet(let isNoSpend): isNoSpend ? Words.LedgerDay.noSpendShort : Words.LedgerDay.closedShort
        case .plain: nil
        }
    }

    private var spoken: String {
        switch item.kind {
        case .record(let section):
            section.expenseTotal > 0 || section.incomeTotal == 0
                ? Words.LedgerDay.spent(section.expenseTotal) : Words.LedgerDay.earned(section.incomeTotal)
        case .quiet(let isNoSpend): isNoSpend ? Words.LedgerDay.noSpend : Words.LedgerDay.closed
        case .plain: Words.LedgerDay.empty
        }
    }

    private var isFilled: Bool {
        switch item.kind {
        case .record: true
        case .quiet(let isNoSpend): isNoSpend
        case .plain: false
        }
    }

    private var isClosed: Bool {
        if case .quiet(isNoSpend: false) = item.kind { return true }
        return false
    }

    private var numberColor: Color {
        if isFuture { return Theme.tertiaryText }
        if isToday { return Theme.accent }
        return isFilled ? Theme.primaryText : Theme.secondaryText
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.badgeRadius, style: .continuous)
        Button(action: action) {
            VStack(spacing: 0) {
                Text("\(Days.number(of: item.day))")
                    .font(Typo.subheadline.font.weight(isFilled || isToday ? .semibold : .regular).monospacedDigit())
                    .foregroundStyle(numberColor)
                if let line {
                    Text(line)
                        .font(Typo.caption.font.monospacedDigit())
                        .foregroundStyle(Theme.secondaryText)
                        .minimumScaleFactor(Theme.Part.lookupShrink)
                }
            }
            .lineLimit(1)
            // 格子大小固定，字放大到這裡為止；讀螢幕的人聽得到完整的日期和金額。
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .frame(maxWidth: .infinity, minHeight: Theme.Part.lookupCell)
            .background(isFilled ? Theme.hallSoft : Color.clear, in: shape)
            .overlay {
                if isPicked {
                    shape.strokeBorder(Theme.accent, lineWidth: Theme.Part.lookupRing)
                } else if isClosed {
                    shape.strokeBorder(Theme.tertiaryText, style: Theme.Part.lookupClosed)
                }
            }
            // 小手機一格只有 42 寬，連格子中間的縫一起算，按得到的範圍才有 44。
            .contentShape(Rectangle().inset(by: -Gap.tight / 2))
        }
        .buttonStyle(.press)
        .disabled(isFuture)
        .accessibilityLabel(Words.LedgerDay.cell(item.day, isToday: isToday, note: spoken))
        .accessibilityAddTraits(isPicked ? .isSelected : [])
        .accessibilityIdentifier("dayLookupDay_\(Days.number(of: item.day))")
    }
}
