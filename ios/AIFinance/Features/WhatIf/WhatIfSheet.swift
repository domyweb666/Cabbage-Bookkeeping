import FinanceCore
import SwiftUI

/// 要開的「如果少花一點」。起點是點下去那一刻算好的。
struct WhatIfTarget: Identifiable {
    let base: WhatIfBase

    var id: String { "whatIf" }
}

/// 加減鍵的尺寸，只有這個檔用。
private enum StepSize {
    /// 畫出來的圓。按得到的範圍是 Metric.touch 見方。
    static let circle: CGFloat = 32
    static let outline: CGFloat = 1.5
    /// 中間的數字，放得下六位數。
    static let value: CGFloat = 68
}

/// 如果少花一點（線框 B 加減鍵）：上面每類一列加減鍵、每項固定支出一個開關，
/// 下面固定一塊講每月少花多少、一年多少，最下面的按鈕把每月預算存下來。
/// 調的結果不存，關掉就清掉；按了按鈕才存預算。
struct WhatIfSheet: View {
    @Environment(LedgerModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    let base: WhatIfBase

    @State private var choice = WhatIfChoice()
    @State private var saveFailed = false

    /// 字放到很大時，結果那幾行搬到可以捲的地方，底部留按鈕就好。
    private var isLarge: Bool { typeSize.isAccessibilitySize }

    var body: some View {
        let figures = WhatIf.result(base, choice)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Gap.section) {
                    if isLarge {
                        summary(figures)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .card()
                    }
                    if !base.categories.isEmpty { categoryPart }
                    if !base.fixed.isEmpty { fixedPart }
                }
                .padding(.horizontal, Gap.screenMargin)
                .padding(.vertical, Gap.group)
            }
            .background(Theme.background.ignoresSafeArea())
            .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar(figures) }
            .navigationTitle(Words.WhatIf.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(Words.close) { dismiss() }
                        .accessibilityIdentifier("whatIfClose")
                }
            }
            .alert(Words.Failure.saveTitle, isPresented: $saveFailed) {
                Button(Words.ok, role: .cancel) {}
            } message: {
                Text(Words.Failure.saveMessage)
            }
        }
        .tint(Theme.accent)
    }

    // MARK: - 每類一列

    private var categoryPart: some View {
        part(WhatIfText.categoriesTitle) {
            ForEach(base.categories) { line in
                if line.id != base.categories.first?.id { rowDivider }
                categoryRow(line)
            }
        }
    }

    private func categoryRow(_ line: WhatIfCategory) -> some View {
        Group {
            if isLarge {
                // 字很大時一排放不下：名字一行，加減鍵排到下面。
                VStack(alignment: .leading, spacing: Gap.item) {
                    categoryLabel(line)
                    stepper(line)
                }
            } else {
                HStack(spacing: Gap.tight) {
                    categoryLabel(line)
                    stepper(line)
                }
            }
        }
        .padding(.vertical, Gap.item)
    }

    private func categoryLabel(_ line: WhatIfCategory) -> some View {
        VStack(alignment: .leading, spacing: Gap.tight) {
            Text(line.name)
                .font(Typo.body.font)
                .foregroundStyle(Theme.primaryText)
                .lineLimit(1)
            Text(WhatIfText.usual(line))
                .font(Typo.footnote.font.monospacedDigit())
                .foregroundStyle(Theme.secondaryText)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// 減號、現在調到多少、加號。調過的數字用粗體。
    private func stepper(_ line: WhatIfCategory) -> some View {
        let value = choice.amount(of: line)
        return HStack(spacing: 0) {
            stepButton(
                "minus", label: WhatIfText.lowerSpoken(line), id: "whatIfMinus_\(line.name)",
                enabled: choice.canLower(line)
            ) {
                choice.lower(line)
            }
            AmountText(
                text: Money.grouped(value), value: value,
                font: Typo.body.font.weight(choice.isChanged(line) ? .bold : .regular)
            )
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(minWidth: StepSize.value)
            .accessibilityIdentifier("whatIfValue_\(line.name)")
            stepButton(
                "plus", label: WhatIfText.raiseSpoken(line), id: "whatIfPlus_\(line.name)",
                enabled: choice.canRaise(line)
            ) {
                choice.raise(line)
            }
        }
    }

    /// 畫的是小圓，按得到的範圍是 Metric.touch 見方。按住會一直加減；到底了就不能按。
    private func stepButton(
        _ symbol: String, label: String, id: String, enabled: Bool, action: @escaping () -> Void
    ) -> some View {
        let color = enabled ? Theme.accent : Theme.disabledText
        return Button {
            action()
            Haptics.selected()
        } label: {
            Image(systemName: symbol)
                .font(Typo.subheadline.font.weight(.semibold))
                // 圓的大小固定，符號放大到這裡為止。
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                .foregroundStyle(color)
                .frame(width: StepSize.circle, height: StepSize.circle)
                .overlay { Circle().strokeBorder(color, lineWidth: StepSize.outline) }
                .frame(width: Metric.touch, height: Metric.touch)
                .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .buttonRepeatBehavior(.enabled)
        .disabled(!enabled)
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }

    // MARK: - 固定支出

    private var fixedPart: some View {
        part(Words.WhatIf.fixedTitle) {
            ForEach(base.fixed) { item in
                if item.id != base.fixed.first?.id { rowDivider }
                fixedRow(item)
            }
        }
    }

    private func fixedRow(_ item: WhatIfFixed) -> some View {
        HStack(spacing: Gap.group) {
            VStack(alignment: .leading, spacing: Gap.tight) {
                Text(item.title)
                    .font(Typo.body.font)
                    .foregroundStyle(Theme.primaryText)
                    .lineLimit(isLarge ? nil : 1)
                Text(WhatIfText.fixedAmount(item))
                    .font(Typo.footnote.font.monospacedDigit())
                    .foregroundStyle(Theme.secondaryText)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            // 開著是照付，關掉就是不再付。名稱藏起來，讀螢幕的人還是聽得到。
            Toggle(item.title, isOn: paying(item))
                .labelsHidden()
                .tint(Theme.accent)
                .accessibilityIdentifier("whatIfFixed_\(item.title)")
        }
        .padding(.vertical, Gap.item)
        .padding(.trailing, Gap.item)
    }

    private func paying(_ item: WhatIfFixed) -> Binding<Bool> {
        Binding(
            get: { choice.isPaying(item) },
            set: { choice.setPaying($0, item) }
        )
    }

    // MARK: - 一組：小標加一張白卡

    private func part<Rows: View>(_ title: String, @ViewBuilder rows: () -> Rows) -> some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            Text(title)
                .font(Typo.footnote.font.monospacedDigit())
                .foregroundStyle(Theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Gap.tight)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                rows()
            }
            // 右邊留少一點：加減鍵按得到的範圍比畫出來的圓大。
            .padding(.leading, Gap.cardPad)
            .padding(.trailing, Gap.item)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        }
    }

    /// 列跟列中間的線，左右縮得一樣多。
    private var rowDivider: some View {
        RowDivider().padding(.trailing, Gap.item)
    }

    // MARK: - 結果與按鈕

    private func bottomBar(_ figures: WhatIfResult) -> some View {
        VStack(alignment: .leading, spacing: Gap.group) {
            if !isLarge { summary(figures) }
            Button(action: save) {
                Text(WhatIfText.saveButton(figures))
                    .lineLimit(isLarge ? 2 : 1)
                    .minimumScaleFactor(0.7)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, Gap.cardPad)
                    .padding(.vertical, isLarge ? Gap.item : 0)
                    .frame(maxWidth: .infinity, minHeight: Metric.button)
                    .primaryFill()
                    .clipShape(Capsule())
            }
            .buttonStyle(.press)
            .disabled(!figures.canSave || model.loadFailed)
            .accessibilityIdentifier("whatIfSave")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Gap.screenMargin)
        .padding(.vertical, Gap.group)
        .background(Theme.card)
        .overlay(alignment: .top) { RowDivider() }
    }

    /// 每月少花多少、一年多少，下面一句存錢（有在存才有）。還沒調的時候說怎麼開始。
    private func summary(_ figures: WhatIfResult) -> some View {
        VStack(alignment: .leading, spacing: Gap.tight) {
            if isLarge {
                VStack(alignment: .leading, spacing: Gap.tight) {
                    cutBlock(figures)
                    yearText(figures)
                }
            } else {
                HStack(alignment: .lastTextBaseline, spacing: Gap.group) {
                    cutBlock(figures)
                    Spacer(minLength: 0)
                    yearText(figures)
                }
            }
            note(figures)
        }
    }

    private func cutBlock(_ figures: WhatIfResult) -> some View {
        VStack(alignment: .leading, spacing: Gap.tight) {
            Text(Words.WhatIf.cutLabel)
                .font(Typo.subheadline.font)
                .foregroundStyle(Theme.secondaryText)
            AmountText(
                text: Money.format(figures.cut), value: figures.cut,
                color: figures.cut == 0 ? Theme.secondaryText : Theme.accentStrong,
                font: Typo.title1.font
            )
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .accessibilityIdentifier("whatIfCut")
        }
    }

    @ViewBuilder
    private func yearText(_ figures: WhatIfResult) -> some View {
        if figures.cut > 0 {
            Text(WhatIfText.yearly(figures))
                .font(Typo.subheadline.font.monospacedDigit())
                .foregroundStyle(Theme.primaryText)
                .lineLimit(1)
                .accessibilityIdentifier("whatIfYear")
        }
    }

    @ViewBuilder
    private func note(_ figures: WhatIfResult) -> some View {
        if let savings = figures.savings {
            Text(WhatIfText.savings(savings))
                .font(Typo.subheadline.font.monospacedDigit())
                .foregroundStyle(Theme.primaryText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("whatIfSavings")
        } else if figures.cut == 0 {
            Text(Words.WhatIf.hint)
                .font(Typo.subheadline.font)
                .foregroundStyle(Theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// 把每月預算存成新的數字。存好就關掉，分析頁底下出一則提示；沒存成留在這一頁。
    private func save() {
        let figures = WhatIf.result(base, choice)
        guard figures.canSave else { return }
        if model.setBudget(figures.newBudget) {
            model.notice(WhatIfText.saved(figures.newBudget))
            dismiss()
        } else {
            saveFailed = true
        }
    }
}
