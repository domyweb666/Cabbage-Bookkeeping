import FinanceCore
import SwiftUI
import UIKit

// 全 app 同一條資源列：門票、海藻、礁石、珊瑚、貝殼、自選材料，順序固定。館和帳本的最上面都是它。
// 下面另外放著剛拿到的材料掉進來要用的動畫零件（原本在帳本的水族館卡片上），還沒接上。

struct ResourceBar: View {
    @Environment(\.dynamicTypeSize) private var typeSize

    let state: MuseumState
    /// 剛收門票：數字等票飛到了才跳。帳本上沒有票在飛，一律 false。
    var isCollecting = false
    /// 門票圖示在館那一頁的位置，門票要飛過去。帳本不用給。
    var onTicketPoint: ((CGPoint) -> Void)?

    /// 四種材料，最後一個 nil 是自選。
    private static let kinds: [MuseumKind?] = MuseumKind.allCases.map { Optional($0) } + [nil]

    /// 字放大到無障礙字級、或門票上萬一排放不下，換成三欄兩排，順序不變。
    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                twoRows
            } else {
                ViewThatFits(in: .horizontal) {
                    oneRow
                    twoRows
                }
            }
        }
        .padding(.horizontal, Gap.group)
        .padding(.vertical, Gap.tight)
        .frame(minHeight: Metric.touch)
        .modifier(MuseumLifted(fill: Theme.card, shape: .rect(cornerRadius: Metric.touch / 2)))
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private var oneRow: some View {
        HStack(spacing: 0) {
            tickets
            ForEach(0..<Self.kinds.count, id: \.self) { index in
                Spacer(minLength: Gap.tight)
                material(Self.kinds[index])
            }
        }
    }

    private var twoRows: some View {
        Grid(alignment: .leading, horizontalSpacing: Gap.item, verticalSpacing: 0) {
            GridRow {
                tickets.frame(maxWidth: .infinity, alignment: .leading)
                material(Self.kinds[0]).frame(maxWidth: .infinity, alignment: .leading)
                material(Self.kinds[1]).frame(maxWidth: .infinity, alignment: .leading)
            }
            GridRow {
                material(Self.kinds[2]).frame(maxWidth: .infinity, alignment: .leading)
                material(Self.kinds[3]).frame(maxWidth: .infinity, alignment: .leading)
                material(Self.kinds[4]).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var tickets: some View {
        HStack(spacing: Gap.tight) {
            MuseumTicketIcon(size: Theme.Part.hallIcon)
                .onGeometryChange(for: CGPoint.self) { proxy in
                    let frame = proxy.frame(in: .named(MuseumSpace.page))
                    return CGPoint(x: frame.midX, y: frame.midY)
                } action: { point in
                    onTicketPoint?(point)
                }
            ResourceTicketCount(count: state.tickets, isCollecting: isCollecting)
        }
        .frame(minHeight: Metric.buttonCompact)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Words.MuseumHall.amount(Words.MuseumHall.ticket, state.tickets))
        .accessibilityIdentifier("museum-tickets")
    }

    private func material(_ kind: MuseumKind?) -> some View {
        let count = kind.map { state.mats[$0] } ?? state.free
        return HStack(spacing: Gap.tight) {
            MuseumMaterialIcon(kind, size: Theme.Part.hallIcon)
                .opacity(count == 0 ? Theme.Part.resourceEmpty : 1)
            Text(Money.grouped(count))
                .font(Typo.headline.font.weight(count == 0 ? .medium : .semibold).monospacedDigit())
                .foregroundStyle(count == 0 ? Theme.secondaryText : Theme.primaryText)
                .lineLimit(1)
                .fixedSize()
        }
        .frame(minHeight: Metric.buttonCompact)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Words.MuseumHall.amount(Words.Museum.material(kind), count))
        .accessibilityIdentifier("museum-mat-\(kind?.rawValue ?? "any")")
    }
}

extension Theme.Part {
    /// 手上沒有的那種材料淡一點。
    static let resourceEmpty: Double = 0.4
}

/// 門票張數。收門票時等票飛到了往上跳，花掉時馬上換；減少動態時直接到位。
private struct ResourceTicketCount: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let count: Int
    let isCollecting: Bool

    var body: some View {
        Text(Money.grouped(count))
            .font(Typo.headline.font.monospacedDigit())
            .foregroundStyle(Theme.primaryText)
            .lineLimit(1)
            .fixedSize()
            .contentTransition(reduceMotion ? .identity : .numericText(value: Double(count)))
            .animation(reduceMotion ? nil : isCollecting ? Motion.hallCount : Motion.change, value: count)
    }
}

// MARK: - 材料掉進來

/// 現在有沒有彈出來的視窗（跟 RootView 開記一筆前看的是同一件事）。
@MainActor
enum MuseumScreens {
    static var hasPresented: Bool {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .contains { $0.rootViewController?.presentedViewController != nil }
    }
}

extension Motion {
    /// 剛拿到的材料：先在畫面中間冒出來，再掉進資源列，那一格彈一下。減少動態時整段不做，數字直接是新的。
    static let museumPop = Animation.snappy(duration: 0.25)
    static let museumFall = Animation.easeIn(duration: 0.35)
    static let museumBump = Animation.easeOut(duration: 0.15)
    static let museumPopStay: Double = 0.4
    static let museumPopScale: CGFloat = 1.4
    /// 好幾份時左右隔多開。
    static let museumPopSpread: CGFloat = 36
    static let museumBumpScale: CGFloat = 1.28
}

/// 剛拿到的材料掉到哪了：還沒冒出來、在畫面中間、進資源列。
enum MuseumCardDrop {
    case hidden, above, landed
}
