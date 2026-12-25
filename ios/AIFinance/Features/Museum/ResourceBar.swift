import FinanceCore
import SwiftUI
import UIKit

// 全 app 同一條資源列：門票、海藻、礁石、珊瑚、貝殼、自選材料，順序固定。館和帳本的最上面都是它。
// 記完一筆、視窗收了，剛拿到的材料從畫面中間飛進對應那一格：時間在 ResourceBar 算，
// 圖示畫在最外層（MuseumDropLayer，掛在 smallFishHost），才不會被帳本的清單蓋到。

struct ResourceBar: View {
    @Environment(LedgerModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let state: MuseumState
    /// 剛收門票：數字等票飛到了才跳。帳本上沒有票在飛，一律 false。
    var isCollecting = false
    /// 門票圖示在館那一頁的位置，門票要飛過去。帳本不用給。
    var onTicketPoint: ((CGPoint) -> Void)?

    /// 已經飛完的那一則提示。沒飛完之前，那幾格的數字先扣著。
    @State private var landed: Toast.ID?
    @State private var bumping: Set<MuseumKind?> = []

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
        let held = kind.map { state.mats[$0] } ?? state.free
        let coming = arriving.reduce(0) { $0 + ($1.kind == kind ? $1.count : 0) }
        let count = max(0, held - coming)
        return HStack(spacing: Gap.tight) {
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
        }
        .frame(minHeight: Metric.buttonCompact)
        .scaleEffect(bumping.contains(kind) ? Motion.museumBumpScale : 1)
        .accessibilityElement(children: .ignore)
        // 讀屏念真的份數，不等動畫。
        .accessibilityLabel(Words.MuseumHall.amount(Words.Museum.material(kind), held))
        .accessibilityIdentifier("museum-mat-\(kind?.rawValue ?? "any")")
    }

    // MARK: 材料飛進來

    /// 畫面測試（資料放記憶體、或帶 -wipeStore）不動，數字直接是新的。
    private static let isStill = AppConfig.current.inMemory || AppConfig.current.wipe

    /// 有拿到材料的那一則提示。
    private var gainToast: Toast.ID? {
        guard let toast = model.toast, !toast.gains.isEmpty else { return nil }
        return toast.id
    }

    /// 還沒飛進來的材料。換分頁會換一條新的資源列，所以也看 MuseumDrop 記的，同一則不飛第二次。
    private var arriving: [MuseumGain] {
        guard !Self.isStill, let toast = model.toast, toast.id != landed, toast.id != MuseumDrop.shared.landed
        else { return [] }
        return toast.gains
    }

    /// 等記一筆的視窗收完才飛。連續記帳時視窗一直開著，提示換成下一則這裡就重來，收掉之後只飛最後那一則；
    /// 提示時間到了就不飛，數字直接是新的。減少動態時不飛，數字淡入淡出換成新的。
    private func dropGains() async {
        let gains = arriving
        guard let id = gainToast, !gains.isEmpty else { return }
        let drop = MuseumDrop.shared
        drop.begin(id, reduceMotion ? [] : gains)
        defer { drop.end(id) }
        repeat {
            guard await pause(Motion.afterSheet) else { return }
        } while MuseumScreens.hasPresented
        if !reduceMotion {
            withAnimation(Motion.museumPop) { drop.phase = .above }
            guard await pause(Motion.museumPopStay) else { return }
            withAnimation(Motion.museumFall) { drop.phase = .landed }
            guard await pause(Motion.museumPopStay) else { return }
        }
        drop.landed = id
        drop.end(id)
        withAnimation(reduceMotion ? Motion.changeReduced : Motion.museumBump) {
            landed = id
            if !reduceMotion { bumping = Set(gains.map(\.kind)) }
        }
        _ = await pause(Motion.museumPopStay / 2)
        withAnimation(Motion.change) { bumping = [] }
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
    /// 剛拿到的材料：先在畫面中間冒出來，再掉進資源列，那一格彈一下。減少動態時不飛，數字淡入淡出。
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

/// 正在飛的材料。資源列管時間、記下每一格在哪；MuseumDropLayer 照著畫。
@MainActor
@Observable
final class MuseumDrop {
    static let shared = MuseumDrop()

    /// 一份材料一個圖示。
    private(set) var pieces: [MuseumKind?] = []
    var phase = MuseumCardDrop.hidden
    /// 每種材料那一格在整個畫面上的位置。
    @ObservationIgnored var targets: [MuseumKind?: CGPoint] = [:]
    /// 已經飛完的那一則提示。
    @ObservationIgnored var landed: Toast.ID?
    @ObservationIgnored private var active: Toast.ID?

    private init() {}

    /// 等著飛、或正在飛。小魚卡等它飛完才出。
    var isBusy: Bool { active != nil }

    func begin(_ id: Toast.ID, _ gains: [MuseumGain]) {
        active = id
        phase = .hidden
        pieces = gains.flatMap { Array(repeating: $0.kind, count: $0.count) }
    }

    /// 換了下一則之後，前一則才收尾的話不動。
    func end(_ id: Toast.ID) {
        guard active == id else { return }
        active = nil
        pieces = []
        phase = .hidden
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
                    MuseumMaterialIcon(kind, size: Theme.Part.hallIcon)
                        .scaleEffect(drop.phase == .landed ? 1 : Motion.museumPopScale)
                        .opacity(drop.phase == .hidden ? 0 : 1)
                        .position(place(index, of: pieces, in: area))
                }
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    /// 先在畫面中間，好幾份就左右排開；再到自己那一格。
    private func place(_ index: Int, of pieces: [MuseumKind?], in area: CGRect) -> CGPoint {
        if drop.phase == .landed, let target = drop.targets[pieces[index]] {
            return CGPoint(x: target.x - area.minX, y: target.y - area.minY)
        }
        let middle = CGFloat(pieces.count - 1) / 2
        return CGPoint(
            x: area.width / 2 + (CGFloat(index) - middle) * Motion.museumPopSpread, y: area.height / 2
        )
    }
}
