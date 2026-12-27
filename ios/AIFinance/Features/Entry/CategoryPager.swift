import FinanceCore
import SwiftUI

/// 記一筆的分類：一頁兩排、一排四格，多的往右滑到下一頁（多米 2026-12-15 選「乙＋鍵 60」，分類多的往右滑）。
/// 分類卡固定兩排高，剩下的高度給數字鍵盤，鍵才拿得到 60。下面的小圓點看得出一共幾頁、現在在哪一頁。
/// 照材料分五區那一版（2026-12-25）太難點，多米 2026-12-27 說改回這個。
/// 只有一般字級用這個；字放到無障礙大小時，EntrySheet 還是用上下捲的格子（一頁兩排放不下大字）。
struct CategoryPager: View {
    let categories: [TxCategory]
    @Binding var selection: UUID?
    /// 換了就翻回第一頁：連續記帳清成下一筆、換支出收入。
    let resetKey: String
    /// 現在記一筆拿得到水族館的材料：前面那幾格右下角掛材料圖示（MuseumCategoryBadge）。
    var showsMaterials = false
    /// 一頁幾排。手機太矮才是一排（EntrySheet.isShort）。
    var rows = 2

    @Environment(LedgerModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var page: Int?
    /// 第一頁量到的高度。還沒量到先用兩排的估計值。
    @State private var pageHeight = Theme.Part.twoRows

    private let columns = Array(repeating: GridItem(.flexible(), spacing: Gap.item), count: 4)

    private var pageSize: Int { Theme.Part.cellsPerPage / 2 * rows }

    private var pages: [[TxCategory]] {
        let size = pageSize
        return stride(from: 0, to: categories.count, by: size).map { start in
            Array(categories[start ..< min(start + size, categories.count)])
        }
    }

    var body: some View {
        let pages = self.pages
        VStack(spacing: 0) {
            ScrollView(.horizontal) {
                // 不用 Lazy：分類頂多幾十格，全部先排好，翻頁時不會現場生格子，畫面測試也找得到每一格。
                HStack(alignment: .top, spacing: 0) {
                    ForEach(pages.indices, id: \.self) { index in
                        grid(pages[index], bottomInset: pages.count > 1 ? Theme.Part.dotsGap : Theme.Part.cellRowGap)
                            // 量格子自己要多高（大一號的字，字會長高一點），第一頁一定最滿，照它定卡片高度。
                            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                                if index == 0 { pageHeight = height }
                            }
                            .containerRelativeFrame(.horizontal)
                            .id(index)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollIndicators(.hidden)
            .scrollPosition(id: $page)
            .frame(height: pageHeight)
            if pages.count > 1 {
                dots(count: pages.count)
            }
        }
        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        // 改一筆：打開就翻到選好的那一格所在的頁。記新的還沒選，停在第一頁。
        .onAppear { page = pageOf(selection) }
        .onChange(of: resetKey) { _, _ in turn(to: 0) }
        // 打開才量得到高度、改成一排：頁數重算過，再翻到選好的那一格。
        .onChange(of: rows) { _, _ in page = pageOf(selection) }
        // 分類變少（常用分類拿掉幾個），停在已經不存在的頁就退回最後一頁。
        .onChange(of: pages.count) { _, count in
            if (page ?? 0) >= count { turn(to: max(count - 1, 0)) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("categoryPager")
    }

    private func grid(_ items: [TxCategory], bottomInset: CGFloat) -> some View {
        LazyVGrid(columns: columns, spacing: Theme.Part.cellRowGap) {
            ForEach(items) { category in
                CategoryCell(
                    category: category, isSelected: category.id == selection,
                    // 水族館開著時，選中的分類亮出對應那一缸的顏色（分類糖果鍵）。
                    isLit: category.id == selection && model.lightsTank(category)
                ) {
                    if selection != category.id { Haptics.selected() }
                    selection = category.id
                }
                .accessibilityAddTraits(category.id == selection ? .isSelected : [])
                .accessibilityIdentifier("category_\(category.name)")
                .modifier(MuseumCategoryBadge(category: category, shows: showsMaterials))
            }
        }
        .padding(.horizontal, Gap.group)
        // 上面 16、跟排距一樣；有小圓點時下面留 20（字自己會往下佔幾點，看起來才有 12 以上），圓點自己再帶下緣。
        .padding(.top, Theme.Part.cellRowGap)
        .padding(.bottom, bottomInset)
    }

    /// 頁數的小圓點。點不到（太小），翻頁靠滑；讀屏念「分類第幾頁，共幾頁」。
    private func dots(count: Int) -> some View {
        let current = min(page ?? 0, count - 1)
        return HStack(spacing: Gap.item) {
            ForEach(0 ..< count, id: \.self) { index in
                Circle()
                    .fill(index == current ? Theme.accent : Theme.tertiaryText)
                    .frame(width: Theme.Part.pageDot, height: Theme.Part.pageDot)
            }
        }
        .padding(.bottom, Gap.group)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Words.Entry.categoryPage(current + 1, of: count))
        .accessibilityIdentifier("categoryPageDots")
    }

    private func pageOf(_ id: UUID?) -> Int {
        guard let id, let index = categories.firstIndex(where: { $0.id == id }) else { return 0 }
        return index / pageSize
    }

    private func turn(to index: Int) {
        if reduceMotion {
            page = index
        } else {
            withAnimation(Motion.change) { page = index }
        }
    }
}

extension Words.Entry {
    static func categoryPage(_ current: Int, of count: Int) -> String {
        "分類第 \(current) 頁，共 \(count) 頁"
    }
}
