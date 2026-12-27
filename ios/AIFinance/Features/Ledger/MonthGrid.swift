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

    /// 一排七格。第一排前面補空格，最後一排後面也補滿，每一欄才會一樣寬。
    private var rows: [[Item?]] {
        let lead = model.days.weekday(of: model.days.monthStart(of: month))
        let count = Days.weekdayNames.count
        var slots: [Item?] = Array(repeating: nil, count: lead) + items.map { Optional($0) }
        while !slots.count.isMultiple(of: count) { slots.append(nil) }
        return stride(from: 0, to: slots.count, by: count).map { Array(slots[$0..<($0 + count)]) }
    }

    // 不用 LazyVGrid：iOS 26.5 打開查某一天會當掉（清單重排到系統自己喊停），放在清單一列裡的 LazyVGrid 高度會邊畫邊改，嫌疑最大。
    // 一個月最多六排，全部直接排好，高度一次就定下來。每格都撐滿，七欄一樣寬。
    var body: some View {
        VStack(spacing: Gap.tight) {
            HStack(spacing: Gap.tight) {
                ForEach(Days.weekdayNames, id: \.self) { name in
                    Text(name)
                        .font(Typo.caption.font)
                        .foregroundStyle(Theme.secondaryText)
                        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                        .frame(maxWidth: .infinity)
                        .accessibilityHidden(true)
                }
            }
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: Gap.tight) {
                    ForEach(Array(row.enumerated()), id: \.offset) { _, item in
                        if let item {
                            cell(item)
                        } else {
                            Color.clear
                                .frame(maxWidth: .infinity)
                                .frame(height: Metric.touch)
                                .accessibilityHidden(true)
                        }
                    }
                }
            }
        }
    }
}
