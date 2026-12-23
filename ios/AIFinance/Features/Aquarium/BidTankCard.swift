import FinanceCore
import SwiftUI

// 水族館頁最上面那一缸「這週的缸」（多米 2026-12-23，每週喊價）。照畫面草稿 design/aquarium/bid-ui/index.html。
// 進行中畫水位和影子；守住過的魚住在這裡。下面白牌子寫喊多少、還能花多少，要做事的時候才多一顆鈕。
// 視窗掛在 AquariumView 上，不掛在這裡：揭曉、喊價之後這張卡會變樣子，視窗才不會跟著不見。

extension Theme.Part {
    /// 這週的缸連外框多高：放得下 96 點的藍鯨、缸底的沙、水面上留一點空。
    static let bidTankHeight: CGFloat = 144
}

struct BidTankCard: View {
    @Environment(LedgerModel.self) private var model
    @AppStorage(GameLayer.storageKey) private var aquariumOn = true

    /// 按了鈕，要開哪一種視窗。
    let onOpen: (BidSheetKind) -> Void

    var body: some View {
        if GameLayer.shows(aquariumOn) {
            content(model.bidStage)
        }
    }

    /// 資料不夠，或這週沒喊、缸裡也還沒有魚，只留一行小字，不擺空缸把下面往下推；沒有字可寫就整塊不出現。
    @ViewBuilder
    private func content(_ stage: WeeklyBidStage) -> some View {
        if case .unavailable = stage {
            if let short = model.bidWeeksShort {
                note(Words.Bid.weeksShort(short), id: "bidWeeksShort")
            }
        } else if let detail = Words.Bid.tankDetail(stage) {
            if case .nothing = stage, residents.isEmpty {
                note(detail, id: "bidNextWeek")
            } else {
                tank(stage, detail: detail)
            }
        }
    }

    /// 守住過的魚，住在這週的缸裡。
    private var residents: [String] {
        model.bidCatches.filter { $0.hasMet }.map { $0.id }
    }

    private func note(_ text: String, id: String) -> some View {
        Text(text)
            .font(Typo.footnote.font.monospacedDigit())
            .foregroundStyle(Theme.primaryText)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, Gap.group)
            .padding(.vertical, Gap.tight)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.badgeRadius, style: .continuous))
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier(id)
    }

    // MARK: - 缸和牌子

    /// 缸和字合成一個元素給讀螢幕念，鈕自己一個。白牌子鋪在最外層，字和鈕才在同一塊上。
    private func tank(_ stage: WeeklyBidStage, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: Gap.item) {
                glass(progress(of: stage))
                label(stage, detail: detail)
                    .padding(Gap.item)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Words.Bid.tankSpoken(stage))
            .accessibilityIdentifier("bidTank")
            action(stage)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: Theme.badgeRadius, style: .continuous)
                .fill(Theme.card)
                .padding(.top, Theme.Part.bidTankHeight + Gap.item)
        }
    }

    private func glass(_ now: WeeklyBidProgress?) -> some View {
        BidTankGlass(
            residents: residents,
            shadow: now.map { $0.bid.group.fish($0.bid.level) },
            waterPercent: now?.waterPercent ?? 100
        )
        .padding(Theme.Part.mapTankFrame)
        .background(Theme.mapFrame)
        .frame(height: Theme.Part.bidTankHeight)
    }

    private func label(_ stage: WeeklyBidStage, detail: String) -> some View {
        let isOver: Bool = (progress(of: stage)?.over ?? 0) > 0
        return VStack(alignment: .leading, spacing: Gap.tight) {
            Text(Words.Bid.tankTitle(group(of: stage)))
                .font(Typo.headline.font)
                .foregroundStyle(Theme.primaryText)
            Text(detail)
                .font(Typo.subheadline.font.monospacedDigit())
                .foregroundStyle(isOver ? Theme.overBudgetText : Theme.secondaryText)
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - 鈕

    /// 改喊可做可不做，用次要的樣子。進行中、下週一才能喊的沒有鈕。
    @ViewBuilder
    private func action(_ stage: WeeklyBidStage) -> some View {
        switch stage {
        case .canBid:
            button { ReconcileButtonLabel(title: Words.Bid.openBid) }
        case .canChange:
            button { AquariumSideLabel(title: Words.Bid.openChange) }
        case .waitingReveal:
            button { ReconcileButtonLabel(title: Words.Bid.openReveal) }
        case .nothing, .unavailable, .running:
            EmptyView()
        }
    }

    private func button<Face: View>(@ViewBuilder label: () -> Face) -> some View {
        Button(action: tapped, label: label)
            .buttonStyle(.press)
            .accessibilityIdentifier("bidTankAction")
            .padding(.top, Gap.tight)
            .padding(.horizontal, Gap.item)
            .padding(.bottom, Gap.item)
    }

    /// 過了半夜沒關 app 的話先換日，再照換日後的樣子決定開哪一種。
    private func tapped() {
        model.refreshToday()
        if let kind = model.bidHomeRow?.sheetKind { onOpen(kind) }
    }

    // MARK: - 小工具

    private func progress(of stage: WeeklyBidStage) -> WeeklyBidProgress? {
        switch stage {
        case .running(let now), .canChange(let now, _): return now
        case .nothing, .unavailable, .canBid, .waitingReveal: return nil
        }
    }

    private func group(of stage: WeeklyBidStage) -> WeeklyBidGroup? {
        if case .waitingReveal(let bid) = stage { return bid.group }
        return progress(of: stage)?.bid.group
    }
}

// MARK: - 缸裡

/// 水、沙、住在這裡的魚、這週的影子。外面給高度。
private struct BidTankGlass: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 守住過的魚的代號，照圖鑑的順序。
    let residents: [String]
    /// 這週影子是哪一條。沒在進行是 nil。
    let shadow: String?
    /// 0 到 100。
    let waterPercent: Int

    var body: some View {
        GeometryReader { geo in
            let sand: CGFloat = MapPiece.sand.height()
            let water: CGFloat = depth(in: geo.size.height - sand)
            ZStack(alignment: .bottom) {
                Theme.tankAir
                Theme.tankWater
                    .overlay(alignment: .top) {
                        Theme.tankSurface
                            .frame(height: Theme.Part.tankSurfaceLine)
                    }
                    .frame(height: water + sand)
                    .animation(reduceMotion ? nil : Motion.change, value: waterPercent)
                MapStrip(piece: .sand)
                ForEach(BidLane.all(residents: residents, shadow: shadow, width: geo.size.width)) { lane in
                    swimmer(lane, depth: water, floor: geo.size.height - sand)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .clipped()
    }

    /// 水面上留一點空；花光了也留一灘。
    private func depth(in height: CGFloat) -> CGFloat {
        let full: CGFloat = max(0, height - Gap.item)
        return min(full, max(Theme.Part.tankEbb, full * CGFloat(waterPercent) / 100))
    }

    /// 水夠深就高高低低，水淺了都貼著缸底。
    private func swimmer(_ lane: BidLane, depth: CGFloat, floor: CGFloat) -> some View {
        let lift: CGFloat = max(0, depth - lane.side) * lane.lift
        return BidFishArt(
            id: lane.fish, shade: lane.isShadow ? Theme.fishShadow : nil, move: .swim(reach: lane.reach)
        )
        // 單數條左右反過來，才不會整缸朝同一邊游。
        .scaleEffect(x: lane.isFlipped ? -1 : 1)
        .position(x: lane.x, y: floor - lane.side / 2 - lift)
    }
}

/// 缸裡一條魚的位子。每條魚左右各佔一段，游的範圍都在自己那一段裡，大小差再多也不會疊在一起。
private struct BidLane: Identifiable {
    let id: String
    let fish: String
    let isShadow: Bool
    let isFlipped: Bool
    let side: CGFloat
    /// 往兩邊各游多遠。
    let reach: CGFloat
    /// 中心離缸左邊多遠。
    let x: CGFloat
    /// 水夠深時浮多高：0 貼著缸底，1 到水面。
    let lift: CGFloat

    /// 住在這裡的魚往兩邊各游這麼遠。
    private static let calmReach: CGFloat = 8
    private static let lifts: [CGFloat] = [0.2, 0.8, 0.4, 1, 0.1]

    /// 先留影子的位子，再從大的開始放（大的是喊低價換來的），放不下就換小一點的，還是放不下的這次不出場。
    /// 剩下的空位：有影子就都給影子游，沒有就平均分在魚的兩邊。
    static func all(residents: [String], shadow: String?, width: CGFloat) -> [BidLane] {
        var room: CGFloat = width
        if let shadow { room -= BidFishArt.side(shadow) + Motion.bidSwimReach * 2 }
        var chosen: Set<String> = []
        for id in bigFirst(residents) {
            let need: CGFloat = BidFishArt.side(id) + calmReach * 2
            guard need <= room else { continue }
            chosen.insert(id)
            room -= need
        }
        var line: [(fish: String, isShadow: Bool)] = residents.filter { chosen.contains($0) }.map { ($0, false) }
        if let shadow { line.insert((shadow, true), at: line.count / 2) }

        let spare: CGFloat = max(0, room)
        let margin: CGFloat = shadow == nil && !line.isEmpty ? spare / CGFloat(line.count) / 2 : 0
        var lanes: [BidLane] = []
        var edge: CGFloat = 0
        for (index, item) in line.enumerated() {
            let side: CGFloat = BidFishArt.side(item.fish)
            let reach: CGFloat = item.isShadow ? Motion.bidSwimReach + spare / 2 : calmReach
            let half: CGFloat = margin + reach + side / 2
            lanes.append(BidLane(
                id: item.isShadow ? "shadow" : item.fish, fish: item.fish, isShadow: item.isShadow,
                isFlipped: index % 2 == 1, side: side, reach: reach, x: edge + half, lift: lifts[index % lifts.count]
            ))
            edge += half * 2
        }
        return lanes
    }

    /// 大的排前面，一樣大的照圖鑑的順序。
    private static func bigFirst(_ ids: [String]) -> [String] {
        ids.sorted { (left: String, right: String) -> Bool in
            let sides: (CGFloat, CGFloat) = (BidFishArt.side(left), BidFishArt.side(right))
            return sides.0 == sides.1 ? left < right : sides.0 > sides.1
        }
    }
}
