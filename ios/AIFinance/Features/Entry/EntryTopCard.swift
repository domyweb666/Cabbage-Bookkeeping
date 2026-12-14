import FinanceCore
import SwiftUI

/// 記一筆最上面那張白卡：第一列是選了哪一類、多少錢，第二列是備註。
/// 多米 2026-12-15：備註原本在最下面，一點就要把數字鍵盤收掉、把整排推到系統鍵盤上面，版面一直跳。
/// 搬到最上面之後，系統鍵盤直接蓋住下半部，這張卡一個點都不用動。
struct EntryTopCard: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let category: TxCategory?
    let amount: Int
    @Binding var note: String
    var noteFocused: FocusState<Bool>.Binding
    /// 連續記帳剛記下的那一筆。有的話蓋在金額那一列上。
    let justSaved: Toast?
    let onUndo: (Toast) -> Void

    private var isTyping: Bool { noteFocused.wrappedValue }

    var body: some View {
        VStack(spacing: 0) {
            amountRow
                .overlay { savedNotice }
            RowDivider()
                .padding(.horizontal, Gap.cardPad)
            noteRow
        }
        .background(Theme.card)
        // 提示蓋在金額那一列時是方的，跟著卡片的圓角一起切。
        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .animation(reduceMotion ? nil : Motion.change, value: justSaved)
    }

    /// 這一筆是什麼、多少錢。
    private var amountRow: some View {
        HStack(spacing: Gap.group) {
            PickedCategory(category: category)
            Spacer(minLength: 0)
            HStack(alignment: .firstTextBaseline, spacing: Gap.tight) {
                Text(Words.currency)
                    .font(Typo.subheadline.font)
                    .foregroundStyle(Theme.secondaryText)
                AmountText(
                    text: Money.grouped(amount),
                    color: amount == 0 ? Theme.secondaryText : Theme.primaryText,
                    font: .system(.largeTitle, design: .rounded).bold()
                )
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .accessibilityIdentifier("entryAmount")
            }
            // 位置不夠的時候先縮分類名，金額最後才縮。
            .layoutPriority(1)
        }
        .padding(.horizontal, Gap.cardPad)
        .padding(.vertical, Gap.item)
    }

    /// 連續記帳時視窗不收，明細上的提示條看不到，所以剛記下的那一筆（含復原）蓋在金額那一列上。
    /// 這時金額本來就是空的；一開始填下一筆就讓開。只蓋這一列，備註欄照樣能點。
    @ViewBuilder
    private var savedNotice: some View {
        if let toast = justSaved {
            HStack(spacing: Gap.group) {
                Image(systemName: "checkmark.circle.fill")
                    .font(Typo.title3.font)
                    .foregroundStyle(Theme.accent)
                    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                    .accessibilityHidden(true)
                Text(toast.message)
                    .font(Typo.subheadline.font)
                    .foregroundStyle(Theme.primaryText)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .accessibilityIdentifier("entrySavedText")
                Spacer(minLength: 0)
                if toast.undo != nil {
                    Button(Words.Ledger.undo) { onUndo(toast) }
                        .font(Typo.subheadline.font.weight(.semibold))
                        .frame(minWidth: Metric.touch, minHeight: Metric.touch)
                        .accessibilityIdentifier("entryUndo")
                }
            }
            .padding(.horizontal, Gap.cardPad)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.card)
            .transition(.opacity)
        }
    }

    /// 備註：前面一支筆、裡面看分類問一句，看起來是「等你寫一句」而不是「可以跳過」。
    /// 點到整列都會開鍵盤。正在打或寫了字，筆變實心；不描整張卡的外框，游標在閃就看得出來在這一列。
    private var noteRow: some View {
        HStack(spacing: Gap.item) {
            Image(systemName: isTyping || !note.isEmpty ? "pencil" : "pencil.line")
                .font(Typo.body.font.weight(.semibold))
                .foregroundStyle(Theme.accent)
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                .accessibilityHidden(true)
            TextField(
                Words.Entry.note, text: $note,
                prompt: Text(Words.Entry.notePrompt(category)).foregroundStyle(Theme.secondaryText)
            )
            .focused(noteFocused)
            .submitLabel(.done)
            .onSubmit { noteFocused.wrappedValue = false }
            .accessibilityIdentifier("entryNote")
            if !note.isEmpty {
                clearButton
            }
        }
        .padding(.leading, Gap.cardPad)
        // 有清除鈕時，它自己 44 寬的觸控區就是右邊的留白。
        .padding(.trailing, note.isEmpty ? Gap.cardPad : Gap.tight)
        .frame(minHeight: Metric.field)
        .contentShape(Rectangle())
        .onTapGesture { noteFocused.wrappedValue = true }
    }

    /// 一次清掉整句。選錯建議、想重打的時候不用按住退格。
    private var clearButton: some View {
        Button {
            note = ""
        } label: {
            Image(systemName: "xmark.circle.fill")
                .font(Typo.body.font)
                .foregroundStyle(Theme.secondaryText)
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                .frame(width: Metric.touch, height: Metric.touch)
                .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityLabel(Words.Entry.clearNote)
        .accessibilityIdentifier("entryNoteClear")
    }
}

/// 備註欄下面那一排：以前寫過的備註，一顆一句，橫的捲。點一顆就填進備註（多米 2026-12-15）。
/// 找哪幾句由 FinanceCore 的 NoteBook 決定，這裡只管畫。
struct NoteSuggestionBar: View {
    let items: [NoteSuggestion]
    let onPick: (NoteSuggestion) -> Void

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Gap.item) {
                ForEach(items) { item in
                    chip(item)
                }
            }
            .padding(.horizontal, Gap.screenMargin)
        }
        .scrollIndicators(.hidden)
        // 打的字對不上任何一句時，這一排留著位置不收：收了下面整塊會跟著跳。
        .frame(minHeight: Metric.touch)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Words.Entry.suggestions)
        .accessibilityIdentifier("noteSuggestions")
    }

    private func chip(_ item: NoteSuggestion) -> some View {
        Button {
            onPick(item)
        } label: {
            Text(item.note)
                .font(Typo.subheadline.font)
                .foregroundStyle(Theme.primaryText)
                .lineLimit(1)
                .padding(.horizontal, Gap.group)
                .frame(minHeight: Metric.buttonCompact)
                .background(Theme.card, in: Capsule())
                // 看起來是 36 高的膠囊，按得到的範圍補到 44。
                .frame(minHeight: Metric.touch)
                .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityLabel(item.note)
        .accessibilityHint(Words.Entry.suggestionHint)
        .accessibilityIdentifier("noteSuggestion_\(item.note)")
    }
}
