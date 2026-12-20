import FinanceCore
import SwiftUI

// 記一筆的手感（docs/handoff/gamified-changes.md「手感」一節，多米 2026-12-20）。
// 這裡是「遊戲層關掉」那一欄：點鈔鍵盤、分類糖果鍵（只有壓扁回彈，不浮起、不換顏色）。
// 水族館開著時，選中的分類另外亮出那一缸的顏色，在 Features/Aquarium/AquariumFeel.swift（StripGlow）。
// 動畫只是過場，不擋點擊；減少動態時只剩畫面上的結果。震動在 Haptics.swift，跟著設定頁的開關。

/// 點鈔鍵盤：正在打的金額一個字一個字排，新按的數字從右邊滑進來，前面的往左讓。
/// 讀屏和畫面測試看到的還是一整個金額（「1,234」），不是一個一個字。
/// 減少動態時不滑，一按就換（由外面的 .animation 給 nil）。
struct TypedAmount: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let amount: Int
    let font: Font

    private var text: String { Money.grouped(amount) }

    /// 新的字從右邊滑進來；拿掉的字（退格、清成下一筆）原地淡掉。型別寫明，免得編譯器在新舊兩種轉場寫法之間選不出來。
    private static let slideIn = AnyTransition.asymmetric(
        insertion: AnyTransition.move(edge: .trailing).combined(with: AnyTransition.opacity),
        removal: AnyTransition.opacity
    )

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            ForEach(Self.glyphs(of: text, isZero: amount == 0)) { glyph in
                Text(glyph.text)
                    .font(font.monospacedDigit())
                    .foregroundStyle(amount == 0 ? Theme.secondaryText : Theme.primaryText)
                    .lineLimit(1)
                    // 字很大、位數又滿的時候放不下，每個字一起縮。
                    .minimumScaleFactor(0.5)
                    .transition(Self.slideIn)
            }
        }
        .animation(reduceMotion ? nil : Motion.keyIn, value: amount)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
        .accessibilityAddTraits(.isStaticText)
    }

    /// 畫面上的一個字。id 不跟著位數變，SwiftUI 才知道哪個字是新來的。
    struct Glyph: Identifiable {
        let id: String
        let text: String
    }

    /// 數字從左邊數第幾個當 id（多按一位，前面的還是同一個，只有最右邊多一個新的）；
    /// 千分位的逗號照右邊還有幾個字當 id（多按一位時同一個逗號留著，只是往左讓）。
    /// 還沒打的「0」另外一個 id：按第一個數字時，那個數字也是滑進來的。
    static func glyphs(of text: String, isZero: Bool) -> [Glyph] {
        if isZero { return [Glyph(id: "zero", text: text)] }
        let characters = Array(text)
        var digits = 0
        var glyphs: [Glyph] = []
        for (offset, character) in characters.enumerated() {
            if character.isNumber {
                glyphs.append(Glyph(id: "digit\(digits)", text: String(character)))
                digits += 1
            } else {
                glyphs.append(Glyph(id: "mark\(characters.count - offset)", text: String(character)))
            }
        }
        return glyphs
    }
}

/// 分類糖果鍵：按下壓扁（矮一點、寬一點），放開彈一點點回來。
/// 減少動態時不壓扁，跟其他按鈕一樣只變淡。選分類的震動照舊在點下去的地方（一次）。
struct CandyPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        CandyBody(configuration: configuration)
    }
}

/// 另外包一層 View 才讀得到環境值。
private struct CandyBody: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let configuration: ButtonStyleConfiguration

    var body: some View {
        let pressed = configuration.isPressed
        let squashed = pressed && !reduceMotion
        configuration.label
            .scaleEffect(x: squashed ? Motion.candyWide : 1, y: squashed ? Motion.candyFlat : 1)
            .opacity(pressed ? Motion.pressOpacity : 1)
            // 按下去要快；放開才用會彈的那一段。
            .animation(pressed || reduceMotion ? Motion.press : Motion.candyBack, value: pressed)
    }
}

extension ButtonStyle where Self == CandyPressStyle {
    static var candy: CandyPressStyle { CandyPressStyle() }
}
