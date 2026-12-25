import FinanceCore
import SwiftUI

// 記一筆的分類，照拿到的材料分五區：海藻、礁石、珊瑚、貝殼、自選材料（多米 2026-12-25）。
// 只有新的水族館開著時用（MuseumLayer.isOn）；關著、或走舊水族館，還是 CategoryPager 一頁兩排。

extension Theme.Part {
    /// 每一區標題前面的材料圖示。
    static let materialSectionIcon: CGFloat = 24
    /// 今天拿不到材料時，標題的圖示淡掉（不透明度）。再淡深色就看不清楚。
    static let materialSectionFaded: Double = 0.65
    /// 分類卡最矮多高：跟 CategoryPager 的兩排加小圓點一樣高，數字鍵盤的位置才不會變。
    static let materialGrid: CGFloat = twoRows + pageDot + Gap.group
    /// 摺疊機外螢幕那種矮的：上內距 12＋標題 24＋間隔 8＋一排 72，跟 CategoryPager 的一排一樣高。
    static let materialGridShort: CGFloat = 116
}

/// 一區：同一種材料的分類，照常用分類排的順序。
struct MaterialSection: Identifiable {
    /// 一排四格；字放到很大時三格，四個字的分類名才放得下。
    static func perRow(_ size: DynamicTypeSize) -> Int { size >= .accessibility3 ? 3 : 4 }

    /// nil 是自選材料。
    let kind: MuseumKind?
    let items: [TxCategory]

    var id: String { kind?.rawValue ?? "any" }

    /// 切成一排一排。
    func rows(_ perRow: Int) -> [[TxCategory]] {
        stride(from: 0, to: items.count, by: perRow).map { start in
            Array(items[start ..< min(start + perRow, items.count)])
        }
    }

    /// 分成五區，沒有分類的那一區不出現。
    static func all(_ categories: [TxCategory]) -> [MaterialSection] {
        var kinds: [MuseumKind?] = MuseumKind.allCases
        kinds.append(nil)
        return kinds.compactMap { kind -> MaterialSection? in
            let items = categories.filter { MuseumKind(category: $0) == kind }
            return items.isEmpty ? nil : MaterialSection(kind: kind, items: items)
        }
    }
}

/// 分類卡：高度固定，五區在裡面上下捲。手機高、數字鍵盤已經到頂還有多的，這張卡接著長高。
struct MaterialCategoryGrid: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let categories: [TxCategory]
    @Binding var selection: UUID?
    /// 換了就捲回最上面：連續記帳清成下一筆、換支出收入。
    let resetKey: String
    /// 現在記一筆拿得到材料。
    let showsMaterials: Bool
    /// 螢幕太矮，只放得下一排（EntrySheet.isShort）。
    let isShort: Bool

    private static let topID = "materialSectionsTop"

    private var motion: Animation? { reduceMotion ? nil : Motion.change }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                MaterialCategorySections(
                    categories: categories, selection: $selection, showsMaterials: showsMaterials
                )
                .id(Self.topID)
            }
            // 打開和換支出收入時閃一下捲軸，看得出下面還有。
            .scrollIndicatorsFlash(onAppear: true)
            .scrollIndicatorsFlash(trigger: resetKey)
            .onAppear {
                // 改一筆：打開就看得到選好的那一格。
                guard let id = selection else { return }
                Task { proxy.scrollTo(id, anchor: .center) }
            }
            // 點到露一半的、或選了以前寫過的備註順便帶出來的，捲到看得到整格。
            .onChange(of: selection) { _, id in
                guard let id else { return }
                withAnimation(motion) { proxy.scrollTo(id) }
            }
            // 打開才量得到高度、改成矮的：選好的那一格可能被擠出去，再捲一次。
            .onChange(of: isShort) { _, _ in
                guard let id = selection else { return }
                Task { proxy.scrollTo(id, anchor: .center) }
            }
            .onChange(of: resetKey) { _, _ in
                withAnimation(motion) { proxy.scrollTo(Self.topID, anchor: .top) }
            }
        }
        .frame(
            minHeight: isShort ? Theme.Part.materialGridShort : Theme.Part.materialGrid,
            maxHeight: isShort ? Theme.Part.materialGridShort : CGFloat.infinity
        )
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("categorySections")
    }
}

/// 五區的內容，不含捲動和底。字放到無障礙大小時 EntrySheet 直接用這個，跟日期一起捲。
/// 不用 Lazy：分類頂多幾十格，全部先排好，畫面測試也找得到每一格。
struct MaterialCategorySections: View {
    @Environment(\.dynamicTypeSize) private var typeSize

    let categories: [TxCategory]
    @Binding var selection: UUID?
    let showsMaterials: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Gap.cardPad) {
            ForEach(MaterialSection.all(categories)) { section in
                VStack(alignment: .leading, spacing: Gap.item) {
                    header(section)
                    grid(section)
                }
            }
        }
        .padding(Gap.group)
    }

    private func header(_ section: MaterialSection) -> some View {
        let isIncome = section.items.first?.kind == .income
        return HStack(spacing: Gap.item) {
            MuseumMaterialIcon(section.kind, size: Theme.Part.materialSectionIcon)
                .opacity(showsMaterials ? 1 : Theme.Part.materialSectionFaded)
            Text(Words.Museum.material(section.kind))
                .font(Typo.subheadline.font.weight(.semibold))
                .foregroundStyle(Theme.primaryText)
            Text(Words.EntryMaterials.group(section.kind, isIncome: isIncome))
                .font(Typo.footnote.font)
                .foregroundStyle(Theme.secondaryText)
        }
        .lineLimit(1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Words.EntryMaterials.sectionSpoken(section.kind, isIncome: isIncome))
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("categorySection_\(section.id)")
    }

    private func grid(_ section: MaterialSection) -> some View {
        let perRow = MaterialSection.perRow(typeSize)
        return VStack(spacing: Theme.Part.cellRowGap) {
            ForEach(Array(section.rows(perRow).enumerated()), id: \.offset) { _, row in
                HStack(alignment: .top, spacing: Gap.item) {
                    ForEach(row) { category in
                        cell(category)
                    }
                    // 不滿一排的補空的，格子才對得齊。
                    ForEach(row.count ..< perRow, id: \.self) { _ in
                        Color.clear
                            .frame(maxWidth: .infinity)
                            .frame(height: 0)
                    }
                }
            }
        }
    }

    private func cell(_ category: TxCategory) -> some View {
        let isSelected = category.id == selection
        return CategoryCell(category: category, isSelected: isSelected, isLit: isSelected) {
            if selection != category.id { Haptics.selected() }
            selection = category.id
        }
        .id(category.id)
        .accessibilityLabel(spoken(category))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("category_\(category.name)")
    }

    /// 「飲食，拿海藻」。今天拿不到、或拿自選材料的只念名字。
    private func spoken(_ category: TxCategory) -> String {
        guard showsMaterials, let kind = MuseumKind(category: category) else { return category.name }
        return Words.MuseumHome.categorySpoken(category.name, kind)
    }
}
