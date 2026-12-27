import FinanceCore
import SwiftUI
import UIKit

// 全 app 同一條資源列：門票、海藻、礁石、珊瑚、貝殼、自選材料，順序固定。館和帳本的最上面都是它。
// 記完一筆、視窗收了，剛拿到的材料先在畫面中間冒出來，再一個接一個走弧線飛進對應那一格：時間在 ResourceBar 算，
// 圖示畫在最外層（MuseumDropLayer，掛在 smallFishHost），才不會被帳本的清單蓋到。
// 點材料那幾格打開「換材料」（MuseumSwapSheet，2026-12-27）：視窗由這一條自己管，館和帳本都不用接。

struct ResourceBar: View {
    @Environment(LedgerModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let state: MuseumState
    /// 剛收的門票：票飛到了數字才加。帳本上沒有票在飛，不用給。
    var burst: MuseumBurst?
    /// 門票圖示在館那一頁的位置，門票要飛過去。帳本不用給。
    var onTicketPoint: ((CGPoint) -> Void)?

    /// 已經飛完的那一則提示。沒飛完之前，那幾格的數字先扣著。
    @State private var landed: Toast.ID?
    /// 正在飛的那一則，已經有幾個飛到。到一個，那一格的數字就加一份。
    @State private var flying: Toast.ID?
    @State private var arrived = 0
    /// 每一格飛到過幾個。多一個就彈一下。
    @State private var hits: [MuseumKind?: Int] = [:]
    /// 正在收的是哪一次、數字加過幾次、門票那一格彈過幾下。
    @State private var landing: Int?
    @State private var landedHits = 0
    @State private var ticketBumps = 0
    /// 「換材料」的視窗開著。
    @State private var showsSwap = false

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
        // 三欄要放得下五位數的門票，字放大到這裡為止；讀屏念得到完整的份數。
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .task(id: gainToast) { await dropGains() }
        .task(id: burst?.id) { await landTickets() }
        .sheet(isPresented: $showsSwap) {
            MuseumSwapSheet { showsSwap = false }
                .presentationDetents([.fraction(Theme.Part.swapSheetShare), .large])
                .presentationDragIndicator(.visible)
                .presentationBackground(Theme.background)
        }
    }

    /// 館下面升起來的視窗開著時，上面這一條還點得到；一次只開一個視窗，那時候先不開。
    private func openSwap() {
        guard !MuseumScreens.hasPresented else { return }
        Haptics.selected()
        showsSwap = true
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
            ResourceTicketCount(count: state.tickets - pendingTickets, isCollecting: counting != nil)
        }
        .frame(minHeight: Metric.buttonCompact)
        .phaseAnimator([false, true], trigger: ticketBumps) { cell, isUp in
            cell.scaleEffect(isUp ? Motion.hallTicketBump : 1)
        } animation: { isUp in
            isUp ? Motion.museumBump : Motion.change
        }
        // 量在外面、跟圖示同一個位置：那一格彈的時候位置不會跟著動，整頁不用一直重算。
        .background(alignment: .leading) {
            Color.clear
                .frame(width: Theme.Part.hallIcon, height: Theme.Part.hallIcon)
                .onGeometryChange(for: CGPoint.self) { proxy in
                    let frame = proxy.frame(in: .named(MuseumSpace.page))
                    return CGPoint(x: frame.midX, y: frame.midY)
                } action: { point in
                    onTicketPoint?(point)
                }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Words.MuseumHall.amount(Words.MuseumHall.ticket, state.tickets))
        .accessibilityIdentifier("museum-tickets")
    }

    private func material(_ kind: MuseumKind?) -> some View {
        let held = kind.map { state.mats[$0] } ?? state.free
        let coming = arriving.reduce(0) { $0 + ($1 == kind ? 1 : 0) }
        let count = max(0, held - coming)
        // 五格都是同一顆按鈕的樣子：點哪一格都打開換材料。格子之間只隔一點點，點擊範圍往外多算一圈，連成一整條。
        return Button(action: openSwap) {
            HStack(spacing: Gap.tight) {
                MuseumMaterialIcon(kind, size: Theme.Part.hallIcon)
                    .opacity(count == 0 ? Theme.Part.resourceEmpty : 1)
                    .onGeometryChange(for: CGPoint.self) { proxy in
                        let frame = proxy.frame(in: .global)
                        return CGPoint(x: frame.midX, y: frame.midY)
                    } action: { point in
                        MuseumDrop.shared.targets[kind] = point
                    }
                Text(Money.grouped(count))
                    .font(Typo.headline.font.weight(count == 0 ? .medium : .semibold).monospacedDigit())
                    .foregroundStyle(count == 0 ? Theme.secondaryText : Theme.primaryText)
                    .lineLimit(1)
                    .fixedSize()
                    .contentTransition(reduceMotion ? .opacity : .identity)
                // 最後一格（自選材料）後面一個小記號：這一條可以換。
                if kind == nil {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(Typo.caption.font.weight(.semibold))
                        .foregroundStyle(Theme.accent)
                        .accessibilityHidden(true)
                }
            }
            .frame(minHeight: Metric.buttonCompact)
            .contentShape(Rectangle().inset(by: -Gap.tight))
        }
        .buttonStyle(.row)
        .phaseAnimator([false, true], trigger: hits[kind, default: 0]) { cell, isUp in
            cell.scaleEffect(isUp ? Motion.museumBumpScale : 1)
        } animation: { isUp in
            isUp ? Motion.museumBump : Motion.change
        }
        // 讀屏念真的份數，不等動畫。
        .accessibilityLabel(Words.MuseumHall.amount(Words.Museum.material(kind), held))
        .accessibilityHint(Words.MuseumSwap.hint)
        .accessibilityIdentifier("museum-mat-\(kind?.rawValue ?? "any")")
    }

    // MARK: 門票飛進來

    /// 數字還在等票的那一次。票花掉了（張數跟剛收完時不一樣）就不等，直接是真的數字。
    private var counting: MuseumBurst? {
        guard let burst, !reduceMotion, burst.balance == state.tickets else { return nil }
        return burst
    }

    /// 還沒飛到、先不算進數字的張數。
    private var pendingTickets: Int {
        guard let counting else { return 0 }
        return counting.pending(after: landing == counting.id ? landedHits : 0)
    }

    /// 到一張加一次。每一次都從起飛那一刻算還要等多久；等過頭了（退到背景再回來）就一口氣補上。
    private func landTickets() async {
        guard let burst else { return }
        landing = burst.id
        landedHits = 0
        for (index, hit) in burst.hits.enumerated() {
            let left = hit.at - burst.seconds(at: Date())
            if left > 0 { try? await Task.sleep(for: .seconds(left)) }
            guard !Task.isCancelled else { return }
            landedHits = index + 1
            // 飛到一半花掉了，數字早就是真的，不用再彈。這裡的 state 是起飛時的，要看現在的。
            if model.museum.tickets == burst.balance { ticketBumps += 1 }
        }
    }

    // MARK: 材料飛進來

    /// 有拿到材料的那一則提示。
    private var gainToast: Toast.ID? {
        guard let toast = model.toast, !toast.gains.isEmpty else { return nil }
        return toast.id
    }

    /// 還沒飛進來的材料，一份一個。換分頁會換一條新的資源列，所以也看 MuseumDrop 記的，同一則不飛第二次。
    private var arriving: [MuseumKind?] {
        guard !MuseumScreens.isStill, let toast = model.toast, toast.id != landed else { return [] }
        let pieces = MuseumDrop.pieces(toast.gains)
        if toast.id == flying { return Array(pieces.dropFirst(arrived)) }
        return toast.id == MuseumDrop.shared.landed ? [] : pieces
    }

    /// 等記一筆的視窗收完才飛。連續記帳時視窗一直開著，提示換成下一則這裡就重來，收掉之後只飛最後那一則；
    /// 提示時間到了就不飛，數字直接是新的。減少動態時不飛，數字淡入淡出換成新的。
    private func dropGains() async {
        let pieces = arriving
        guard let id = gainToast, !pieces.isEmpty else { return }
        let drop = MuseumDrop.shared
        let turn = drop.begin(reduceMotion ? [] : pieces)
        defer { drop.end(turn) }
        repeat {
            guard await pause(Motion.afterSheet) else { return }
        } while MuseumScreens.hasPresented
        if reduceMotion {
            drop.landed = id
            withAnimation(Motion.changeReduced) { landed = id }
            return
        }
        withAnimation(Motion.museumPop) { drop.isOut = true }
        guard await pause(Motion.museumPopStay) else { return }
        // 飛出去就算飛過了。飛到一半離開這一頁，回來時數字直接是新的，不重飛也不少加。
        drop.landed = id
        flying = id
        arrived = 0
        defer { landed = id }
        await fly(pieces)
    }

    /// 一個接一個飛出去，到一個加一份。中途被取消就停下來，剩下的由 dropGains 收尾。
    private func fly(_ pieces: [MuseumKind?]) async {
        let drop = MuseumDrop.shared
        drop.aim()
        let clock = ContinuousClock()
        let start = clock.now
        for step in MuseumDropPlan(count: pieces.count).steps {
            // 每一步都從起飛那一刻算起，等得久一點也不會越差越多。
            try? await Task.sleep(until: start.advanced(by: .seconds(step.at)), clock: clock)
            guard !Task.isCancelled else { return }
            switch step.beat {
            case .launch:
                withAnimation(Motion.museumFly) { drop.launched += 1 }
            case .arrive(let index):
                drop.arrived = index + 1
                if index == 0 { Haptics.materialLanded() }
                hits[pieces[index], default: 0] += 1
                withAnimation(Motion.museumBump) { arrived = index + 1 }
            }
        }
    }

    /// 等一下。中途被取消（換了一則提示、離開這一頁）回 false。
    private func pause(_ seconds: Double) async -> Bool {
        try? await Task.sleep(for: .seconds(seconds))
        return !Task.isCancelled
    }
}

extension Theme.Part {
    /// 手上沒有的那種材料淡一點。深色卡片上再淡就認不出是哪一種（這個值最低 3.0）。
    static let resourceEmpty: Double = 0.65
    /// 換材料的視窗平常佔畫面多少：四種材料和下面的按鈕一次看得完。
    static let swapSheetShare: CGFloat = 0.75
}

/// 門票張數。收門票時到一張加一次，直接換成新的；花掉時馬上換；減少動態時直接到位。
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
            .contentTransition(reduceMotion || isCollecting ? .identity : .numericText(value: Double(count)))
            .animation(reduceMotion || isCollecting ? nil : Motion.change, value: count)
    }
}

// MARK: - 材料掉進來

@MainActor
enum MuseumScreens {
    /// 畫面測試（資料放記憶體、或帶 -wipeStore）不演過場，直接是結果。
    static let isStill = AppConfig.current.inMemory || AppConfig.current.wipe

    /// 現在有沒有彈出來的視窗（跟 RootView 開記一筆前看的是同一件事）。
    static var hasPresented: Bool {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .contains { $0.rootViewController?.presentedViewController != nil }
    }
}

extension Motion {
    /// 剛拿到的材料：先在畫面中間冒出來，再一個接一個飛進資源列，到一個那一格彈一下。減少動態時不飛，數字淡入淡出。
    static let museumPop = Animation.snappy(duration: 0.25)
    /// 一個從飛出去到飛到要幾秒。MuseumDropPlan 用同一個數字算什麼時候到。
    static let museumFlySeconds: Double = 0.45
    static let museumFly = Animation.easeIn(duration: museumFlySeconds)
    /// 一個比一個晚多久。份數多時縮短，整串在 museumFlyTotal 秒內飛完。
    static let museumFlyGap: Double = 0.08
    static let museumFlyTotal: Double = 1.2
    /// 弧線往外彎多少（飛的距離的倍數）。
    static let museumFlyBend: CGFloat = 0.22
    static let museumBump = Animation.easeOut(duration: 0.15)
    static let museumPopStay: Double = 0.4
    static let museumPopScale: CGFloat = 1.4
    /// 冒出來之前多大。
    static let museumPopFrom: CGFloat = 0.5
    /// 好幾份時左右隔多開。份數多時縮小，整排最寬佔畫面 museumPopWidth。
    static let museumPopSpread: CGFloat = 36
    static let museumPopWidth: CGFloat = 0.7
    static let museumBumpScale: CGFloat = 1.28
}

/// 一串材料什麼時候飛出去、什麼時候到。秒數從第一個飛出去算起，照先後排好。
struct MuseumDropPlan {
    enum Beat: Equatable {
        case launch
        /// 第幾個到了，從 0 開始。
        case arrive(Int)
    }

    struct Step: Equatable {
        let at: Double
        let beat: Beat
    }

    let steps: [Step]

    init(count: Int) {
        let gap = Self.gap(count: count)
        let launches = (0..<count).map { Step(at: Double($0) * gap, beat: .launch) }
        let arrivals = (0..<count).map { Step(at: Double($0) * gap + Motion.museumFlySeconds, beat: .arrive($0)) }
        steps = (launches + arrivals).sorted { $0.at < $1.at }
    }

    /// 一個比一個晚多久。
    static func gap(count: Int) -> Double {
        guard count > 1 else { return 0 }
        return min(Motion.museumFlyGap, (Motion.museumFlyTotal - Motion.museumFlySeconds) / Double(count - 1))
    }
}

/// 正在飛的材料。資源列管時間、記下每一格在哪；MuseumDropLayer 照著畫。
@MainActor
@Observable
final class MuseumDrop {
    static let shared = MuseumDrop()

    /// 一份材料一個圖示。
    private(set) var pieces: [MuseumKind?] = []
    /// 在畫面中間冒出來了。
    var isOut = false
    /// 前面幾個已經飛出去、前面幾個已經飛到。
    var launched = 0
    var arrived = 0
    /// 每種材料那一格在整個畫面上的位置。
    @ObservationIgnored var targets: [MuseumKind?: CGPoint] = [:]
    /// 起飛那一刻的 targets。格子彈的時候位置會動，飛到一半的不能跟著跳。
    @ObservationIgnored private(set) var aims: [MuseumKind?: CGPoint] = [:]
    /// 已經飛過的那一則提示。
    @ObservationIgnored var landed: Toast.ID?
    /// 正在飛第幾趟。換分頁時新舊兩條資源列會為同一則提示各飛一趟，所以不能用提示來認。
    @ObservationIgnored private var active: Int?
    @ObservationIgnored private var turns = 0

    private init() {}

    /// 等著飛、或正在飛。小魚卡等它飛完才出。
    var isBusy: Bool { active != nil }

    /// 一份一個，照拿到的先後。
    static func pieces(_ gains: [MuseumGain]) -> [MuseumKind?] {
        gains.flatMap { Array(repeating: $0.kind, count: $0.count) }
    }

    /// 回傳這是第幾趟，收尾時還給 end。
    func begin(_ pieces: [MuseumKind?]) -> Int {
        turns += 1
        active = turns
        reset()
        self.pieces = pieces
        return turns
    }

    /// 要起飛了，記住每一格現在在哪。
    func aim() { aims = targets }

    /// 換了下一趟之後，前一趟才收尾的話不動。
    func end(_ turn: Int) {
        guard active == turn else { return }
        active = nil
        reset()
    }

    private func reset() {
        pieces = []
        isOut = false
        launched = 0
        arrived = 0
    }
}

/// 飛的那幾個圖示，蓋在整個畫面上。平常什麼都沒有。
struct MuseumDropLayer: View {
    private var drop: MuseumDrop { .shared }

    var body: some View {
        let pieces = drop.pieces
        if !pieces.isEmpty {
            GeometryReader { proxy in
                let area = proxy.frame(in: .global)
                ForEach(Array(pieces.enumerated()), id: \.offset) { index, kind in
                    piece(index, kind, from: start(index, of: pieces.count, in: area.size), in: area)
                }
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    private func piece(_ index: Int, _ kind: MuseumKind?, from start: CGPoint, in area: CGRect) -> some View {
        let isLaunched = index < drop.launched
        let isShown = drop.isOut && index >= drop.arrived
        // 不知道那一格在哪就留在原地，時間到了一樣收掉。
        let end = drop.aims[kind].map { CGPoint(x: $0.x - area.minX, y: $0.y - area.minY) } ?? start
        return MuseumMaterialIcon(kind, size: Theme.Part.hallIcon)
            .scaleEffect(isLaunched ? 1 : drop.isOut ? Motion.museumPopScale : Motion.museumPopFrom)
            .opacity(isShown ? 1 : 0)
            .position(start)
            .modifier(MuseumFlight(progress: isLaunched ? 1 : 0, start: start, end: end))
    }

    /// 在畫面中間，好幾份就左右排開。
    private func start(_ index: Int, of count: Int, in size: CGSize) -> CGPoint {
        let widest = size.width * Motion.museumPopWidth / CGFloat(max(1, count - 1))
        let spread = min(Motion.museumPopSpread, widest)
        let middle = CGFloat(count - 1) / 2
        return CGPoint(x: size.width / 2 + (CGFloat(index) - middle) * spread, y: size.height / 2)
    }
}

/// 從 start 走弧線到 end：往上飛的同時往外彎，左邊的往左、右邊的往右。
private struct MuseumFlight: GeometryEffect {
    var progress: CGFloat
    let start: CGPoint
    let end: CGPoint

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        let far = CGPoint(x: end.x - start.x, y: end.y - start.y)
        let side: CGFloat = far.x < 0 ? -1 : 1
        // 彎的那一點：半路上，再往飛的方向的旁邊推出去。
        let bend = CGPoint(
            x: far.x / 2 - far.y * Motion.museumFlyBend * side,
            y: far.y / 2 + far.x * Motion.museumFlyBend * side
        )
        let near = 2 * (1 - progress) * progress
        let last = progress * progress
        return ProjectionTransform(
            CGAffineTransform(translationX: near * bend.x + last * far.x, y: near * bend.y + last * far.y)
        )
    }
}
