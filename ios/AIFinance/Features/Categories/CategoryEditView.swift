import FinanceCore
import SwiftUI

/// 要編輯的分類。category 是 nil 代表新增。
struct CategoryTarget: Hashable, Identifiable {
    let kind: TxType
    let category: TxCategory?

    var id: String { category?.id.uuidString ?? "new" }
}

/// 新增分類、改名字與圖示。不提供排序（多米 2026-11-26 QC-0015）。
/// 按「存分類」才一次存，按「取消」就當作沒動過。
struct CategoryEditView: View {
    @Environment(LedgerModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    private let target: CategoryTarget
    @State private var name: String
    @State private var icon: String
    /// 算在哪一類，拿那一類的水族館材料。nil 是都不是（拿自選材料）。
    @State private var bidGroup: WeeklyBidGroup?
    @AppStorage(GameLayer.storageKey) private var aquariumOn = true
    @State private var saveFailed = false
    @State private var confirmDelete = false

    private let columns = [GridItem(.adaptive(minimum: Metric.touch), spacing: Gap.item)]

    init(target: CategoryTarget) {
        self.target = target
        _name = State(initialValue: target.category?.name ?? "")
        _icon = State(initialValue: target.category?.icon ?? Categories.icons[0])
        _bidGroup = State(initialValue: target.category?.bidGroup)
    }

    private var categoryID: UUID? { target.category?.id }

    /// 內建分類原本的樣子，自己新增的是 nil。
    private var builtIn: TxCategory? { categoryID.flatMap { Categories.find($0) } }

    /// 動過的內容不給滑掉，要走就按「取消」。
    private var isDirty: Bool {
        name != (target.category?.name ?? "") || icon != (target.category?.icon ?? Categories.icons[0])
            || bidGroup != target.category?.bidGroup
    }

    private var problem: CategoryNameProblem? {
        model.book.problem(with: name, kind: target.kind, excluding: categoryID)
    }

    /// 還沒開始打字就不先說「要有名字」。
    private var shownProblem: CategoryNameProblem? {
        problem == .empty && target.category == nil ? nil : problem
    }

    /// 選中的圖示用這個分類的色塊顏色，跟記一筆的格子一樣。
    private var tint: CategoryTint {
        target.category?.tint ?? (target.kind == .income ? .income : .other)
    }

    private var isCustom: Bool { categoryID.map { model.book.isCustom($0) } ?? false }

    /// 內建分類本來就有，不用選。收入固定拿自選材料；水族館關著時也不出現。
    private var showsBidGroup: Bool {
        GameLayer.shows(aquariumOn) && target.kind == .expense && (target.category == nil || isCustom)
    }

    private var isLastShown: Bool {
        guard let id = categoryID else { return false }
        return model.book.isShown(id) && model.book.shown(of: target.kind).count == 1
    }

    var body: some View {
        List {
            Group {
                nameSection
                if showsBidGroup { bidGroupSection }
                iconSection
                if let id = categoryID, let builtIn, model.book.isRenamed(id) { restoreSection(builtIn) }
                if isCustom { deleteSection }
            }
            .listRowBackground(Theme.card)
        }
        .ledgerList()
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle(target.category == nil ? Words.CategoryEdit.newTitle : Words.CategoryEdit.editTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .interactiveDismissDisabled(isDirty)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(Words.cancel) { dismiss() }
                    .accessibilityIdentifier("categoryCancel")
            }
            ToolbarItem(placement: .primaryAction) {
                Button(Words.CategoryEdit.save) { save() }
                    .fontWeight(.semibold)
                    .disabled(problem != nil)
                    .accessibilityIdentifier("categorySave")
            }
        }
        .alert(Words.Failure.saveTitle, isPresented: $saveFailed) {
            Button(Words.ok, role: .cancel) {}
        } message: {
            Text(Words.Failure.saveMessage)
        }
        .alert(Words.CategoryEdit.deleteTitle(target.category?.name ?? ""), isPresented: $confirmDelete) {
            Button(Words.CategoryEdit.delete, role: .destructive) { delete() }
            Button(Words.cancel, role: .cancel) {}
        } message: {
            Text(Words.CategoryEdit.deleteMessage)
        }
    }

    private var nameSection: some View {
        Section {
            TextField(Words.CategoryEdit.namePrompt, text: $name)
                .font(Typo.body.font)
                .submitLabel(.done)
                .accessibilityLabel(Words.CategoryEdit.nameSection)
                .accessibilityIdentifier("categoryName")
        } header: {
            header(Words.CategoryEdit.nameSection)
        } footer: {
            if let shownProblem {
                Text(Words.CategoryEdit.problem(shownProblem))
                    .font(Typo.footnote.font)
                    .foregroundStyle(Theme.destructive)
                    .accessibilityIdentifier("categoryNameProblem")
            } else if target.kind == .expense, name.contains(Words.CategoryEdit.cardBill) {
                Text(Words.CategoryEdit.cardBillHint)
                    .font(Typo.footnote.font)
                    .foregroundStyle(Theme.secondaryText)
                    .accessibilityIdentifier("cardBillHint")
            }
        }
    }

    /// 記在這一類時拿哪一種水族館材料。
    private var bidGroupSection: some View {
        Section {
            Picker(Words.MuseumHome.categoryGroup, selection: $bidGroup) {
                Text(Words.MuseumHome.categoryNone).tag(WeeklyBidGroup?.none)
                ForEach(WeeklyBidGroup.allCases, id: \.self) { group in
                    Text(Words.Bid.name(group)).tag(WeeklyBidGroup?.some(group))
                }
            }
            .pickerStyle(.menu)
            .font(Typo.body.font)
            .accessibilityIdentifier("categoryBidGroup")
        } footer: {
            Text(Words.MuseumHome.categoryNote)
                .font(Typo.footnote.font)
                .foregroundStyle(Theme.secondaryText)
        }
    }

    private var iconSection: some View {
        Section {
            LazyVGrid(columns: columns, spacing: Gap.item) {
                ForEach(Array(Categories.icons.enumerated()), id: \.element) { index, symbol in
                    Button {
                        if icon != symbol { Haptics.selected() }
                        icon = symbol
                    } label: {
                        Image(systemName: symbol)
                            .font(Typo.body.font)
                            .foregroundStyle(icon == symbol ? Theme.onTint : Theme.primaryText)
                            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                            .frame(width: Metric.touch, height: Metric.touch)
                            .background(
                                icon == symbol ? Theme.tint(tint) : Theme.background,
                                in: RoundedRectangle(cornerRadius: Theme.badgeRadius, style: .continuous)
                            )
                    }
                    .buttonStyle(.press)
                    .accessibilityLabel(Words.CategoryEdit.icon(index + 1))
                    .accessibilityAddTraits(icon == symbol ? .isSelected : [])
                    .accessibilityIdentifier("icon_\(symbol)")
                }
            }
            .padding(.vertical, Gap.item)
        } header: {
            header(Words.CategoryEdit.iconSection)
        }
    }

    private func restoreSection(_ original: TxCategory) -> some View {
        Section {
            Button(Words.CategoryEdit.restore) {
                name = original.name
                icon = original.icon
            }
            .disabled(name == original.name && icon == original.icon)
            .accessibilityIdentifier("categoryRestore")
        }
    }

    private var deleteSection: some View {
        Section {
            Button(Words.CategoryEdit.delete, role: .destructive) { confirmDelete = true }
                .disabled(isLastShown)
                .accessibilityIdentifier("categoryDelete")
        } footer: {
            if isLastShown {
                Text(Words.CategoryEdit.lastOne)
                    .font(Typo.footnote.font)
                    .foregroundStyle(Theme.secondaryText)
            }
        }
    }

    private func header(_ text: String) -> some View {
        Text(text)
            .font(Typo.footnote.font)
            .foregroundStyle(Theme.secondaryText)
            .textCase(nil)
    }

    private func save() {
        guard problem == nil else { return }
        let saved = model.changeBook { book in
            let id: UUID = categoryID ?? UUID()
            let changed: Bool = categoryID == nil
                ? book.add(name, icon: icon, kind: target.kind, id: id, at: Date())
                : book.edit(id, name: name, icon: icon, moved: 0)
            if changed, bidGroup != target.category?.bidGroup { book.setBidGroup(bidGroup, for: id) }
            return changed
        }
        guard saved else {
            saveFailed = true
            return
        }
        Haptics.saved()
        dismiss()
    }

    private func delete() {
        guard let id = categoryID else { return }
        if model.changeBook({ $0.delete(id, at: Date()) }) {
            Haptics.deleted()
            dismiss()
        } else {
            saveFailed = true
        }
    }
}
