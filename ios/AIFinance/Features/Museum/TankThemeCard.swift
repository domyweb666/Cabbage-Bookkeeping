import SwiftUI

/// 魚缸主題的小卡：一格一個主題，配一張小預覽。沒買的人也看得到夜光，點了出付費頁，買好直接換上。
struct TankThemeCard: View {
    let onClose: () -> Void

    @State private var gate = FullGate()

    var body: some View {
        let choice = TankThemeChoice.shared
        let isUnlocked = FullVersion.shared.isUnlocked
        VStack(alignment: .leading, spacing: Gap.group) {
            HStack(spacing: Gap.group) {
                Text(Words.TankTheme.title)
                    .font(Typo.title3.font)
                    .foregroundStyle(Theme.primaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
                MuseumCloseButton(id: "tank-theme-close", action: onClose)
            }
            HStack(alignment: .top, spacing: Gap.group) {
                ForEach(TankTheme.allCases) { theme in
                    option(theme, isOn: choice.active == theme, isLocked: theme.needsFull && !isUnlocked)
                }
            }
            Text(Words.TankTheme.note)
                .font(Typo.footnote.font)
                .foregroundStyle(Theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.leading, Gap.cardPad)
        .padding(.trailing, Gap.item)
        .padding(.top, Gap.group)
        .padding(.bottom, Gap.cardPad)
        .modifier(MuseumLifted(fill: Theme.card, shape: .rect(cornerRadius: Theme.cardRadius)))
        .fullVersionGate($gate, reason: Words.TankTheme.needsFull)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tank-theme-card")
    }

    private func option(_ theme: TankTheme, isOn: Bool, isLocked: Bool) -> some View {
        Button {
            pick(theme)
        } label: {
            VStack(spacing: Gap.item) {
                TankThemePreview(theme: theme)
                    .frame(height: Theme.Part.tankThemePreview)
                    .clipShape(.rect(cornerRadius: Theme.badgeRadius))
                    .overlay {
                        RoundedRectangle(cornerRadius: Theme.badgeRadius)
                            .strokeBorder(isOn ? Theme.accent : Color.clear, lineWidth: Theme.Part.tankThemeRing)
                    }
                HStack(spacing: Gap.tight) {
                    if isLocked {
                        Image(systemName: "lock.fill")
                            .font(Typo.footnote.font)
                            .foregroundStyle(Theme.secondaryText)
                    }
                    Text(theme.name)
                        .font(Typo.headline.font)
                        .foregroundStyle(isOn ? Theme.accent : Theme.primaryText)
                }
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityLabel(isLocked ? Words.TankTheme.spokenLocked(theme.name) : theme.name)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier("tank-theme-\(theme.rawValue)")
    }

    /// 要完整版的主題走那道鎖：沒買先出付費頁，買好接著換。
    private func pick(_ theme: TankTheme) {
        let change: @MainActor () -> Void = {
            Haptics.selected()
            TankThemeChoice.shared.pick(theme)
        }
        if theme.needsFull {
            gate.run { change() }
        } else {
            change()
        }
    }
}

extension Theme.Part {
    /// 魚缸主題小卡：預覽多高、選到的那一圈多粗。
    static let tankThemePreview: CGFloat = 76
    static let tankThemeRing: CGFloat = 3
}

/// 一個主題的小預覽：一缸水、缸底、兩株水草、一條魚。顏色跟立體的缸用同一組數字。
struct TankThemePreview: View {
    let theme: TankTheme

    /// 預覽上每樣東西的顏色，都是線性的，跟 MuseumSkin 同一種寫法。
    private struct Paint {
        let water: SIMD3<Float>
        let deep: SIMD3<Float>
        let bed: SIMD3<Float>
        let frame: SIMD3<Float>
        let strip: SIMD3<Float>
        let plant: SIMD3<Float>
        let fish: SIMD3<Float>
        /// 自己發光的小點；原本的缸沒有。
        let sparks: [SIMD3<Float>]
    }

    /// 原本：模型檔裡海藻林那一缸的水色、缸底、光條，深色的檯子。
    private static let plain = Paint(
        water: SIMD3(0.0137, 0.3325, 0.314), deep: SIMD3(0.0034, 0.0908, 0.1329),
        bed: SIMD3(0.8388, 0.6308, 0.2542), frame: SIMD3(0.003, 0.0212, 0.0369),
        strip: SIMD3(0.4671, 0.7548, 0.7299), plant: SIMD3(0.105, 0.434, 0.068),
        fish: SIMD3(0.965, 0.195, 0.016), sparks: []
    )

    private static func night(_ skin: MuseumSkin) -> Paint {
        Paint(
            water: skin.water, deep: skin.deep, bed: skin.bed,
            frame: SIMD3(skin.trim.x, skin.trim.y, skin.trim.z),
            strip: SIMD3(skin.strip.x, skin.strip.y, skin.strip.z),
            plant: SIMD3(0.105, 0.434, 0.068) * skin.decorGlow, fish: SIMD3(0.016, 0.42, 0.965),
            sparks: [SIMD3(0.1144, 0.8963, 1), SIMD3(0.5841, 0.2582, 1), SIMD3(0.2051, 1, 0.4793)]
        )
    }

    private static func color(_ tone: SIMD3<Float>) -> Color {
        Color(Color.RGBColorSpace.sRGBLinear, red: Double(tone.x), green: Double(tone.y), blue: Double(tone.z))
    }

    var body: some View {
        let paint = theme.skin.map(Self.night) ?? Self.plain
        Canvas { context, size in
            Self.draw(paint, in: &context, size: size)
        }
        .accessibilityHidden(true)
    }

    private static func draw(_ paint: Paint, in context: inout GraphicsContext, size: CGSize) {
        let w = size.width, h = size.height
        let all = CGRect(origin: .zero, size: size)
        context.fill(
            Path(all),
            with: .linearGradient(
                Gradient(colors: [color(paint.water), color(paint.deep)]),
                startPoint: .zero, endPoint: CGPoint(x: 0, y: h)
            )
        )
        // 缸底、檯子、中間那條光。
        context.fill(Path(CGRect(x: 0, y: h * 0.7, width: w, height: h * 0.14)), with: .color(color(paint.bed)))
        context.fill(Path(CGRect(x: 0, y: h * 0.84, width: w, height: h * 0.16)), with: .color(color(paint.frame)))
        context.fill(Path(CGRect(x: 0, y: h * 0.84, width: w, height: h * 0.04)), with: .color(color(paint.strip)))
        for (index, spark) in paint.sparks.enumerated() {
            for step in 0..<4 {
                let x: CGFloat = w * (0.08 + 0.23 * CGFloat(step) + 0.07 * CGFloat(index))
                let y: CGFloat = h * (0.73 + 0.035 * CGFloat((step + index) % 3))
                let small = CGRect(x: x, y: y, width: h * 0.035, height: h * 0.035)
                context.fill(Path(ellipseIn: small), with: .color(color(spark)))
            }
            let x: CGFloat = w * (0.2 + 0.27 * CGFloat(index))
            let y: CGFloat = h * (0.16 + 0.12 * CGFloat(index % 2))
            let dot = CGRect(x: x, y: y, width: h * 0.06, height: h * 0.06)
            context.fill(Path(ellipseIn: dot), with: .color(color(spark).opacity(0.7)))
        }
        // 兩株水草。
        let stems: [(x: CGFloat, tall: CGFloat)] = [(0.16, 0.42), (0.84, 0.5)]
        let round = CGSize(width: h * 0.04, height: h * 0.04)
        for stem in stems {
            let box = CGRect(x: w * stem.x - h * 0.04, y: h * (0.74 - stem.tall), width: h * 0.08, height: h * stem.tall)
            context.fill(Path(roundedRect: box, cornerSize: round), with: .color(color(paint.plant)))
        }
        // 一條魚：身體和尾巴。
        let fish = CGRect(x: w * 0.4, y: h * 0.34, width: h * 0.42, height: h * 0.26)
        var tail = Path()
        tail.move(to: CGPoint(x: fish.maxX - h * 0.04, y: fish.midY))
        tail.addLine(to: CGPoint(x: fish.maxX + h * 0.14, y: fish.minY))
        tail.addLine(to: CGPoint(x: fish.maxX + h * 0.14, y: fish.maxY))
        tail.closeSubpath()
        context.fill(tail, with: .color(color(paint.fish)))
        context.fill(Path(ellipseIn: fish), with: .color(color(paint.fish)))
    }
}
