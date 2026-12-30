import FinanceCore
import SwiftUI

/// 館這一頁的座標空間。門票要飛到上面那一格，用它量位置。
enum MuseumSpace {
    static let page = "museum-page"
}

/// 館最上面：資源列；下面一排是幾星、換館和收藏；再下面一條是下一樣設施（MuseumFacilityChip），還不用出現時沒有。
struct MuseumHUD: View {
    let state: MuseumState
    let hall: Int
    /// 剛收的門票：票飛到了數字才加。
    let burst: MuseumBurst?
    /// 現在可以裝一樣開館布置，星等那顆掛小紅點。
    let canInstall: Bool
    let onStars: () -> Void
    let onDex: () -> Void
    let onHall: (Int) -> Void
    /// nil 是「下一樣設施」那一條還不用出現。
    let onFacility: (() -> Void)?
    /// 那一條旁邊的小圓鈕：開整個設施視窗。
    var onAllFacilities: () -> Void = {}
    let onTicketPoint: (CGPoint) -> Void

    var body: some View {
        VStack(spacing: Gap.item) {
            ResourceBar(state: state, burst: burst, onTicketPoint: onTicketPoint)
            HStack(spacing: Gap.item) {
                MuseumStarsButton(stars: MuseumTakeover.stars(state), canInstall: canInstall, action: onStars)
                MuseumHallTabs(opened: state.halls, hall: hall, onHall: onHall)
                MuseumDexButton(action: onDex)
            }
            if let onFacility {
                HStack(spacing: Gap.item) {
                    MuseumFacilityChip(state: state, action: onFacility)
                    // 那一條都做到底了，自己就是開整個設施視窗，不用再多一顆。
                    if MuseumSideHint.current(state) != .done { MuseumAllFacilitiesButton(action: onAllFacilities) }
                }
            }
        }
        .padding(.horizontal, Theme.Part.hallEdge)
    }
}

/// 左上的「3 星」：按下去看開館布置、升下一顆星還差什麼、裝修。
private struct MuseumStarsButton: View {
    let stars: Int
    let canInstall: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(Words.Takeover.starsShort(stars), systemImage: "star.fill")
                .font(Typo.subheadline.font.weight(.semibold).monospacedDigit())
                .foregroundStyle(Theme.accent)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, Gap.cardPad)
                .frame(minHeight: Metric.touch)
                .modifier(MuseumLifted(fill: Theme.card, shape: .capsule))
                .contentShape(Capsule())
        }
        .buttonStyle(.press)
        .overlay(alignment: .topTrailing) {
            if canInstall { AchievementDot().allowsHitTesting(false) }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityLabel(Words.Takeover.starsSpoken(stars, canInstall: canInstall))
        .accessibilityIdentifier("museum-stars")
    }
}

/// 那一條右邊的小圓鈕：整個設施視窗（今天的門票、空地、員工、全館的設施）。
private struct MuseumAllFacilitiesButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "list.bullet")
                .font(Typo.subheadline.font.weight(.semibold))
                .foregroundStyle(Theme.accent)
                .frame(width: Metric.touch, height: Metric.touch)
                .modifier(MuseumLifted(fill: Theme.card, shape: .circle))
                .contentShape(Circle())
        }
        .buttonStyle(.press)
        .accessibilityLabel(Words.Late.all)
        .accessibilityIdentifier("museum-facility-all")
    }
}

/// 右上的「收藏」：圖示加字的膠囊。
private struct MuseumDexButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(Words.MuseumHall.dex, systemImage: "book.closed")
                .font(Typo.subheadline.font.weight(.semibold))
                .foregroundStyle(Theme.accent)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, Gap.cardPad)
                .frame(minHeight: Metric.touch)
                .modifier(MuseumLifted(fill: Theme.card, shape: .capsule))
                .contentShape(Capsule())
        }
        .buttonStyle(.press)
        // 有新拿到還沒看過的成就。
        .overlay(alignment: .topTrailing) {
            if AchievementCenter.shared.hasFresh { AchievementDot().allowsHitTesting(false) }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityLabel(Words.MuseumHall.dex)
        .accessibilityIdentifier("museum-dex")
    }
}

// MARK: - 換館

/// 開了的館加上下一個還沒開的。放不下就左右捲。選到的用深藍綠，金黃留給今天卡的主按鈕。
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
        // 再大就把館擠掉了。
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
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
            .foregroundStyle(isOn ? Theme.card : isLocked ? Theme.secondaryText : Theme.primaryText)
            .padding(.horizontal, Gap.item)
            .frame(maxWidth: .infinity, minHeight: Metric.buttonCompact)
            .background(isOn ? Theme.accent : Color.clear, in: .capsule)
            .frame(minWidth: Metric.touch, minHeight: Metric.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityLabel(isLocked ? Words.MuseumHall.lockedHall(index) : Words.Museum.hall(index))
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier("museum-hall-\(index)")
    }
}
