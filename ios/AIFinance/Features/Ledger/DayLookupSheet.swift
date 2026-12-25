import FinanceCore
import SwiftUI

/// 帳本頁點月份或右上的月曆跳出來：上面月曆點一天，下面就是那天的每一筆和總共花多少（多米 2026-11-28）。
/// 點一筆可以改。日期最多選到今天。
/// 多米 2026-12-15：查到某一天也能直接記一筆，就記在那天（清單最上面的「記在這天」）。
struct DayLookupSheet: View {
    @Environment(LedgerModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    /// 選到的那一天，還沒點過是今天。
    @State private var picked: String?
    /// 現在看的月份，還沒換過是選到的那一天那個月。
    @State private var month: String?
    @State private var editing: Txn?
    /// 正在記一筆到選的那一天。
    @State private var adding = false

    private var day: String { picked ?? model.today }

    /// 那天一筆都沒有時寫什麼。
    private var emptyText: String {
        guard let quiet = model.museumQuietDays(month: day).first(where: { $0.day == day }) else {
            return Words.DayLookup.empty
        }
        return quiet.isNoSpend ? Words.LedgerDay.noSpend : Words.LedgerDay.closed
    }

    var body: some View {
        let section = model.sections.first { $0.day == day }
        let items = section?.items ?? []
        NavigationStack {
            List {
                Section {
                    LookupCalendar(
                        month: Binding(get: { month ?? model.days.monthStart(of: day) }, set: { month = $0 }),
                        day: Binding(get: { day }, set: { picked = $0 })
                    )
                    // 左右少留一點，小手機的格子才夠寬。
                    .listRowInsets(
                        EdgeInsets(top: Gap.item, leading: Gap.item, bottom: Gap.item, trailing: Gap.item)
                    )
                }
                .listRowBackground(Theme.card)
                Section {
                    addRow
                    if items.isEmpty {
                        Text(emptyText)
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
                    header(count: items.count, total: section?.expenseTotal ?? 0)
                }
                .listRowBackground(Theme.card)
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
    }

    /// 選到的那天：幾筆、花多少，右邊是那天拿到的材料和門票。
    private func header(count: Int, total: Int) -> some View {
        MuseumFlow {
            Text(Words.DayLookup.header(day: model.title(for: day), count: count, total: total))
                .font(Typo.footnote.font.monospacedDigit())
                .foregroundStyle(Theme.secondaryText)
                .accessibilityIdentifier("dayLookupHeader")
            if let log = model.museumLog(on: day) {
                LedgerDayMarks(log: log)
                    .accessibilityIdentifier("dayLookupMarks")
            }
        }
        .textCase(nil)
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
        static let title = "查某一天"
        static let empty = "這天沒有紀錄。"
        static let openHint = "點一下用月曆查某一天花了多少"
        /// 清單最上面那一列：記一筆到選的那一天。
        static let add = "記在這天"

        static func header(day: String, count: Int, total: Int) -> String {
            count == 0 ? day : "\(day)　\(count) 筆，花了 \(Money.grouped(total))"
        }
    }
}
