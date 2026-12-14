import FinanceCore
import SwiftUI

// 記一筆畫面上的小零件。從 EntrySheet.swift 搬出來（那個檔太長），樣子和用法都沒變。

/// 連續記帳開著沒有。記在手機上，下次開記一筆還在。
enum ContinuousEntry {
    static let storageKey = "baicai.continuousEntry"
}

/// 金額左邊：選了哪一類。還沒選是一格虛線。
struct PickedCategory: View {
    let category: TxCategory?

    var body: some View {
        HStack(spacing: Gap.group) {
            if let category {
                CategoryIcon(category: category)
            } else {
                RoundedRectangle(cornerRadius: Theme.badgeRadius, style: .continuous)
                    .strokeBorder(Theme.tertiaryText, style: Theme.Part.emptyBadge)
                    .frame(width: Theme.Part.badge, height: Theme.Part.badge)
                    .accessibilityHidden(true)
            }
            Text(category?.name ?? Words.Entry.pickCategory)
                .font(category == nil ? Typo.body.font : Typo.title3.font)
                .foregroundStyle(category == nil ? Theme.secondaryText : Theme.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .accessibilityLabel(category.map { Words.Entry.picked($0.name) } ?? Words.Entry.pickCategory)
        }
    }
}

/// 「分類」和右邊的「編輯」那一排。固定在格子上面，分類捲到哪裡都按得到「編輯」。
struct CategoryHeader: View {
    let onEdit: () -> Void

    var body: some View {
        HStack {
            Text(Words.Entry.category)
                .foregroundStyle(Theme.secondaryText)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: Gap.item)
            Button(action: onEdit) {
                Text(Words.Entry.editCategories)
                    .foregroundStyle(Theme.accent)
                    .frame(minWidth: Metric.touch, minHeight: Metric.touch, alignment: .trailing)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .accessibilityLabel(Words.Entry.editCategoriesSpoken)
            .accessibilityIdentifier("editCategories")
        }
        .font(Typo.subheadline.font)
        .padding(.horizontal, Gap.screenMargin + Gap.tight)
    }
}

/// 分類格。記一筆、固定支出、常用分類共用。
struct CategoryCell: View {
    let category: TxCategory
    let isSelected: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            // 圖示和字隔開一點，字才看得出是跟著上面那個圖示的（多米 2026-12-15：圖示看起來太擠）。
            VStack(spacing: Theme.Part.cellGap) {
                Image(systemName: category.icon)
                    .font(Typo.body.font)
                    // 色塊大小固定，圖示放大到這裡為止，不撐出去。
                    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                    .foregroundStyle(isSelected ? Theme.onTint : Theme.primaryText)
                    .frame(width: Theme.Part.cellIconWidth, height: Theme.Part.cellIconHeight)
                    .background(
                        isSelected ? Theme.tint(category.tint) : Theme.background,
                        in: RoundedRectangle(cornerRadius: Theme.badgeRadius, style: .continuous)
                    )
                Text(category.name)
                    .font(Typo.footnote.font.weight(isSelected ? .semibold : .regular))
                    .foregroundStyle(Theme.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, minHeight: Theme.Part.cell)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
    }
}

/// 連續記帳的開關：一顆膠囊，開了變淡主色底、多一個勾。只有記新的才有。
/// 多米 2026-12-15：原本的「空心圓＋字」看起來像單選題，位置也不對，改成這顆、放在日期右邊。
struct ContinuousToggle: View {
    @Binding var isOn: Bool

    var body: some View {
        Button {
            isOn.toggle()
        } label: {
            HStack(spacing: Gap.tight) {
                Image(systemName: "repeat")
                Text(Words.Entry.continuous)
                if isOn {
                    Image(systemName: "checkmark")
                }
            }
            .font(Typo.subheadline.font.weight(isOn ? .semibold : .regular))
            .imageScale(.small)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .foregroundStyle(isOn ? Theme.accent : Theme.secondaryText)
            .padding(.horizontal, Gap.group)
            .frame(minHeight: Metric.buttonCompact)
            .background(isOn ? Theme.accentSoft : Theme.card, in: Capsule())
            // 看起來是 36 高的膠囊，按得到的範圍補到 44。
            .frame(minHeight: Metric.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityLabel(Words.Entry.continuous)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityHint(Words.Entry.continuousHint)
        .accessibilityIdentifier("entryContinuous")
    }
}

/// 數字鍵盤。右邊一欄是退格和記下。
struct Keypad: View {
    @Binding var pad: AmountPad
    let canSave: Bool
    let onSave: () -> Void

    private static let keyHeight = Metric.button
    private static let tallHeight: CGFloat = keyHeight * 2 + Gap.item

    var body: some View {
        HStack(spacing: Gap.item) {
            VStack(spacing: Gap.item) {
                row(["1", "2", "3"])
                row(["4", "5", "6"])
                row(["7", "8", "9"])
                row(["00", "0"])
            }
            VStack(spacing: Gap.item) {
                Button {
                    pad.backspace()
                } label: {
                    Image(systemName: "delete.left")
                        .font(Typo.title2.font.weight(.regular))
                        .frame(maxWidth: .infinity, minHeight: Self.tallHeight)
                        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.keyRadius, style: .continuous))
                }
                // 按住連刪。
                .buttonRepeatBehavior(.enabled)
                .accessibilityLabel(Words.Entry.backspace)
                .accessibilityIdentifier("key_back")

                Button(action: onSave) {
                    Text(Words.Entry.save)
                        .frame(maxWidth: .infinity, minHeight: Self.tallHeight)
                        .primaryFill()
                        .clipShape(RoundedRectangle(cornerRadius: Theme.keyRadius, style: .continuous))
                }
                .disabled(!canSave)
                .accessibilityIdentifier("entrySave")
            }
            .frame(width: Theme.Part.keySide)
        }
        .buttonStyle(.press)
        .foregroundStyle(Theme.primaryText)
    }

    private func row(_ keys: [String]) -> some View {
        HStack(spacing: Gap.item) {
            ForEach(keys, id: \.self) { key in
                Button {
                    pad.press(key)
                } label: {
                    Text(key)
                        .font(Typo.title2.font.weight(.regular).monospacedDigit())
                        .frame(maxWidth: .infinity, minHeight: Self.keyHeight)
                        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.keyRadius, style: .continuous))
                }
                .accessibilityIdentifier("key_\(key)")
            }
        }
    }
}
