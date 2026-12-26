import FinanceCore
import SwiftUI

/// 收了一次門票，要演的東西。
struct MuseumBurst: Equatable {
    let id: Int
    /// 每個缸位各收幾張。
    let each: [Int]
    /// 對上客人、多賣一倍的招牌缸。
    let star: Int?

    /// 別的館各收幾張。
    func others(than hall: Int) -> [(hall: Int, count: Int)] {
        let size = MuseumParams.standard.sitesPerHall
        return stride(from: 0, to: each.count, by: size).compactMap { start in
            let count = each[start..<min(start + size, each.count)].reduce(0, +)
            let index = start / size
            return index == hall || count == 0 ? nil : (hall: index, count: count)
        }
    }
}

/// 鏡頭要看哪裡：整個館，或正在看的那一缸。
struct MuseumAim: Equatable {
    let size: CGSize
    /// 上面兩排、下面卡片（或視窗）各蓋掉多高。
    let top: CGFloat
    let bottom: CGFloat
    let hall: Int
    /// 視窗開著時正在看的缸位。
    let site: Int?
    /// 正要走進看魚頁：往那一缸推得比視窗開著時更近。
    let isEntering: Bool
    /// 上面和下面的高度都量到了。
    let isReady: Bool
}

/// 立體的館和貼在上面的標籤。鏡頭留在這一層，拖的時候只重畫這裡，上下的卡片不用跟著算。
struct MuseumStage: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme

    let state: MuseumState
    let spots: [MuseumSpot]
    let aim: MuseumAim
    let tags: [MuseumSiteTag]
    let links: [MuseumLinkTag]
    let burst: MuseumBurst?
    /// 上面門票那一格的中心。
    let ticketPoint: CGPoint
    let isMoving: Bool
    /// 點到立體的館：哪個缸位，nil 是空地。
    let onTap: (Int?) -> Void
    /// 點到標籤。
    let onTag: (Int) -> Void

    @State private var camera = MuseumCamera()
    /// 鏡頭正要滑去哪裡。怎麼滑、手碰到停下來，都在畫布那邊。
    @State private var trip: MuseumCameraTrip?

    var body: some View {
        ZStack {
            MuseumCanvas(
                state: state, camera: $camera, fit: home.zoom, trip: trip, isNight: scheme == .dark,
                isMoving: isMoving, theme: TankThemeChoice.shared.active, onTap: { site in onTap(site) }
            )
            .accessibilityHidden(true)
            labels
                .opacity(showsLabels ? 1 : 0)
                .allowsHitTesting(showsLabels)
                .accessibilityHidden(aim.site != nil)
            if let burst, !reduceMotion {
                flags(burst).id(burst.id)
            }
        }
        .onChange(of: aim, initial: true) { old, now in follow(from: old, to: now) }
    }

    private var showsLabels: Bool { aim.site == nil && (burst == nil || reduceMotion) }

    // MARK: 鏡頭

    private var home: MuseumCamera {
        MuseumCamera.home(hall: aim.hall, size: aim.size, top: aim.top, bottom: aim.bottom)
    }

    private var goal: MuseumCamera {
        guard let site = aim.site, spots.indices.contains(site) else { return home }
        return .near(spots[site], size: aim.size, top: aim.top, cover: aim.bottom, isEntering: aim.isEntering)
    }

    /// 剛打開、大小還沒量好時直接到位；之後從現在的位置滑過去。
    private func follow(from old: MuseumAim, to now: MuseumAim) {
        // 減少動態時走進看魚頁只淡入，鏡頭留在原地，不要先跳一下。
        if reduceMotion, now.isEntering { return }
        guard old.isReady, now.isReady, old != now, !reduceMotion else {
            trip = nil
            camera = goal
            return
        }
        trip = MuseumCameraTrip(goal: goal)
    }

    // MARK: 標籤

    private var labels: some View {
        MuseumPinned {
            ForEach(links) { link in
                MuseumLinkPill(percent: link.percent)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .layoutValue(key: MuseumPinnedPoint.self, value: linkPoint(link.id))
                    .layoutValue(key: MuseumPinnedInside.self, value: false)
            }
            ForEach(tags) { tag in
                Button {
                    onTag(tag.id)
                } label: {
                    MuseumPill(tag: tag)
                        .frame(minWidth: Metric.touch, minHeight: Metric.touch)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .accessibilityLabel(tag.spoken)
                .accessibilityIdentifier("museum-site-\(tag.id)")
                .layoutValue(key: MuseumPinnedPoint.self, value: tagPoint(tag.id))
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func tagPoint(_ site: Int) -> CGPoint {
        guard spots.indices.contains(site) else { return .zero }
        let spot = spots[site]
        let point: SIMD3<Float> = spot.hasTank
            ? SIMD3(spot.x + spot.w * 0.22, 0, spot.z + spot.d / 2)
            : SIMD3(spot.x, 0.05, spot.z)
        return camera.place(point, in: aim.size)
    }

    private func linkPoint(_ site: Int) -> CGPoint {
        guard spots.indices.contains(site + 1) else { return .zero }
        let spot = spots[site]
        let next = spots[site + 1]
        // 第三缸和第四缸中間隔著走道，寫在旁邊的地上；其他的寫在兩缸中間的上面。
        let turns = site % MuseumParams.standard.sitesPerHall == 2
        let point: SIMD3<Float> = turns
            ? SIMD3(spot.x + 1.9, 0.1, (spot.z + next.z) / 2)
            : SIMD3((spot.x + next.x) / 2, 1.95, spot.z)
        return camera.place(point, in: aim.size)
    }

    // MARK: 收門票

    private func flags(_ burst: MuseumBurst) -> some View {
        let sites = MuseumSiteTag.sites(in: aim.hall, state: state).filter {
            burst.each.indices.contains($0) && burst.each[$0] > 0 && spots.indices.contains($0)
        }
        return ZStack {
            ForEach(Array(sites.enumerated()), id: \.element) { order, site in
                let point = flagPoint(site)
                MuseumPlus(count: burst.each[site], isStar: burst.star == site, delay: wait(order))
                    .position(point)
                MuseumFlyingTicket(from: point, to: ticketPoint, delay: wait(order) + Motion.hallFlyWait)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func wait(_ order: Int) -> Double { Double(order) * Motion.hallPlusStagger }

    private func flagPoint(_ site: Int) -> CGPoint {
        let spot = spots[site]
        return camera.place(SIMD3(spot.x - spot.w / 2, spot.h + 0.45, spot.z - 0.2), in: aim.size)
    }
}

private extension MuseumCamera {
    /// 一缸近看：上面兩排和視窗中間那一段，放得下一缸。數字照草稿 world.js 的 focus。
    /// 走進看魚頁時再近一點，那一缸差不多撐滿畫面。
    static func near(
        _ spot: MuseumSpot, size: CGSize, top: CGFloat, cover: CGFloat, isEntering: Bool
    ) -> MuseumCamera {
        let wide: CGFloat = isEntering ? 3.4 : 5.4
        let tall: CGFloat = isEntering ? 3 : 4.7
        let zoom = Float(max(1, min(size.width / wide, (size.height - cover - top) / tall)))
        return MuseumCamera(x: spot.x, z: spot.z, zoom: zoom, lift: Float(cover - top) / 2 / zoom)
    }
}

// MARK: - 收門票的動畫

/// 缸上面冒出來的「+12」，往上飄再淡掉。
private struct MuseumPlus: View {
    let count: Int
    let isStar: Bool
    let delay: Double

    @State private var isIn = false
    @State private var isUp = false
    @State private var isGone = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Gap.tight) {
            Text(Words.MuseumHall.plus(count))
                .font((isStar ? Typo.title1.font : Typo.title2.font).monospacedDigit())
            if isStar { Text(Words.MuseumHall.star).font(Typo.footnote.font.weight(.semibold)) }
        }
        .foregroundStyle(Theme.accent)
        // 底下是花花的館，字外面鋪一圈底色才看得清楚。
        .shadow(color: Theme.card, radius: 2)
        .shadow(color: Theme.card, radius: 3)
        .fixedSize()
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .scaleEffect(isIn ? 1 : 0.6)
        .offset(y: isUp ? -52 : 8)
        .opacity(isIn && !isGone ? 1 : 0)
        .onAppear {
            withAnimation(Motion.hallPlusIn.delay(delay)) { isIn = true }
            withAnimation(Motion.hallPlusRise.delay(delay)) { isUp = true }
            withAnimation(Motion.hallPlusOut.delay(delay + Motion.hallPlusStay)) { isGone = true }
        }
    }
}

/// 一張門票從缸上飛到上面那一格，到了就不見。
private struct MuseumFlyingTicket: View {
    let from: CGPoint
    let to: CGPoint
    let delay: Double

    @State private var isOut = false
    @State private var isThere = false

    var body: some View {
        MuseumTicketIcon(size: Theme.Part.hallIcon)
            .scaleEffect(isThere ? 0.8 : 1.3)
            .opacity(isOut ? 1 : 0)
            .position(isThere ? to : from)
            .onAppear {
                withAnimation(Motion.hallPlusIn.delay(delay / 2)) { isOut = true }
                withAnimation(Motion.hallFly.delay(delay)) {
                    isThere = true
                } completion: {
                    isOut = false
                }
            }
    }
}

// MARK: - 照場景的位置擺標籤

private struct MuseumPinnedPoint: LayoutValueKey {
    static let defaultValue = CGPoint.zero
}

/// 靠近畫面邊時要不要推進來。
private struct MuseumPinnedInside: LayoutValueKey {
    static let defaultValue = true
}

private struct MuseumPinned: Layout {
    private static let margin: CGFloat = 8
    private static let reach: CGFloat = 40

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for view in subviews {
            var point = view[MuseumPinnedPoint.self]
            let half = view.sizeThatFits(.unspecified).width / 2 + Self.margin
            if view[MuseumPinnedInside.self], point.x > -Self.reach, point.x < bounds.width + Self.reach {
                point.x = max(half, min(bounds.width - half, point.x))
            }
            view.place(
                at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y), anchor: .center,
                proposal: .unspecified
            )
        }
    }
}
