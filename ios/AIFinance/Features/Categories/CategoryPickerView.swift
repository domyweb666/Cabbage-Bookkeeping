import FinanceCore
import SwiftUI

/// 常用分類（多米 2026-12-15 選「A：圖示格子，放鬆」）：全部分類照大組排，一組一張卡。
/// 深色的是放進記一筆的，淡色的是沒放的；點一下放進去或拿出來，格子不跳位置。改了就存，不用另外按儲存。
/// 按住一格可以改名字和圖示。不提供排序（多米 2026-11-26 QC-0015：不需要）。
/// 從記一筆進來是彈出來的（有「完成」），從設定進來是往右推的。
struct CategoryPickerView: View {
    @Environment(LedgerModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    @State private var kind: TxType
    @State private var target: CategoryTarget?
    @State private var confirmReset = false
    @State private var saveFailed = false
    private let showsDone: Bool

    init(kind: TxType = .expense, showsDone: Bool) {
        _kind = State(initialValue: kind)
        self.showsDone = showsDone
    }

    /// 四欄；字放到無障礙大小時改三欄，名字才放得下、不用一個字一行。
    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: Gap.item), count: typeSize.isAccessibilitySize ? 3 : 4)
    }

    private var isLastOne: Bool { model.book.shown(of: kind).count == 1 }

    var body: some View {
        ScrollView {
            // 組和組之間只給 4，分組標題上面自己還有 12，卡底到下一組標題一共 16。
            VStack(alignment: .leading, spacing: Gap.tight) {
                ForEach(model.book.groups(kind)) { group in
                    section(group)
                }
                resetButton
                    .padding(.top, Gap.section)
            }
            .padding(.horizontal, Gap.screenMargin)
            .padding(.bottom, Theme.pageBottom)
        }
        .background(Theme.background.ignoresSafeArea())
        .safeAreaInset(edge: .top, spacing: 0) { switcher }
        .navigationTitle(Words.Categories.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            // 新增放在右上角，不用捲到最下面找。
            ToolbarItem(placement: .primaryAction) {
                Button {
                    target = CategoryTarget(kind: kind, category: nil)
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel(Words.Categories.add)
                .accessibilityIdentifier("newCategory")
            }
            ToolbarItem(placement: .confirmationAction) {
                if showsDone {
                    Button(Words.done) { dismiss() }
                        .accessibilityIdentifier("categoriesDone")
                }
            }
        }
        // 用 sheet 不用往右推：推進去的畫面，左滑返回有時擋不住，打到一半的字會丟。
        .sheet(item: $target) { target in
            NavigationStack { CategoryEditView(target: target) }
                .tint(Theme.accent)
        }
        .alert(Words.Categories.resetTitle(kind), isPresented: $confirmReset) {
            Button(Words.Categories.reset, role: .destructive) { change { $0.reset(kind) } }
            Button(Words.cancel, role: .cancel) {}
        } message: {
            Text(Words.Categories.resetMessage(kind))
        }
        .alert(Words.Failure.saveTitle, isPresented: $saveFailed) {
            Button(Words.ok, role: .cancel) {}
        } message: {
            Text(Words.Failure.saveToast)
        }
    }

    /// 切支出／收入，下面一句說明。固定在上面，不跟著捲走。
    private var switcher: some View {
        VStack(alignment: .leading, spacing: Gap.group) {
            Picker(Words.Entry.kind, selection: $kind) {
                ForEach(TxType.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            Text(isLastOne ? Words.Categories.keepOne : Words.Categories.hint)
                .font(Typo.footnote.font)
                .foregroundStyle(Theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
                // 跟下面的分組標題對齊。
                .padding(.horizontal, Gap.tight)
                .accessibilityIdentifier("categoriesHint")
        }
        .padding(.horizontal, Gap.screenMargin)
        .padding(.vertical, Gap.item)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.background)
    }

    /// 一組：色點＋組名＋放了幾個，下面一張白卡放格子。
    private func section(_ group: CategoryGroup) -> some View {
        // 同一組的分類色都一樣；自己新增的算 other，收入全是 income。
        let tint = group.items.first?.tint ?? .other
        let picked = group.items.filter { model.book.isShown($0.id) }.count
        return VStack(alignment: .leading, spacing: 0) {
            groupHeader(group.name, tint: tint, picked: picked)
            LazyVGrid(columns: columns, spacing: Theme.Part.pickRowGap) {
                ForEach(group.items) { category in
                    cell(category)
                }
            }
            .padding(.vertical, Gap.cardPad)
            .padding(.horizontal, Gap.group)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        }
    }

    private func groupHeader(_ name: String, tint: CategoryTint, picked: Int) -> some View {
        HStack(spacing: Gap.item) {
            Circle()
                .fill(Theme.tint(tint))
                .frame(width: Theme.Part.groupDot, height: Theme.Part.groupDot)
                .accessibilityHidden(true)
            Text(name)
                .font(Typo.subheadline.font.weight(.semibold))
                .foregroundStyle(Theme.tintText(tint))
                .fixedSize(horizontal: false, vertical: true)
            Text(Words.Categories.picked(picked))
                .font(Typo.footnote.font)
                .foregroundStyle(Theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, Gap.tight)
        .padding(.top, Gap.group)
        .padding(.bottom, Gap.item)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    /// 恢復預設很少用，放在最下面。
    private var resetButton: some View {
        Button {
            confirmReset = true
        } label: {
            Text(Words.Categories.reset)
                .frame(maxWidth: .infinity, minHeight: Metric.touch, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.row)
        .font(Typo.body.font)
        .foregroundStyle(model.book.isStandard(kind) ? Theme.disabledText : Theme.accent)
        .disabled(model.book.isStandard(kind))
        .padding(.horizontal, Gap.cardPad)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .accessibilityIdentifier("resetCategories")
    }

    /// 深色＝放進記一筆，淡色＝沒放。按住跳出「編輯」。
    private func cell(_ category: TxCategory) -> some View {
        let isOn = model.book.isShown(category.id)
        return CategoryPickCell(category: category, isOn: isOn) { toggle(category) }
            .contextMenu {
                Button {
                    target = CategoryTarget(kind: kind, category: category)
                } label: {
                    Label(Words.Categories.edit(category.name), systemImage: "pencil")
                }
            }
            .accessibilityLabel(category.name)
            .accessibilityAddTraits(isOn ? .isSelected : [])
            .accessibilityHint(isOn && isLastOne ? Words.Categories.keepOne : "")
            .accessibilityAction(named: Words.Categories.edit(category.name)) {
                target = CategoryTarget(kind: kind, category: category)
            }
            .accessibilityIdentifier("pick_\(category.name)")
    }

    private func toggle(_ category: TxCategory) {
        if model.book.isShown(category.id) {
            guard !isLastOne else {
                Haptics.failed()
                return
            }
            if change({ $0.hide(category.id) }) { Haptics.selected() }
        } else {
            if change({ $0.show(category.id) }) { Haptics.selected() }
        }
    }

    /// 存成了回傳 true。
    @discardableResult
    private func change(_ edit: (inout CategoryBook) -> Void) -> Bool {
        let saved = model.changeBook { book in
            edit(&book)
            return true
        }
        if !saved { saveFailed = true }
        return saved
    }
}
