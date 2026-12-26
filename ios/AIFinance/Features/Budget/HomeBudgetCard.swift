import FinanceCore
import SwiftUI

/// 預算用掉多少的一條。超出時整條滿，換成淡橘（多米 2026-12-20 手感「溫和的水位線」：以前是警示紅）。
struct BudgetBar: View {
    /// 用掉的。
    let used: Int
    let budget: Int
    /// 沒超出時的顏色。分析頁的圖都用字的顏色，明細頁那張卡用深藍綠。
    var tint: Color = Theme.primaryText

    private var fraction: Double {
        guard budget > 0 else { return used > 0 ? 1 : 0 }
        return min(1, max(0, Double(used) / Double(budget)))
    }

    var body: some View {
        ProgressView(value: fraction)
            .tint(used > budget ? Theme.overBudget : tint)
            .accessibilityHidden(true)
    }
}

/// 溫和的水位線：超出預算那一下，那條線像水面一樣輕輕斜過去、斜回來，晃兩下停住。
/// progress 每加 1 晃一次；停著的時候（整數）一定是平的。
/// 主畫面的小魚缸也用這個（HomeTanksStrip），缸比較窄，度數另外給。
struct Slosh: GeometryEffect {
    var progress: CGFloat
    /// 最多斜幾度。
    var degrees: Double = Motion.sloshDegrees

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        let phase = Double(progress - progress.rounded(.down))
        // 越晃越小，晃到最後剛好停平。
        let swing = sin(phase * 2 * Double.pi * Motion.sloshSwings) * (1 - phase)
        let angle = CGFloat(degrees * Double.pi / 180 * swing)
        // 繞著線的中心轉。
        let toCenter = CGAffineTransform(translationX: -size.width / 2, y: -size.height / 2)
        let back = CGAffineTransform(translationX: size.width / 2, y: size.height / 2)
        return ProjectionTransform(toCenter.concatenating(CGAffineTransform(rotationAngle: angle)).concatenating(back))
    }
}

/// 明細頁最上面的總額卡，有訂預算時的樣子（多米 2026-12-15）。
/// 以前超出時右邊只寫「預算 20,000」，看不出已經超出一萬八，也找不到去哪改預算。
/// 現在：標籤一排、數字一排（還能花多少，或紅字超出多少），下面一條用掉多少，最下面寫預算是多少和「改預算」。
/// 整張卡點下去都開預算視窗。分成上下兩顆按鈕：上面那顆把整張卡念成一句，下面那顆是看得到的「改預算」。
/// 多米 2026-12-20 手感「溫和的水位線」：超出時不變紅，數字和線轉淡橘；剛超出的那一下線輕輕晃兩下。
/// 那一下的震動在 LedgerModel 記下的地方（取代 success，一個動作只震一次）。減少動態時不晃，只換顏色。
struct HomeBudgetCard: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let expense: Int
    let status: BudgetStatus
    /// 剛記下一筆：數字等記一筆的視窗收掉才滾（AmountText.settlesLate）。
    var settlesLate = false
    /// 剛超出那一下這條線要不要晃。水族館開著、那一筆有對應的缸時改成晃那一缸，這條線只換顏色（HomeTanksStrip）。
    var sloshesLine: () -> Bool = { true }
    let onEdit: () -> Void

    /// 晃過幾次。加 1 就晃一次。
    @State private var sloshes = 0

    var body: some View {
        // 兩顆中間不留空隙，整張卡沒有點了沒反應的地方；間距放在下面那顆裡面。
        VStack(spacing: 0) {
            Button(action: onEdit) {
                figures
            }
            .buttonStyle(.row)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Words.Budget.cardSpoken(expense: expense, status: status))
            .accessibilityHint(Words.Budget.editHint)
            .accessibilityAddTraits(.isButton)
            // 沒訂預算時這個位置也叫 monthTotal，畫面測試不用分有沒有預算。
            .accessibilityIdentifier("monthTotal")

            Button(action: onEdit) {
                footer
            }
            .buttonStyle(.row)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Words.Budget.edit)
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("homeBudgetEdit")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("homeBudgetCard")
        // 從還能花變成超出的那一下才晃；本來就超出的、打開時就超出的不晃。
        .onChange(of: status.isOver) { _, isOver in
            guard isOver, !reduceMotion, sloshesLine() else { return }
            withAnimation(Motion.slosh) { sloshes += 1 }
        }
    }

    /// 標籤一排、數字一排才對得齊。字放大到一排放不下時，改成上下兩塊。
    private var figures: some View {
        ViewThatFits(in: .horizontal) {
            VStack(spacing: Gap.tight) {
                HStack {
                    caption(Words.Ledger.monthTotal)
                    Spacer(minLength: Gap.group)
                    caption(AnalysisText.homeBudgetLabel(status))
                }
                HStack(alignment: .firstTextBaseline) {
                    monthAmount.fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: Gap.group)
                    leftAmount.fixedSize(horizontal: true, vertical: false)
                }
            }
            VStack(alignment: .leading, spacing: Gap.group) {
                VStack(alignment: .leading, spacing: Gap.tight) {
                    caption(Words.Ledger.monthTotal)
                    monthAmount
                }
                VStack(alignment: .leading, spacing: Gap.tight) {
                    caption(AnalysisText.homeBudgetLabel(status))
                    leftAmount
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentShape(Rectangle())
    }

    /// 進度條畫的是記了的加上先留給固定支出的，跟「還能花」扣的一樣。
    private var footer: some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            BudgetBar(used: status.used, budget: status.budget, tint: Theme.accent)
                .modifier(Slosh(progress: CGFloat(sloshes)))
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Gap.item) {
                    budgetText
                    Spacer(minLength: Gap.item)
                    editText
                }
                VStack(alignment: .leading, spacing: Gap.tight) {
                    budgetText
                    editText
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.top, Gap.item)
        .frame(minHeight: Metric.touch)
        .contentShape(Rectangle())
    }

    private func caption(_ text: String) -> some View {
        Text(text)
            .font(Typo.subheadline.font)
            .foregroundStyle(Theme.secondaryText)
    }

    private var monthAmount: some View {
        AmountText(text: Money.format(expense), value: expense, font: Typo.title1.font, settlesLate: settlesLate)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
    }

    /// 還能花用深藍綠；超出用淡橘（以前是警示紅），一眼看得出來。
    private var leftAmount: some View {
        let amount = AnalysisText.homeBudgetAmount(status)
        let color = status.isOver ? Theme.overBudgetText : Theme.accentStrong
        return AmountText(
            text: Money.grouped(amount), value: amount, color: color, font: Typo.title3.font, settlesLate: settlesLate
        )
        .lineLimit(1)
    }

    private var budgetText: some View {
        Text(AnalysisText.homeBudgetTotal(status))
            .font(Typo.footnote.font.monospacedDigit())
            .foregroundStyle(Theme.secondaryText)
            .lineLimit(1)
    }

    private var editText: some View {
        HStack(spacing: Gap.tight) {
            Text(Words.Budget.edit).lineLimit(1)
            Image(systemName: "chevron.right").font(Typo.footnote.font)
        }
        .font(Typo.subheadline.font)
        .foregroundStyle(Theme.accent)
    }
}
