import FinanceCore
import SwiftUI

/// 收了一次門票，要演的東西。一缸飛一串，票多的缸飛比較多張，到一張上面的數字加一次。
/// 飛的票、「+N」和數字都從同一個起點 start 算時間，不會越差越多。
struct MuseumBurst: Equatable {
    /// 眼前這一館的一缸。
    struct Tank: Equatable, Identifiable {
        /// 哪個缸位。
        let id: Int
        /// 第幾個開始，從 0 算起。
        let order: Int
        let count: Int
        /// 飛幾張、每一張算幾份，加起來剛好是 count。
        let shares: [Int]

        /// share 是一張票大概算幾份。
        init(id: Int, order: Int, count: Int, share: Double) {
            self.id = id
            self.order = order
            self.count = count
            let wanted = (Double(count) / share).rounded(.up)
            let many = max(1, min(Motion.hallTicketMost, Int(wanted)))
            shares = (0..<many).map { ($0 + 1) * count / many - $0 * count / many }
        }

        /// 這一缸比第一缸晚幾秒。
        var wait: Double { Double(order) * Motion.hallPlusStagger }

        /// 第幾張在第幾秒飛出去。
        func launch(_ index: Int) -> Double {
            Motion.hallTicketWait + wait + Double(index) * Motion.hallTicketGap
        }
    }

    /// 第幾秒，上面的數字加幾張。
    struct Hit: Equatable {
        let at: Double
        let count: Int
    }

    let id: Int
    /// 每個缸位各收幾張。
    let each: [Int]
    /// 對上客人、多賣一倍的招牌缸。
    let star: Int?
    /// 收完手上有幾張。跟現在的張數不一樣就是花掉了，數字不用再等票飛到。
    let balance: Int
    /// 起飛那一刻。
    let start: Date
    /// 有票在飛的缸，照先後排好。
    let tanks: [Tank]
    /// 數字分幾次加，照先後排好，加起來剛好是全部收到的。
    let hits: [Hit]

    /// sites 是眼前這一館的缸位。別的館看不到缸，沒有票在飛，那幾張等最後一張到了再一次加上去。
    init(id: Int, each: [Int], star: Int?, balance: Int, sites: [Int], start: Date = Date()) {
        self.id = id
        self.each = each
        self.star = star
        self.balance = balance
        self.start = start
        let paid = sites.filter { each.indices.contains($0) && each[$0] > 0 }
        // 收得多的時候照最多的那一缸分，那缸飛滿，其他的照比例少幾張，才看得出哪一缸賺得多。
        let best = paid.map { each[$0] }.max() ?? 0
        let share = max(Motion.hallTicketShare, Double(best) / Double(Motion.hallTicketMost))
        let tanks = paid.enumerated().map { order, site in
            Tank(id: site, order: order, count: each[site], share: share)
        }
        var hits: [Hit] = []
        for tank in tanks {
            for (index, share) in tank.shares.enumerated() {
                hits.append(Hit(at: tank.launch(index) + Motion.hallTicketFly, count: share))
            }
        }
        hits.sort { $0.at < $1.at }
        let away = each.reduce(0, +) - tanks.reduce(0) { $0 + $1.count }
        if away > 0 {
            let last = hits.last?.at ?? Motion.hallTicketWait
            hits.append(Hit(at: last + Motion.hallTicketGap, count: away))
        }
        self.tanks = tanks
        self.hits = hits
    }

    /// 演多久。
    var length: Double { max(Motion.hallBurst, (hits.last?.at ?? 0) + Motion.hallBurstRest) }

    /// 起飛到現在幾秒。
    func seconds(at now: Date) -> Double { now.timeIntervalSince(start) }

    /// 到了前面幾次之後，還有幾張沒加進數字。
    func pending(after arrived: Int) -> Int { hits.dropFirst(arrived).reduce(0) { $0 + $1.count } }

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
    let burst: MuseumBurst?
    let isMoving: Bool
    /// 點到立體的館：哪個缸位，nil 是空地。
    let onTap: (Int?) -> Void
    /// 點到標籤。
    let onTag: (Int) -> Void
    /// 點到空地或它的標籤：第幾館。
    var onLot: (Int) -> Void = { _ in }
    /// 點到立體畫面上的設施（售票亭、導覽板、飼料間、繁殖室、表演池、過濾設備）。
    var onFacility: (MuseumFacility) -> Void = { _ in }
    /// 這一週的特展怎麼樣了：今天是特展日，表演池的標籤多寫一句。
    var show = MuseumShowStatus.ifOpen

    @State private var camera = MuseumCamera()
    /// 鏡頭正要滑去哪裡。怎麼滑、手碰到停下來，都在畫布那邊。
    @State private var trip: MuseumCameraTrip?

    var body: some View {
        ZStack {
            MuseumCanvas(
                state: state, camera: $camera, fit: home.zoom, trip: trip, isNight: scheme == .dark,
                isMoving: isMoving, theme: TankThemeChoice.shared.active, onTap: { site in onTap(site) },
                onLot: { hall in onLot(hall) }, onFacility: { facility in onFacility(facility) }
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

    /// 字很大或手機很小時，館只剩窄窄一條，標籤寫全名會疊成一團：
    /// 缸的改寫短的，空地和設施的先不貼，不然會蓋住缸，點缸會開到空地。那兩種從「全部設施」進得去。
    private var isCrowded: Bool { home.zoom < Theme.Part.hallCrowdedZoom }

    private var labels: some View {
        MuseumPinned {
            ForEach(tags) { tag in
                Button {
                    onTag(tag.id)
                } label: {
                    MuseumPill(tag: tag, isShort: isCrowded)
                        .frame(minWidth: Metric.touch, minHeight: Metric.touch)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .accessibilityLabel(tag.spoken)
                .accessibilityIdentifier("museum-site-\(tag.id)")
                .layoutValue(key: MuseumPinnedPoint.self, value: tagPoint(tag.id))
            }
            if let lotTag, let point = MuseumScene.lotPoint(hall: lotTag.hall, state: state) {
                Button {
                    onLot(lotTag.hall)
                } label: {
                    MuseumLotPill(tag: lotTag)
                        .frame(minWidth: Metric.touch, minHeight: Metric.touch)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .accessibilityLabel(lotTag.spoken)
                .accessibilityIdentifier("museum-lot-\(lotTag.hall)")
                .layoutValue(key: MuseumPinnedPoint.self, value: camera.place(point, in: aim.size))
            }
            ForEach(facilityTags) { tag in
                Button {
                    onFacility(tag.facility)
                } label: {
                    MuseumFacilityPill(tag: tag)
                        .frame(minWidth: Metric.touch, minHeight: Metric.touch)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .accessibilityLabel(tag.spoken)
                .accessibilityIdentifier("museum-facility-tag-\(tag.facility.rawValue)")
                .layoutValue(key: MuseumPinnedPoint.self, value: camera.place(tag.point, in: aim.size))
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    /// 眼前這一館空地的標籤。空地還不能用、正在搬缸的時候不貼。
    private var lotTag: MuseumLotTag? {
        guard !isCrowded, !tags.contains(where: { $0.look == .held || $0.look == .aim }) else { return nil }
        return MuseumLotTag.make(hall: aim.hall, state: state)
    }

    /// 眼前這一館設施的標籤。正在搬缸的時候不貼。
    private var facilityTags: [MuseumFacilityTag] {
        guard !isCrowded, !tags.contains(where: { $0.look == .held || $0.look == .aim }) else { return [] }
        return MuseumFacilityTag.all(hall: aim.hall, state: state, show: show)
    }

    private func tagPoint(_ site: Int) -> CGPoint {
        guard spots.indices.contains(site) else { return .zero }
        let spot = spots[site]
        let point: SIMD3<Float> = spot.hasTank
            ? SIMD3(spot.x + spot.w * 0.22, 0, spot.z + spot.d / 2)
            : SIMD3(spot.x, 0.05, spot.z)
        return camera.place(point, in: aim.size)
    }

    // MARK: 收門票

    /// 每一缸上面的「+N」。飛的票要蓋過上面的資源列，畫在 MuseumTicketFlights，這裡只把起點交出去。
    private func flags(_ burst: MuseumBurst) -> some View {
        let tanks = burst.tanks.filter { spots.indices.contains($0.id) }
        let points = Dictionary(uniqueKeysWithValues: tanks.map { ($0.id, flagPoint($0.id)) })
        return TimelineView(.animation) { context in
            let now = burst.seconds(at: context.date)
            MuseumPinned(top: aim.top + Gap.tight) {
                ForEach(tanks) { tank in
                    MuseumPlus(count: tank.count, isStar: burst.star == tank.id, time: now - tank.wait)
                        .layoutValue(
                            key: MuseumPinnedPoint.self,
                            value: MuseumPlus.place(points[tank.id] ?? .zero, time: now - tank.wait)
                        )
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .preference(key: MuseumTakeoffs.self, value: points)
    }

    private func flagPoint(_ site: Int) -> CGPoint {
        let spot = spots[site]
        var point = camera.place(SIMD3(spot.x - spot.w / 2, spot.h + 0.45, spot.z - 0.2), in: aim.size)
        // 靠畫面邊的往內推，票才不會被切掉一半。推多遠的範圍跟標籤一樣。
        if point.x > -MuseumPinned.reach, point.x < aim.size.width + MuseumPinned.reach {
            point.x = max(Theme.Part.hallIcon, min(aim.size.width - Theme.Part.hallIcon, point.x))
        }
        // 「+N」不會跑到資源列後面，票也從同一個地方出去。
        point.y = max(aim.top + Gap.tight, point.y)
        return point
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

/// 一段裡走到哪裡，0 到 1。
private func portion(_ time: Double, of length: Double) -> Double { max(0, min(1, time / length)) }

/// 一開始快、越來越慢。
private func easedOut(_ part: Double) -> Double { 1 - pow(1 - part, 3) }

/// 收門票時每一缸的「+N」在畫面上的位置，票從那裡飛出去。
struct MuseumTakeoffs: PreferenceKey {
    static let defaultValue: [Int: CGPoint] = [:]

    static func reduce(value: inout [Int: CGPoint], nextValue: () -> [Int: CGPoint]) {
        value.merge(nextValue()) { _, new in new }
    }
}

/// 缸上面冒出來的「+12」，往上飄再淡掉。time 是這一缸開始之後幾秒。
private struct MuseumPlus: View {
    let count: Int
    let isStar: Bool
    let time: Double

    var body: some View {
        let shown = easedOut(portion(time, of: Motion.hallPlusIn))
        let gone = portion(time - Motion.hallPlusStay, of: Motion.hallPlusOut)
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
        .scaleEffect(Motion.hallPlusFrom + (1 - Motion.hallPlusFrom) * CGFloat(shown))
        .opacity(shown * (1 - gone * gone))
    }

    /// 那一刻飄到哪裡。
    static func place(_ point: CGPoint, time: Double) -> CGPoint {
        let risen = CGFloat(easedOut(portion(time, of: Motion.hallPlusRise)))
        return CGPoint(x: point.x, y: point.y - Motion.hallPlusLift - Motion.hallPlusFar * risen)
    }
}

/// 飛的門票，蓋在整個館上面，飛到資源列時才看得到。
struct MuseumTicketFlights: View {
    let burst: MuseumBurst
    /// 每一缸的票從哪裡飛出去。
    let takeoffs: [Int: CGPoint]
    /// 上面門票那一格的中心。
    let ticketPoint: CGPoint

    var body: some View {
        TimelineView(.animation) { context in
            let now = burst.seconds(at: context.date)
            ZStack {
                ForEach(burst.tanks) { tank in
                    if let point = takeoffs[tank.id] {
                        MuseumTicketString(tank: tank, from: point, to: ticketPoint, time: now)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// 一缸飛出去的那一串。
private struct MuseumTicketString: View {
    let tank: MuseumBurst.Tank
    let from: CGPoint
    let to: CGPoint
    let time: Double

    /// 第一張飛出去那一刻的起點和終點。之後鏡頭再動，飛到一半的也不會跟著跳。
    @State private var path: MuseumTicketPath?

    private var hasLeft: Bool { time >= tank.launch(0) }

    var body: some View {
        let current = path ?? MuseumTicketPath(from: from, to: to)
        ZStack {
            ForEach(0..<tank.shares.count, id: \.self) { index in
                ticket(index, on: current)
            }
        }
        .onChange(of: hasLeft, initial: true) { _, isAway in
            if isAway, path == nil { path = MuseumTicketPath(from: from, to: to) }
        }
    }

    /// 快飛之前淡進來，到了就不見。
    @ViewBuilder
    private func ticket(_ index: Int, on path: MuseumTicketPath) -> some View {
        let flown = time - tank.launch(index)
        if flown > -Motion.hallTicketIn, flown < Motion.hallTicketFly {
            let part = portion(flown, of: Motion.hallTicketFly)
            // 起步慢、越飛越快。
            let along = CGFloat(0.35 * part + 0.65 * part * part)
            MuseumTicketIcon(size: Theme.Part.hallIcon)
                .scaleEffect(Motion.hallTicketFrom + (Motion.hallTicketTo - Motion.hallTicketFrom) * along)
                .rotationEffect(.degrees(sin(Double(along) * .pi) * Motion.hallTicketTilt))
                .opacity(easedOut(portion(flown + Motion.hallTicketIn, of: Motion.hallTicketIn)))
                .position(path.point(along, index: index))
        }
    }
}

/// 門票飛的弧線：先往旁邊鼓出去，再收進門票那一格。
private struct MuseumTicketPath: Equatable {
    let from: CGPoint
    let to: CGPoint

    /// along 從 0 到 1。同一串裡鼓得不一樣高，才不會疊成一條線。
    func point(_ along: CGFloat, index: Int) -> CGPoint {
        // 從「+N」的下面出去。
        let startY = from.y + Motion.hallTicketDrop
        let bow = Motion.hallTicketBow + CGFloat(index % 3) * Motion.hallTicketBowStep
        let bendX = to.x + (from.x - to.x) * 0.12 - 6
        let bendY = startY + (to.y - startY) * 0.3 - bow * 0.3
        let first = (1 - along) * (1 - along)
        let near = 2 * along * (1 - along)
        let last = along * along
        return CGPoint(
            x: first * from.x + near * bendX + last * to.x,
            y: first * startY + near * bendY + last * to.y
        )
    }
}

// MARK: - 照場景的位置擺標籤

private struct MuseumPinnedPoint: LayoutValueKey {
    static let defaultValue = CGPoint.zero
}

private struct MuseumPinned: Layout {
    private static let margin: CGFloat = 8
    static let reach: CGFloat = 40

    /// 不要高過這條線。
    var top: CGFloat = -.infinity

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for view in subviews {
            var point = view[MuseumPinnedPoint.self]
            let size = view.sizeThatFits(.unspecified)
            let half = size.width / 2 + Self.margin
            if point.x > -Self.reach, point.x < bounds.width + Self.reach {
                point.x = max(half, min(bounds.width - half, point.x))
            }
            point.y = max(top + size.height / 2, point.y)
            view.place(
                at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y), anchor: .center,
                proposal: .unspecified
            )
        }
    }
}
