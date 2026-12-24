import FinanceCore
import SwiftUI

/// 明細頁點月份跳出來：上面月曆點一天，下面就是那天的每一筆和總共花多少（多米 2026-11-28）。
/// 點一筆可以改。日期最多選到今天。
/// 多米 2026-12-15：查到某一天也能直接記一筆，就記在那天（清單最上面的「記在這天」）。
struct DayLookupSheet: View {
    @Environment(LedgerModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State private var date = Date()
    @State private var editing: Txn?
    /// 正在記一筆到選的那一天。
    @State private var adding = false
    /// 月曆一開始停在今天，只設一次。畫面不讀它，改它不會重畫。
    @State private var settled = false

    private var latest: Date { model.days.date(of: model.today) ?? Date() }
    private var day: String { model.days.day(of: date) }

    var body: some View {
        let section = model.sections.first { $0.day == day }
        let items = section?.items ?? []
        NavigationStack {
            List {
                Section {
                    DatePicker(Words.DayLookup.pick, selection: $date, in: ...latest, displayedComponents: .date)
                        .datePickerStyle(.graphical)
                        .tint(Theme.accent)
                        .accessibilityIdentifier("dayLookupPicker")
                }
                Section {
                    addRow
                    if items.isEmpty {
                        Text(Words.DayLookup.empty)
                            .font(Typo.subheadline.font)
                            .foregroundStyle(Theme.secondaryText)
                            .accessibilityIdentifier("dayLookupEmpty")
                    } else {
                        ForEach(items) { item in
                            Button {
                                editing = item
                            } label: {
                                TxnRow(item: item)
                            }
                            .buttonStyle(.row)
                        }
                    }
                } header: {
                    Text(Words.DayLookup.header(day: model.title(for: day), count: items.count, total: section?.expenseTotal ?? 0))
                        .font(Typo.footnote.font.monospacedDigit())
                        .foregroundStyle(Theme.secondaryText)
                        .textCase(nil)
                        .accessibilityIdentifier("dayLookupHeader")
                }
            }
            .ledgerList()
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle(Words.DayLookup.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(Words.done) { dismiss() }
                        .accessibilityIdentifier("dayLookupDone")
                }
            }
            .sheet(item: $editing) { EntrySheet(mode: .edit($0)) }
        }
        .tint(Theme.accent)
        .presentationDragIndicator(.visible)
        // 記一筆疊在這張上面，日期預設選的那一天。記完回來，那天的清單就有那一筆。
        // 跟改一筆的視窗掛在不同層，兩個彈出視窗不會搶同一個位置。
        .sheet(isPresented: $adding) { EntrySheet(mode: .new, day: day) }
        .onAppear {
            // 只在第一次出現時停到今天。記完一筆回來不重設，選的那一天要留著。
            guard !settled else { return }
            settled = true
            date = latest
        }
    }

    /// 清單最上面一列：記一筆到這一天。左邊的加號跟下面每一筆的分類色塊同寬，字才會對齊。
    private var addRow: some View {
        Button {
            adding = true
        } label: {
            HStack(spacing: Gap.group) {
                Image(systemName: "plus")
                    .font(Typo.body.font.weight(.semibold))
                    // 色塊大小固定，圖示放大到這裡為止，不撐出去。
                    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                    .frame(width: Theme.Part.badge, height: Theme.Part.badge)
                    .foregroundStyle(Theme.onAccentSoft)
                    .background(Theme.accentSoft, in: RoundedRectangle(cornerRadius: Theme.badgeRadius, style: .continuous))
                    .accessibilityHidden(true)
                Text(Words.DayLookup.add)
                    .font(Typo.headline.font)
                Spacer(minLength: 0)
            }
            .foregroundStyle(Theme.accent)
            // 按得到的範圍至少 44；加上清單自己的上下留白，一列比 52 高，跟下面每一筆差不多高。
            .frame(minHeight: Metric.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(.row)
        .accessibilityLabel(Words.DayLookup.add)
        .accessibilityIdentifier("dayLookupAdd")
    }
}

extension Words {
    enum DayLookup {
        static let title = "看某一天"
        static let pick = "日期"
        static let empty = "這天沒有紀錄。"
        static let openHint = "點一下，用月曆看某一天花了多少"
        /// 清單最上面那一列：記一筆到選的那一天。
        static let add = "記在這天"

        static func header(day: String, count: Int, total: Int) -> String {
            count == 0 ? day : "\(day)　\(count) 筆，花了 \(Money.grouped(total))"
        }
    }
}
