import SwiftUI

// 缸內頁的佈景（多米 2026-12-22：缸內頁太空，補造景和泡泡）。
// 每一缸本來就有的：左邊一塊礁石，右邊珊瑚和兩株海草，水裡三串泡泡往上冒。
// 跟花珍珠買的造景（Decor，畫在 TankView 裡）是兩回事，這些不用買、每一缸都有。
// 礁石、珊瑚、海草畫在魚的後面（TankView 裡），不然水淺的時候魚擠在缸底，會被礁石整條擋住點不到；
// 泡泡疊在魚的前面。兩層都點不到。

extension Theme.Part {
    /// 泡泡從缸底冒到水面要幾秒。
    static let insideBubbleRise: TimeInterval = 7
    /// 水至少這麼高才冒泡泡。
    static let insideBubbleMinWater: CGFloat = 48
    /// 泡泡往上時左右晃多遠。
    static let insideBubbleSway: CGFloat = 3
    /// 泡泡快到水面的最後這一段慢慢不見（佔整段路的幾成）。
    static let insideBubbleFade: CGFloat = 0.15
}

/// size 是缸裡水和魚那一塊多大（不含最下面的沙）；waterHeight 是水從這一塊的底往上多高。
/// hasWaterLine：有訂預算才有水位。沒有水位的缸不冒泡泡，佈景照放。
struct TankInsideScenery: View {
    enum Layer {
        /// 礁石、珊瑚、海草。
        case props
        case bubbles
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let layer: Layer
    let size: CGSize
    let waterHeight: CGFloat
    let hasWaterLine: Bool
    /// 外面還會再把這一層放大幾倍，圖先除掉。
    var zoom: CGFloat = 1

    /// 一樣佈景：哪張圖、放大幾倍、中心在缸寬的幾成。isPlant 的（珊瑚、海草）比水高就不放，免得長在水面上。
    private struct Prop {
        let piece: MapPiece
        let scale: CGFloat
        let x: CGFloat
        let isPlant: Bool
    }

    /// 一顆泡泡：在缸寬的幾成、起跑時已經走了整段路的幾成、放大幾倍。
    private struct Bubble {
        let x: CGFloat
        let start: Double
        let scale: CGFloat
    }

    private static let props: [Prop] = [
        Prop(piece: .reef, scale: 2, x: 0.18, isPlant: false),
        Prop(piece: .coral, scale: 3, x: 0.66, isPlant: true),
        Prop(piece: .seaweed, scale: 3, x: 0.84, isPlant: true),
        Prop(piece: .seaweed, scale: 2, x: 0.93, isPlant: true),
    ]

    private static let bubbles: [Bubble] = [
        Bubble(x: 0.30, start: 0.10, scale: 2),
        Bubble(x: 0.32, start: 0.45, scale: 1),
        Bubble(x: 0.29, start: 0.80, scale: 1),
        Bubble(x: 0.56, start: 0.30, scale: 1),
        Bubble(x: 0.55, start: 0.65, scale: 2),
        Bubble(x: 0.80, start: 0.20, scale: 1),
        Bubble(x: 0.82, start: 0.55, scale: 2),
        Bubble(x: 0.79, start: 0.90, scale: 1),
    ]

    /// 畫面測試（資料放記憶體）時不動：停不下來的動畫會讓測試一直等畫面靜止。
    private var moves: Bool { !reduceMotion && !AppConfig.current.inMemory }

    private var hasBubbles: Bool {
        hasWaterLine && waterHeight >= Theme.Part.insideBubbleMinWater && MapPiece.bubble.exists
    }

    var body: some View {
        ZStack {
            if layer == .props {
                ForEach(Self.props.indices, id: \.self) { index in
                    prop(Self.props[index])
                }
            } else if hasBubbles {
                if moves {
                    TimelineView(.periodic(from: .now, by: Motion.pixelTick)) { context in
                        bubbles(at: context.date.timeIntervalSinceReferenceDate)
                    }
                } else {
                    bubbles(at: 0)
                }
            }
        }
        .frame(width: size.width, height: size.height)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func prop(_ item: Prop) -> some View {
        let scale: CGFloat = item.scale / zoom
        let height: CGFloat = item.piece.pixels.height * scale
        if !item.isPlant || !hasWaterLine || height <= waterHeight {
            MapSprite(piece: item.piece, scale: scale)
                .position(x: size.width * item.x, y: size.height - height / 2)
        }
    }

    private func bubbles(at now: TimeInterval) -> some View {
        ZStack {
            ForEach(Self.bubbles.indices, id: \.self) { index in
                bubble(Self.bubbles[index], now: now)
            }
        }
        .frame(width: size.width, height: size.height)
    }

    /// 一顆泡泡這一刻在哪：照時間從缸底走到水面，到了從底下重來。
    private func bubble(_ item: Bubble, now: TimeInterval) -> some View {
        let turn: Double = now / Theme.Part.insideBubbleRise + item.start
        let phase: CGFloat = CGFloat(turn - turn.rounded(.down))
        let side: CGFloat = MapPiece.bubble.pixels.width * item.scale
        let travel: CGFloat = max(0, waterHeight - side)
        let sway: CGFloat = CGFloat(sin(turn * 4 * Double.pi)) * Theme.Part.insideBubbleSway
        let fade: CGFloat = Theme.Part.insideBubbleFade
        let left: CGFloat = 1 - phase
        let opacity: Double = left < fade ? Double(left / fade) : 1
        return MapSprite(piece: .bubble, scale: item.scale)
            .opacity(opacity)
            .position(x: size.width * item.x + sway, y: size.height - side / 2 - travel * phase)
    }
}
