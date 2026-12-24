import FinanceCore
import SwiftUI

// 對帳視窗上的零件：一行數字、有差額時的那張卡、主要按鈕的樣子、完成後的結果、珍珠那一列。

extension Theme.Part {
    /// 對帳視窗最下面那顆按鈕的圓角：一行字時看起來就是膠囊；字放大換成兩三行時，角不會把字切掉。
    static let reconcileButtonRadius = Metric.button / 2
}

/// 餘額那一格換成數字：空白、看不懂是 nil；0 可以（帳戶裡真的沒錢）。
/// 接受全形數字、千分位，跟預算視窗的格子同一套（BudgetDraft.amount）。
enum ReconcileInput {
    static func amount(of text: String) -> Int? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }
        return BudgetDraft.amount(of: trimmed)
    }
}

extension ReconcileOutcome {
    /// 結果畫面最上面那一句。
    var headline: String { isFirst ? Words.Reconcile.savedFirst : Words.Reconcile.matched }

    /// 下面補一句：第一次說下次就能對；有補差額說補了哪一筆；本來就對上的不用多說。
    var note: String? {
        if isFirst { return Words.Reconcile.firstNext }
        guard adjustment != nil else { return nil }
        return difference < 0 ? Words.Reconcile.fixedMissing(-difference) : Words.Reconcile.fixedExtra(difference)
    }
}

/// 卡片裡的一行：左邊名稱、右邊數字。字放大到一排放不下時，數字換到下一排。
struct ReconcileLine: View {
    let label: String
    let value: String
    var isStrong = false
    var valueColor: Color = Theme.primaryText
    let id: String

    private var textFont: Font { isStrong ? Typo.headline.font : Typo.body.font }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: Gap.item) {
                name
                Spacer(minLength: Gap.item)
                figure
            }
            VStack(alignment: .leading, spacing: Gap.tight) {
                name
                figure
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Words.Reconcile.spoken(label, value))
        .accessibilityIdentifier(id)
    }

    private var name: some View {
        Text(label)
            .font(textFont)
            .foregroundStyle(isStrong ? Theme.primaryText : Theme.secondaryText)
    }

    private var figure: some View {
        Text(value)
            .font(textFont.monospacedDigit())
            .foregroundStyle(valueColor)
    }
}

/// 有差額時的那張卡：可能是忘了記，補一筆就對上；想起來是哪一筆，也可以自己補記。
struct ReconcileGapCard: View {
    let check: ReconcileCheck
    let onRemember: () -> Void

    private var isMissing: Bool { check.missing > 0 }

    private var title: String {
        isMissing ? Words.Reconcile.missingTitle(check.missing) : Words.Reconcile.extraTitle(check.extra)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            Text(title)
                .font(Typo.headline.font)
                .foregroundStyle(Theme.primaryText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("reconcileGapTitle")
            Text(isMissing ? Words.Reconcile.missingBody : Words.Reconcile.extraBody)
                .font(Typo.subheadline.font)
                .foregroundStyle(Theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            Button(action: onRemember) {
                Text(Words.Reconcile.remember)
                    .font(Typo.subheadline.font.weight(.semibold))
                    .foregroundStyle(Theme.onAccentSoft)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, Gap.group)
                    .padding(.vertical, Gap.item)
                    .frame(minHeight: Metric.buttonCompact)
                    .background(
                        Theme.accentSoft, in: RoundedRectangle(cornerRadius: Theme.keyRadius, style: .continuous)
                    )
                    // 看起來是 36 高，按得到的範圍補到 44。
                    .frame(minHeight: Metric.touch)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .accessibilityIdentifier("reconcileRemember")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}

/// 最下面那顆主要按鈕的樣子（主色、整排寬）。能不能按由外面的 disabled 決定，顏色會跟著變。
struct ReconcileButtonLabel: View {
    let title: String

    var body: some View {
        Text(title)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, Gap.cardPad)
            .padding(.vertical, Gap.item)
            .frame(maxWidth: .infinity, minHeight: Metric.button)
            .primaryFill()
            .clipShape(RoundedRectangle(cornerRadius: Theme.Part.reconcileButtonRadius, style: .circular))
    }
}

/// 對帳完成後留在視窗裡的結果：對上了（第一次是記下了）、這次的餘額；
/// 水族館開著而且這一週第一次，多一張自選材料（舊的水族館是珍珠）；儲蓄深海打開了，再多一列深度。下面一顆「好」收掉視窗。
struct ReconcileResult: View {
    let outcome: ReconcileOutcome
    let onClose: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: Gap.group) {
                summary
                if outcome.pearls > 0 {
                    PearlGain(pearls: outcome.pearls)
                }
                if outcome.materials > 0 {
                    MuseumGainCard(
                        count: outcome.materials, label: Words.Reconcile.earned, id: "museum-reconcile-gain"
                    )
                }
                if let before = outcome.depthBefore, let after = outcome.depthAfter {
                    DepthChange(before: before, after: after)
                }
            }
            .padding(.horizontal, Gap.screenMargin)
            .padding(.vertical, Gap.group)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { closeButton }
    }

    private var summary: some View {
        VStack(spacing: Gap.group) {
            Text(outcome.headline)
                .font(Typo.title1.font)
                .foregroundStyle(Theme.primaryText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("reconcileResultTitle")
            VStack(spacing: Gap.tight) {
                Text(Words.Reconcile.balance)
                    .font(Typo.footnote.font)
                    .foregroundStyle(Theme.secondaryText)
                Text(Money.format(outcome.balance))
                    .font(Typo.title2.font.monospacedDigit())
                    .foregroundStyle(Theme.accentStrong)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Words.Reconcile.spoken(Words.Reconcile.balance, Money.format(outcome.balance)))
            .accessibilityIdentifier("reconcileResultBalance")
            if let note = outcome.note {
                Text(note)
                    .font(Typo.subheadline.font.monospacedDigit())
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("reconcileResultNote")
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.vertical, Gap.item)
        .card()
    }

    private var closeButton: some View {
        Button(action: onClose) {
            ReconcileButtonLabel(title: Words.ok)
        }
        .buttonStyle(.press)
        .accessibilityIdentifier("reconcileClose")
        .padding(.horizontal, Gap.screenMargin)
        .padding(.vertical, Gap.group)
        .background(Theme.background)
    }
}

/// 這次拿到的珍珠：一張小卡，數字從 0 滾到拿到的顆數（手感「保險箱對上」遊戲層開著那一欄）。
/// 減少動態時不滾，直接出現。月結的結果也用這張，換掉小標和 id。
struct PearlGain: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let pearls: Int
    /// 上面那行小標：哪裡拿到的。
    var label: String = Words.Reconcile.earned
    var id: String = "reconcilePearls"

    /// 畫面上現在寫幾顆。出現之後才換成 pearls，數字就會滾過去。
    @State private var shown = 0

    var body: some View {
        VStack(alignment: .leading, spacing: Gap.tight) {
            Text(label)
                .font(Typo.footnote.font)
                .foregroundStyle(Theme.secondaryText)
            HStack(alignment: .firstTextBaseline, spacing: Gap.item) {
                Text(Words.Aquarium.pearls)
                    .font(Typo.title3.font)
                    .foregroundStyle(Theme.primaryText)
                // 減少動態時不給 value：AmountText 就不滾、不淡入，一出現就是最後的數字。
                AmountText(
                    text: Words.Aquarium.gained(reduceMotion ? pearls : shown),
                    value: reduceMotion ? nil : shown,
                    color: Theme.accentStrong,
                    font: Typo.title3.font
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Words.Aquarium.gainedSpoken(Words.Aquarium.pearls, pearls))
        .accessibilityIdentifier(id)
        .onAppear { shown = pearls }
    }
}

/// 這次對帳之後儲蓄深海到哪裡：「38% → 39%」。沒有變就只寫現在的。
struct DepthChange: View {
    let before: Int
    let after: Int

    var body: some View {
        VStack(alignment: .leading, spacing: Gap.tight) {
            Text(Words.Reconcile.depth)
                .font(Typo.footnote.font)
                .foregroundStyle(Theme.secondaryText)
            Text(Words.Reconcile.depthChange(from: before, to: after))
                .font(Typo.title3.font.monospacedDigit())
                .foregroundStyle(Theme.primaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Words.Reconcile.depthSpoken(from: before, to: after))
        .accessibilityIdentifier("reconcileDepth")
    }
}
