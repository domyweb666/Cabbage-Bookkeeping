import FinanceCore
import SwiftUI

// 記帳這邊拿到材料時看到的東西（草稿 A、H）：
// 記一筆白卡裡「記下就拿 2 份海藻」那一行、分類格右下角的材料、對帳和月結共用的「自選材料 +N」那張卡。

extension Theme.Part {
    /// 記一筆那一行的材料圖示，高度不夠時縮小。
    static let museumEntryIcon: CGFloat = 26
    static let museumEntryIconTight: CGFloat = 20
    /// 分類格右下角的材料：多大、外面留一圈卡片底色、從格子上緣正中間往右下移多少。
    static let museumBadge: CGFloat = 24
    static let museumBadgeRing: CGFloat = 2
    static let museumBadgeOffset = CGSize(width: 21, height: 31)
    /// 對帳、月結拿到的材料，一份一個圖示，一排五個。
    static let museumGainIcon: CGFloat = 48
    static let museumGainColumns = 5
}

extension Motion {
    /// 對帳、月結拿到的材料一個一個掉下來。減少動態時不掉，直接在位置上。
    static func museumGain(_ index: Int) -> Animation {
        .bouncy(duration: 0.45).delay(0.25 + Double(index) * 0.12)
    }
    /// 掉下來之前在多高的地方、多大。
    static let museumGainRise: CGFloat = 24
    static let museumGainScale: CGFloat = 0.3
}

// MARK: - 記一筆

/// 記一筆白卡裡那一行：這一筆記下會拿到什麼。還沒選分類只說幾份。
/// 固定一排、字放大到這裡為止：再高就會吃掉下面的分類和數字鍵盤（跟喊價那一行一樣）。
struct MuseumEntryLine: View {
    let count: Int
    let category: TxCategory?
    /// 高度不夠，擠一點。
    var isTight = false

    private var kind: MuseumKind? { category.flatMap { MuseumKind(category: $0) } }

    private var text: String {
        category == nil ? Words.MuseumHome.entry(count) : Words.MuseumHome.entry(count, kind)
    }

    var body: some View {
        HStack(spacing: Gap.tight) {
            MuseumMaterialIcon(kind, size: isTight ? Theme.Part.museumEntryIconTight : Theme.Part.museumEntryIcon)
            Text(text)
                .font(Typo.subheadline.font.weight(.medium).monospacedDigit())
                .foregroundStyle(Theme.accentStrong)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Gap.cardPad)
        .padding(.vertical, isTight ? 0 : Gap.tight)
        .background(Theme.accentSoft)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
        .accessibilityIdentifier("museum-entry-gain")
    }
}

/// 分類格：讀屏念「飲食，拿海藻」；吃喝、交通、購物、娛樂這四格右下角掛材料。
/// 現在記一筆拿不到材料（今天拿滿了、改一筆、水族館關著）時 shows 是 false，跟以前一樣只念名字。
struct MuseumCategoryBadge: ViewModifier {
    let category: TxCategory
    let shows: Bool

    private var kind: MuseumKind? { shows ? MuseumKind(category: category) : nil }

    /// 只有第一頁那四格掛圖示，每一格都掛會太花。
    private var hasIcon: Bool {
        category.number.map { [1, 2, 3, 6].contains($0) } ?? false
    }

    func body(content: Content) -> some View {
        content
            .accessibilityLabel(kind.map { Words.MuseumHome.categorySpoken(category.name, $0) } ?? category.name)
            .overlay(alignment: .top) {
                if hasIcon, let kind {
                    MuseumMaterialIcon(kind, size: Theme.Part.museumBadge)
                        .background { Circle().fill(Theme.card).padding(-Theme.Part.museumBadgeRing) }
                        .offset(Theme.Part.museumBadgeOffset)
                        .allowsHitTesting(false)
                }
            }
    }
}

// MARK: - 對帳、月結

/// 「自選材料 +5」：對帳和月結的結果共用，小標和 id 由外面給。
struct MuseumGainCard: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let count: Int
    /// 上面那行小標：哪裡拿到的。
    let label: String
    let id: String

    @State private var hasLanded = false

    private let columns = Array(
        repeating: GridItem(.flexible(), spacing: Gap.tight), count: Theme.Part.museumGainColumns
    )

    var body: some View {
        VStack(alignment: .leading, spacing: Gap.group) {
            VStack(alignment: .leading, spacing: Gap.tight) {
                Text(label)
                    .font(Typo.footnote.font)
                    .foregroundStyle(Theme.secondaryText)
                figure
            }
            LazyVGrid(columns: columns, spacing: Gap.item) {
                ForEach(0 ..< count, id: \.self) { index in
                    box(index)
                }
            }
            Text(Words.MuseumHome.freeNote)
                .font(Typo.subheadline.font)
                .foregroundStyle(Theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(Words.MuseumHome.gainSpoken(label, count))。\(Words.MuseumHome.freeNote)")
        .accessibilityIdentifier(id)
        .onAppear { hasLanded = true }
    }

    /// 字放大到一排放不下時，數字換到下一排。
    private var figure: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: Gap.item) {
                name
                Spacer(minLength: Gap.item)
                amount
            }
            VStack(alignment: .leading, spacing: Gap.tight) {
                name
                amount
            }
        }
        .font(Typo.title3.font.monospacedDigit())
    }

    private var name: some View {
        Text(Words.Museum.material(nil)).foregroundStyle(Theme.primaryText)
    }

    private var amount: some View {
        Text(Words.MuseumHome.plus(count)).foregroundStyle(Theme.accentStrong)
    }

    private func box(_ index: Int) -> some View {
        let isThere = hasLanded || reduceMotion
        return MuseumMaterialIcon(nil, size: Theme.Part.museumGainIcon)
            .scaleEffect(isThere ? 1 : Motion.museumGainScale)
            .offset(y: isThere ? 0 : -Motion.museumGainRise)
            .opacity(isThere ? 1 : 0)
            .animation(reduceMotion ? nil : Motion.museumGain(index), value: hasLanded)
    }
}
