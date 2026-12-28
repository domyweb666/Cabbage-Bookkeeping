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
    @Environment(\.dynamicTypeSize) private var typeSize

    /// 這一筆的小提示。都沒有就只有標題。
    var hint = EntryHint()
    let onEdit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: Gap.item) {
                Text(Words.Entry.category)
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize()
                    .accessibilityAddTraits(.isHeader)
                // 提示夾在標題和「編輯」中間，本來就空著的地方，出不出現都不會推動版面。
                if !typeSize.isAccessibilitySize {
                    EntryHintLine(hint: hint)
                }
                Spacer(minLength: 0)
                Button(action: onEdit) {
                    Text(Words.Entry.editCategories)
                        .foregroundStyle(Theme.accent)
                        .fixedSize()
                        .frame(minWidth: Metric.touch, minHeight: Metric.touch, alignment: .trailing)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .accessibilityLabel(Words.Entry.editCategoriesSpoken)
                .accessibilityIdentifier("editCategories")
            }
            // 字放到無障礙大小時一排放不下，自己一行。
            if typeSize.isAccessibilitySize {
                EntryHintLine(hint: hint)
                    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                    .padding(.bottom, Gap.item)
            }
        }
        .font(Typo.subheadline.font)
        .padding(.horizontal, Gap.screenMargin + Gap.tight)
    }
}

/// 記一筆要順便說的一句：喊價那一組還剩多少、這筆拿什麼材料、今天的材料拿滿了。一次只說一件。
struct EntryHint {
    var category: TxCategory?
    var amount = 0
    /// 喊價那一組這週還剩多少（LedgerModel.bidLeft）。nil 不說。
    var bidLeft: Int?
    /// 這一筆記下會拿到幾份水族館材料（LedgerModel.nextMuseumGain）。0 不說。
    var materials = 0
    /// 記下這一筆之後離下一個目標還差多少，接在材料那一句後面。nil 不說。
    var goal: MuseumEntryGoal?
    /// 今天的材料拿滿了。
    var isFull = false
}

/// 上面那一句的樣子：小字、不加底色，不跟備註欄搶（多米 2026-12-28）。
struct EntryHintLine: View {
    @Environment(\.dynamicTypeSize) private var typeSize

    let hint: EntryHint

    var body: some View {
        if let left = hint.bidLeft {
            bidLine(left, amount: hint.amount)
                .transition(.opacity)
        } else if hint.materials > 0 {
            MuseumEntryLine(count: hint.materials, category: hint.category, goal: hint.goal)
                .transition(.opacity)
        } else if hint.isFull {
            MuseumEntryFullLine()
                .transition(.opacity)
        }
    }

    /// 花錢之前先看到這週還能花多少（多米 2026-12-23）。超過是淡橘，不用紅。
    /// 讀屏念得到完整的一句。
    private func bidLine(_ left: Int) -> some View {
        Text(Words.Bid.entryLine(left: left, amount: amount))
            .font(Typo.footnote.font.weight(.medium).monospacedDigit())
            .foregroundStyle(left < 0 ? Theme.crowdText : Theme.secondaryText)
            .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
            .minimumScaleFactor(typeSize.isAccessibilitySize ? 1 : 0.7)
            .accessibilityLabel(Words.Bid.entrySpoken(left: left, amount: amount))
            .accessibilityIdentifier("entryBidLine")
    }
}

/// 分類格。記一筆、固定支出共用（常用分類頁用 CategoryPickCell，長得一樣）。
/// 多米 2026-12-15 選「乙」：48 的圓角方塊、下面名字。選中的方塊填分類色、圖示白、字粗；
/// 其他的方塊填淡色、圖示用分類色，一眼分得出是哪一類。
/// 多米 2026-12-20 手感「分類糖果鍵」：按下壓扁、放開彈回來（CandyPressStyle）。
struct CategoryCell: View {
    let category: TxCategory
    let isSelected: Bool
    /// 選中、而且這一類在水族館有自己的缸：後面亮出那一缸的顏色。水族館關著時一定是 false，樣子跟以前一樣。
    var isLit = false
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(spacing: Theme.Part.cellGap) {
                Image(systemName: category.icon)
                    .font(Typo.title3.font)
                    // 方塊大小固定，圖示放大到這裡為止，不撐出去。
                    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                    .foregroundStyle(isSelected ? Theme.onTint : Theme.tint(category.tint))
                    .frame(width: Theme.Part.cellIcon, height: Theme.Part.cellIcon)
                    .background(
                        isSelected ? Theme.tint(category.tint) : Theme.tintSoft(category.tint),
                        in: RoundedRectangle(cornerRadius: Theme.Part.cellIconRadius, style: .continuous)
                    )
                Text(category.name)
                    .font(Typo.footnote.font.weight(isSelected ? .semibold : .regular))
                    .foregroundStyle(Theme.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, minHeight: Theme.Part.cell, alignment: .top)
            .background {
                if isLit { StripGlow(tint: category.tint) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.candy)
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
            .foregroundStyle(isOn ? Theme.onAccentSoft : Theme.secondaryText)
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
/// 多米 2026-12-20 手感「點鈔鍵盤」：數字鍵、退格每按一下輕震一下。「記下」不在這裡震，存好的那一下由 LedgerModel 震。
struct Keypad: View {
    @Binding var pad: AmountPad
    let canSave: Bool
    let onSave: () -> Void

    /// 鍵高 60（多米 2026-12-15）。分類卡固定兩排，剩下的高度給鍵盤：放得下就 60，手機矮就縮，最矮到觸控下限。
    private static let keyHeight = Theme.Part.key
    private static let keyMin = Metric.touch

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
                    tap { $0.backspace() }
                } label: {
                    Image(systemName: "delete.left")
                        .font(Typo.title2.font.weight(.regular))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.keyRadius, style: .continuous))
                }
                // 按住連刪。
                .buttonRepeatBehavior(.enabled)
                .accessibilityLabel(Words.Entry.backspace)
                .accessibilityIdentifier("key_back")

                Button(action: onSave) {
                    Text(Words.Entry.save)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .primaryFill()
                        .clipShape(RoundedRectangle(cornerRadius: Theme.keyRadius, style: .continuous))
                }
                .disabled(!canSave)
                .accessibilityIdentifier("entrySave")
            }
            .frame(width: Theme.Part.keySide)
        }
        // 四排數字鍵在 44 到 60 之間伸縮，右邊兩顆大鍵跟著撐滿。
        .frame(
            minHeight: Self.keyMin * 4 + Gap.item * 3,
            maxHeight: Self.keyHeight * 4 + Gap.item * 3
        )
        .buttonStyle(.press)
        .foregroundStyle(Theme.primaryText)
    }

    /// 按一鍵：金額有變才輕震一下。按了沒變的（已經是 0 再按 0 或退格、位數滿了）不震，手上就知道沒吃進去。
    private func tap(_ change: (inout AmountPad) -> Void) {
        let before = pad.value
        change(&pad)
        if pad.value != before { Haptics.keyTapped() }
    }

    private func row(_ keys: [String]) -> some View {
        HStack(spacing: Gap.item) {
            ForEach(keys, id: \.self) { key in
                Button {
                    tap { $0.press(key) }
                } label: {
                    Text(key)
                        .font(Typo.title2.font.weight(.regular).monospacedDigit())
                        .frame(maxWidth: .infinity, minHeight: Self.keyMin, maxHeight: Self.keyHeight)
                        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.keyRadius, style: .continuous))
                }
                .accessibilityIdentifier("key_\(key)")
            }
        }
    }
}
