import FinanceCore
import SwiftUI

// 館、蓋缸、缸內共用的小零件：浮起來的底、小標、按鈕的樣子、會換行的一排、字放大改成直的一列。

extension Theme {
    /// 館外面的海。畫不出立體畫面時也用這個底。
    static let hallSea = Color(domyLight: 0x1C7583, domyDark: 0x061B24)
    /// 看魚時四周的暗。
    static let hallRoom = Color(domyLight: 0x0F3D49, domyDark: 0x0A2A34)
    /// 浮在館上面那幾塊的影子。
    static let hallShadow = Color(domyLight: 0x0A2F3A, domyDark: 0x000000)
}

extension Theme.Part {
    /// 館下面那張卡離畫面邊、圓角。
    static let hallEdge: CGFloat = 12
    static let hallDockRadius: CGFloat = 32
    /// 下面的卡片最高佔畫面多少，字很大時超過的用捲的。
    static let hallDockShare: CGFloat = 0.55
    /// 一單位不到幾點就算擠，缸位標籤改寫短的。
    static let hallCrowdedZoom: Float = 13
    /// 字放到無障礙大小時多給一點，主按鈕上面還看得到一兩列。
    static let hallDockShareLarge: CGFloat = 0.64
    /// 蓋缸、缸內的視窗平常佔畫面多少，上面留著看那一缸。
    static let hallSheetShare: CGFloat = 0.58
    static let hallIcon: CGFloat = 26
    static let hallTicketSmall: CGFloat = 20
    /// 清單左邊的圖。
    static let hallFish: CGFloat = 48
    static let hallTank: CGFloat = 56
    static let hallTankRadius: CGFloat = 14
    static let hallTagRadius: CGFloat = 10
    /// 缸有幾格的那排小條。
    static let hallCellWidth: CGFloat = 16
    static let hallCellHeight: CGFloat = 8
    static let hallBar: CGFloat = 8
}

extension Motion {
    /// 鏡頭滑到別的地方要幾秒，一格隔多久。減少動態時直接到。
    static let hallGlide: Double = 0.45
    /// 收門票：+N 冒出來、往上飄、淡掉，一缸晚一點點。都是秒數，從起飛那一刻算。減少動態時不演，數字直接到位。
    static let hallPlusIn: Double = 0.25
    static let hallPlusRise: Double = 1.1
    static let hallPlusStay: Double = 0.75
    static let hallPlusOut: Double = 0.35
    static let hallPlusStagger: Double = 0.09
    /// 冒出來之前多大、離缸多高、再往上飄多遠。
    static let hallPlusFrom: CGFloat = 0.6
    static let hallPlusLift: CGFloat = 12
    static let hallPlusFar: CGFloat = 40
    /// 一張票至少算幾份、一缸最多飛幾張。
    static let hallTicketShare: Double = 5.2
    static let hallTicketMost = 5
    /// 第一張等多久才飛、同一缸一張比一張晚多久、飛多久、飛之前多早淡進來。
    static let hallTicketWait: Double = 0.2
    static let hallTicketGap: Double = 0.08
    static let hallTicketFly: Double = 0.62
    static let hallTicketIn: Double = 0.14
    /// 飛的時候從多大變多小、最多歪幾度。
    static let hallTicketFrom: CGFloat = 1.2
    static let hallTicketTo: CGFloat = 0.8
    static let hallTicketTilt: Double = 14
    /// 從「+N」往下多少出去、弧線往外鼓多少、同一串裡差多少。
    static let hallTicketDrop: CGFloat = 16
    static let hallTicketBow: CGFloat = 58
    static let hallTicketBowStep: CGFloat = 12
    /// 到一張，門票那一格彈多大。
    static let hallTicketBump: CGFloat = 1.16
    /// 這一整段多久收掉。最後一張比較晚到的話，等它彈完。
    static let hallBurst: Double = 1.6
    static let hallBurstRest: Double = 0.15
    /// 上面跳出來的一句話留多久。
    static let hallNote: Duration = .milliseconds(2200)
    /// 換日後員工做了什麼那一句比較長，留久一點。畫面測試（isStill）再久一點，才拍得到。
    static let hallNoteLong: Duration = .milliseconds(4000)
    static let hallNoteStill: Duration = .milliseconds(9000)
    /// 開新館時暗一下再亮。
    static let hallVeilIn = Animation.easeIn(duration: 0.2)
    static let hallVeilStay: Duration = .milliseconds(700)
    static let hallVeilOut = Animation.easeOut(duration: 0.6)
    /// 看魚：幾秒沒碰，按鈕淡掉只剩魚。點著一條魚時留久一點。
    static let hallIdle: Duration = .milliseconds(4500)
    static let hallIdleFish: Duration = .seconds(8)
    static let hallIdleOut = Animation.easeInOut(duration: 1.2)
}

/// 浮在館上面的一塊：底色、影子，晚上多一圈細框。
/// 影子只給底色；掛在整塊外面，裡面的字和小按鈕也會各長一圈影子。
struct MuseumLifted<S: InsettableShape>: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    let fill: Color
    let shape: S

    func body(content: Content) -> some View {
        content.background {
            shape.fill(fill)
                .shadow(color: Theme.hallShadow.opacity(scheme == .dark ? 0.4 : 0.25), radius: 5, y: 2)
                .overlay {
                    if scheme == .dark {
                        shape.strokeBorder(Color.white.opacity(0.1), lineWidth: Metric.hairline)
                    }
                }
        }
    }
}

/// 「招牌對了」「人氣 −20%」這種小標。
struct MuseumTag: View {
    enum Tone {
        case good, warn, plain
    }

    let text: String
    let tone: Tone

    init(_ text: String, _ tone: Tone) {
        self.text = text
        self.tone = tone
    }

    var body: some View {
        Text(text)
            .font(Typo.footnote.font.weight(.semibold).monospacedDigit())
            .foregroundStyle(ink)
            .padding(.horizontal, Gap.item)
            .padding(.vertical, 2)
            .background(fill, in: .rect(cornerRadius: Theme.Part.hallTagRadius))
    }

    private var ink: Color {
        switch tone {
        case .good: Theme.income
        case .warn: Theme.crowdText
        case .plain: Theme.primaryText
        }
    }

    private var fill: Color {
        switch tone {
        case .good: Theme.tintSoft(.income)
        case .warn: Theme.crowdSoft
        case .plain: Theme.disabled
        }
    }
}

/// 整寬的主要按鈕。isSoft 是淡的那種（今天記過了，再記一筆）。symbol 是前面的 SF Symbol。
struct MuseumMainLabel: View {
    @Environment(\.isEnabled) private var isEnabled
    let title: String
    var isSoft = false
    var symbol: String?

    var body: some View {
        HStack(spacing: Gap.item) {
            if let symbol { Image(systemName: symbol).accessibilityHidden(true) }
            // 字大時換行，不要縮成「…」。
            Text(title).fixedSize(horizontal: false, vertical: true)
        }
        .font(Typo.headline.font.monospacedDigit())
        .multilineTextAlignment(.center)
        .foregroundStyle(ink)
        .padding(.horizontal, Gap.cardPad)
        .padding(.vertical, Gap.item)
        .frame(maxWidth: .infinity, minHeight: Metric.button)
        .background(fill, in: .rect(cornerRadius: Metric.button / 2, style: .continuous))
    }

    private var ink: Color {
        guard isEnabled else { return Theme.secondaryText }
        return isSoft ? Theme.onAccentSoft : Theme.onAccent
    }

    private var fill: Color {
        guard isEnabled else { return Theme.disabled }
        return isSoft ? Theme.accentSoft : Theme.accentFill
    }
}

/// 淡底的小按鈕。symbol 是 SF Symbol，isPrice 前面放門票圖示。
struct MuseumSoftLabel: View {
    @Environment(\.isEnabled) private var isEnabled
    let title: String
    var symbol: String?
    var isPrice = false
    var fills = false

    var body: some View {
        HStack(spacing: Gap.tight) {
            if let symbol { Image(systemName: symbol) }
            if isPrice { MuseumTicketIcon(size: Theme.Part.hallTicketSmall).opacity(isEnabled ? 1 : 0.5) }
            Text(title)
                .monospacedDigit()
                .fixedSize(horizontal: !fills, vertical: false)
        }
        .font(Typo.subheadline.font.weight(.semibold))
        .foregroundStyle(isEnabled ? Theme.onAccentSoft : Theme.secondaryText)
        .padding(.horizontal, 14)
        .padding(.vertical, Gap.tight)
        .frame(minWidth: 72, maxWidth: fills ? .infinity : nil, minHeight: Metric.touch)
        .background(
            isEnabled ? Theme.accentSoft : Theme.disabled, in: .rect(cornerRadius: Metric.touch / 2, style: .continuous)
        )
    }
}

/// 左邊內容、右邊按鈕。字放到很大時按鈕掉到下面。
struct MuseumSplit<Leading: View, Trailing: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @ViewBuilder let leading: Leading
    @ViewBuilder let trailing: Trailing

    var body: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Gap.item) {
                leading
                trailing
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack(spacing: Gap.group) {
                leading.frame(maxWidth: .infinity, alignment: .leading)
                trailing
            }
        }
    }
}

/// 一排放不下就換行。
struct MuseumFlow: Layout {
    var spacing: CGFloat = Gap.item

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(subviews, width: proposal.width ?? .infinity).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let spots = arrange(subviews, width: bounds.width).spots
        for (view, spot) in zip(subviews, spots) {
            view.place(
                at: CGPoint(x: bounds.minX + spot.minX, y: bounds.minY + spot.minY), anchor: .topLeading,
                proposal: ProposedViewSize(spot.size)
            )
        }
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> (size: CGSize, spots: [CGRect]) {
        var spots: [CGRect] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var line: CGFloat = 0
        var widest: CGFloat = 0
        for view in subviews {
            var size = view.sizeThatFits(.unspecified)
            // 自己就比一排寬的，讓它在裡面折行。
            if size.width > width { size = view.sizeThatFits(ProposedViewSize(width: width, height: nil)) }
            if x > 0, x + size.width > width {
                x = 0
                y += line + spacing
                line = 0
            }
            spots.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            x += size.width + spacing
            line = max(line, size.height)
            widest = max(widest, x - spacing)
        }
        return (CGSize(width: widest, height: y + line), spots)
    }
}

/// 視窗上面：標題、一行小字、關閉。
struct MuseumSheetHead: View {
    let title: String
    var note: String?
    /// 關閉鈕的 accessibilityIdentifier。
    let closeID: String
    let onClose: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: Gap.group) {
            VStack(alignment: .leading, spacing: Gap.tight) {
                Text(title)
                    .font(Typo.title2.font)
                    .foregroundStyle(Theme.primaryText)
                    .accessibilityAddTraits(.isHeader)
                if let note {
                    Text(note)
                        .font(Typo.subheadline.font.monospacedDigit())
                        .foregroundStyle(Theme.secondaryText)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            MuseumCloseButton(id: closeID, action: onClose)
        }
        .padding(.leading, Gap.screenMargin)
        .padding(.trailing, Gap.group)
        .padding(.top, Gap.screenMargin)
        .padding(.bottom, Gap.item)
    }
}

struct MuseumCloseButton: View {
    let id: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Theme.secondaryText)
                .frame(width: 30, height: 30)
                .background(Theme.disabled, in: .circle)
                .frame(width: Metric.touch, height: Metric.touch)
                .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityLabel(Words.close)
        .accessibilityIdentifier(id)
    }
}

/// 浮在館上面的圓按鈕。
struct MuseumRoundButton: View {
    let symbol: String
    let label: String
    let id: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Theme.primaryText)
                .frame(width: Metric.touch, height: Metric.touch)
                .modifier(MuseumLifted(fill: Theme.card, shape: Circle()))
                .contentShape(Circle())
        }
        .buttonStyle(.press)
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }
}
