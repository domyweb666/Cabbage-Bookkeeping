import FinanceCore
import SwiftUI

/// 館這一頁的座標空間。門票要飛到上面那一格，用它量位置。
enum MuseumSpace {
    static let page = "museum-page"
}

/// 館最上面兩排：換館、收藏；下面一排是門票和材料。
struct MuseumHUD: View {
    let state: MuseumState
    let hall: Int
    /// 剛收門票：數字等票飛到了才跳。
    let isCollecting: Bool
    let onDex: () -> Void
    let onHall: (Int) -> Void
    let onTicketPoint: (CGPoint) -> Void

    var body: some View {
        VStack(spacing: Gap.item) {
            HStack(spacing: Gap.item) {
                MuseumHallTabs(opened: state.halls, hall: hall, onHall: onHall)
                MuseumRoundButton(
                    symbol: "book.closed.fill", label: Words.MuseumHall.dex, id: "museum-dex", action: onDex
                )
                // 有新拿到還沒看過的成就。原本亮在左上選單那一列。
                .overlay(alignment: .topTrailing) {
                    if AchievementCenter.shared.hasFresh { AchievementDot().allowsHitTesting(false) }
                }
            }
            MuseumPurse(state: state, isCollecting: isCollecting, onTicketPoint: onTicketPoint)
        }
        .padding(.horizontal, Gap.cardPad)
    }
}

// MARK: - 換館

/// 開了的館加上下一個還沒開的。放不下就左右捲。
private struct MuseumHallTabs: View {
    let opened: Int
    let hall: Int
    let onHall: (Int) -> Void

    private var count: Int { min(MuseumParams.standard.halls.count, opened + 1) }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            row
            ScrollViewReader { reader in
                ScrollView(.horizontal, showsIndicators: false) { row }
                    .onChange(of: hall, initial: true) { _, now in reader.scrollTo(now, anchor: .center) }
            }
        }
        .padding(.horizontal, Gap.tight)
        .frame(maxWidth: .infinity, minHeight: Metric.touch)
        .clipShape(.rect(cornerRadius: Metric.touch / 2))
        .modifier(MuseumLifted(fill: Theme.card, shape: .rect(cornerRadius: Metric.touch / 2)))
    }

    private var row: some View {
        HStack(spacing: 0) {
            ForEach(0..<count, id: \.self) { index in
                tab(index).id(index)
            }
        }
    }

    private func tab(_ index: Int) -> some View {
        let isOn = index == hall
        let isLocked = index >= opened
        return Button {
            onHall(index)
        } label: {
            HStack(spacing: Gap.tight) {
                if isLocked { Image(systemName: "lock.fill").font(Typo.caption.font) }
                Text(Words.Museum.hall(index)).lineLimit(1).fixedSize()
            }
            .font(isOn ? Typo.subheadline.font.weight(.semibold) : Typo.subheadline.font)
            .foregroundStyle(isOn ? Theme.onAccent : isLocked ? Theme.secondaryText : Theme.primaryText)
            .padding(.horizontal, Gap.item)
            .frame(maxWidth: .infinity, minHeight: Metric.buttonCompact)
            .background(isOn ? Theme.accentFill : Color.clear, in: .capsule)
            .frame(minWidth: Metric.touch, minHeight: Metric.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityLabel(isLocked ? Words.MuseumHall.lockedHall(index) : Words.Museum.hall(index))
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier("museum-hall-\(index)")
    }
}

// MARK: - 門票和材料

/// 一排放不下（門票上萬、字放大）就分成兩排。
private struct MuseumPurse: View {
    let state: MuseumState
    let isCollecting: Bool
    let onTicketPoint: (CGPoint) -> Void

    /// 四種材料，最後一個 nil 是自選。
    private static let kinds: [MuseumKind?] = MuseumKind.allCases.map { Optional($0) } + [nil]

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 0) {
                tickets
                ForEach(0..<Self.kinds.count, id: \.self) { index in
                    Spacer(minLength: Gap.tight)
                    material(Self.kinds[index])
                }
            }
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: Gap.cardPad) {
                    tickets
                    material(Self.kinds[4])
                }
                HStack(spacing: Gap.cardPad) {
                    ForEach(0..<4, id: \.self) { material(Self.kinds[$0]) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, Gap.tight)
        .frame(minHeight: Metric.touch)
        .modifier(MuseumLifted(fill: Theme.card, shape: .rect(cornerRadius: Metric.touch / 2)))
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private var tickets: some View {
        HStack(spacing: Gap.tight) {
            MuseumTicketIcon(size: Theme.Part.hallIcon)
                .onGeometryChange(for: CGPoint.self) { proxy in
                    let frame = proxy.frame(in: .named(MuseumSpace.page))
                    return CGPoint(x: frame.midX, y: frame.midY)
                } action: { point in
                    onTicketPoint(point)
                }
            MuseumTicketCount(count: state.tickets, isCollecting: isCollecting)
        }
        .frame(minHeight: Metric.buttonCompact)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Words.MuseumHall.amount(Words.MuseumHall.ticket, state.tickets))
        .accessibilityIdentifier("museum-tickets")
    }

    private func material(_ kind: MuseumKind?) -> some View {
        let count = kind.map { state.mats[$0] } ?? state.free
        return HStack(spacing: Gap.tight) {
            MuseumMaterialIcon(kind, size: Theme.Part.hallIcon).opacity(count == 0 ? 0.4 : 1)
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

/// 門票張數。收門票時等票飛到了往上跳，花掉時馬上換；減少動態時直接到位。
private struct MuseumTicketCount: View {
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
