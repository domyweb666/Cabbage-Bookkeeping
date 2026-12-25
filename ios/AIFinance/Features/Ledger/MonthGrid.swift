import FinanceCore
import SwiftUI

/// 一個月的格子：上面一排星期，1 號對到星期幾就從哪一格開始。每一格長怎樣由外面給。
/// 查某一天（DayLookupSheet）和分析頁的月曆（CalendarModeView）共用。
struct MonthGrid<Item: Identifiable, Cell: View>: View {
    @Environment(LedgerModel.self) private var model

    /// 那個月任何一天。
    let month: String
    /// 1 號到月底，一天一個。
    let items: [Item]
    let cell: (Item) -> Cell

    init(month: String, items: [Item], @ViewBuilder cell: @escaping (Item) -> Cell) {
        self.month = month
        self.items = items
        self.cell = cell
    }

    var body: some View {
        let lead = model.days.weekday(of: model.days.monthStart(of: month))
        let columns = Array(repeating: GridItem(.flexible(), spacing: Gap.tight), count: Days.weekdayNames.count)
        LazyVGrid(columns: columns, spacing: Gap.tight) {
            ForEach(Days.weekdayNames, id: \.self) { name in
                Text(name)
                    .font(Typo.caption.font)
                    .foregroundStyle(Theme.secondaryText)
                    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                    .accessibilityHidden(true)
            }
            ForEach(0..<lead, id: \.self) { _ in
                Color.clear.frame(height: Metric.touch).accessibilityHidden(true)
            }
            ForEach(items) { item in
                cell(item)
            }
        }
    }
}
