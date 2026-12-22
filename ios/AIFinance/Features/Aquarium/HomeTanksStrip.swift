import FinanceCore
import SwiftUI

// 主畫面總額卡下面那一條小魚缸（白菜水族館，多米 2026-12-20）。點整條去水族館頁。
// 每一缸只有水位、幾條小魚、分類名；水淺了、退潮了右上角多一個淡橘小記號。
// 小魚跟水族館用同一套像素圖（多米 2026-12-22）：一類一缸的畫那一類的魚，「這個月」那一缸照各類筆數混著放。
// 這裡不分大小、不畫稀有色，那些進水族館才看得到。
// 平常完全不動（省電），只有記下、刪掉、剛超出那一下才有一段過場（零件在 AquariumFeel.swift）。

extension Theme.Part {
    /// 一個小缸的高。
    static let stripTank: CGFloat = 48
    /// 有魚的時候水至少這麼高，魚才不會露在水外面。
    static let stripWaterMin: CGFloat = 16
    /// 水面那條線。
    static let stripSurface: CGFloat = 1
    static let stripFishWidth: CGFloat = 14
    static let stripFishHeight: CGFloat = 8
    /// 像素小魚：16×16 的圖照原大小畫（一格一點）。
    static let stripPixelFish: CGFloat = 16
    /// 像素小魚排位置時算多高（圖的上下有留白，魚身沒有 16 那麼高）。
    static let stripPixelFishBody: CGFloat = 12
    /// 一個小缸最多畫幾條。再多就看不清楚了，幾筆看水族館頁。
    static let stripFishMax = 5
    /// 水淺了、退潮了的小記號底下那個圓。
    static let stripMark: CGFloat = 20
    /// 字放到無障礙大小時一排放幾缸。
    static let stripLargeColumns = 2
    /// 每條魚待在哪：x 是缸寬的幾成，y 是水深的幾成（0 是缸底、1 是水面）。
    static let stripSpots: [CGPoint] = [
        CGPoint(x: 0.30, y: 0.15), CGPoint(x: 0.66, y: 0.45), CGPoint(x: 0.46, y: 0.85),
        CGPoint(x: 0.18, y: 0.60), CGPoint(x: 0.82, y: 0.10),
    ]
}

struct HomeTanksStrip: View {
    @Environment(LedgerModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize

    let tanks: [TankStatus]
    /// 剛左滑刪掉、紙條還在揉的那幾筆（刪之前的樣子）：各有一條魚游走。
    let leaving: [Txn]
    let action: () -> Void

    /// 平常一排；字放大時一排兩缸，分類名才放得下。
    private var rows: [[TankStatus]] {
        let size = typeSize.isAccessibilitySize ? Theme.Part.stripLargeColumns : max(1, tanks.count)
        return stride(from: 0, to: tanks.count, by: size).map { start in
            Array(tanks[start ..< min(start + size, tanks.count)])
        }
    }

    /// 昨晚有魚來過、還沒看是誰。
    private var hasGuest: Bool { !model.aquarium.guests.isEmpty }

    var body: some View {
        let rows = self.rows
        Button(action: action) {
            VStack(spacing: Gap.group) {
                ForEach(rows.indices, id: \.self) { index in
                    HStack(alignment: .top, spacing: Gap.item) {
                        ForEach(rows[index]) { tank in
                            cell(tank)
                        }
                        // 最後一排只剩一缸時，旁邊空著，缸不要變成兩倍寬。
                        if rows[index].count < rows[0].count {
                            Color.clear.frame(height: Theme.Part.stripTank)
                        }
                    }
                }
                if hasGuest {
                    Text(Words.NightFeed.homeHint)
                        .font(Typo.subheadline.font)
                        .foregroundStyle(Theme.accentStrong)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.row)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Words.HomeTanks.spoken(tanks, hasGuest: hasGuest))
        .accessibilityHint(Words.HomeTanks.hint)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("homeTanks")
    }

    private func cell(_ tank: TankStatus) -> some View {
        VStack(spacing: Gap.tight) {
            StripTank(
                status: tank,
                arriving: arriving(in: tank),
                leaving: leaving.filter { lives($0, in: tank) }.map(\.id),
                stress: StripStress(
                    ledger: model.currentLedgerId, isTankOver: tank.level == .over, isMonthOver: model.home.isOver
                ),
                settlesLate: model.toast?.addedRow != nil,
                wasTouched: { model.stripTouched(in: tanks)?.id == tank.id }
            )
            Text(Words.HomeTanks.name(tank))
                .font(Typo.footnote.font)
                .foregroundStyle(Theme.secondaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
    }

    private func lives(_ item: Txn, in tank: TankStatus) -> Bool {
        model.stripTank(of: item, in: tanks)?.id == tank.id
    }

    /// 剛記下的那一筆住這一缸的話，是哪一筆。
    private func arriving(in tank: TankStatus) -> UUID? {
        guard let row = model.stripNewcomer, lives(row, in: tank) else { return nil }
        return row.id
    }
}

/// 缸該不該晃一下看的三件事。換帳本時數字整個換掉，不算「剛超出」。
private struct StripStress: Equatable {
    let ledger: UUID
    let isTankOver: Bool
    let isMonthOver: Bool
}

/// 一個小缸。
private struct StripTank: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(LedgerModel.self) private var model

    let status: TankStatus
    /// 剛記下、要游進來的那一筆。
    let arriving: UUID?
    /// 剛刪掉、要游走的那幾筆。
    let leaving: [UUID]
    let stress: StripStress
    /// 剛記下一筆：水位和記號等記一筆的視窗收掉才變，跟總額卡的數字一樣。
    let settlesLate: Bool
    /// 剛剛動到的那一筆是不是住這一缸。只有剛超出那一下才問。
    let wasTouched: () -> Bool

    /// 晃過幾次。加 1 就晃一次。
    @State private var rocks = 0

    private var color: Color { status.category.map { Theme.tint($0.tint) } ?? Theme.accent }

    private var fishCount: Int { min(status.fishCount, Theme.Part.stripFishMax) }

    /// 每條魚是哪一張像素圖。空的就是沒有圖，照舊畫色塊。
    private var arts: [String] {
        if let category = status.category {
            guard let art: String = AquariumArtMode.still(of: category) else { return [] }
            return [art]
        }
        var list: [String] = []
        for category in model.monthSchool(limit: Theme.Part.stripFishMax) {
            guard let art: String = AquariumArtMode.still(of: category) else { return [] }
            list.append(art)
        }
        return list
    }

    /// 第幾條魚的圖。
    private func art(_ index: Int, in arts: [String]) -> String? {
        guard !arts.isEmpty else { return nil }
        return arts[max(0, index) % arts.count]
    }

    /// 停在缸裡的。剛記下的那一條另外畫（它要游進來），所以先少畫一條。
    private var restingCount: Int { arriving == nil ? fishCount : max(0, fishCount - 1) }

    private var waterHeight: CGFloat {
        let share = CGFloat(status.waterPercent) / 100
        guard share > 0 || fishCount > 0 else { return 0 }
        return max(Theme.Part.stripWaterMin, Theme.Part.stripTank * share)
    }

    private var settle: Animation? {
        if reduceMotion { return nil }
        return settlesLate ? Motion.changeAfterSheet : Motion.change
    }

    var body: some View {
        glass
            .overlay { fishes }
            .overlay(alignment: .topTrailing) { mark }
            .animation(settle, value: status)
            .modifier(Slosh(progress: CGFloat(rocks), degrees: Motion.swimRockDegrees))
            .onChange(of: stress) { old, new in
                guard !reduceMotion, old.ledger == new.ledger else { return }
                let spilled = new.isTankOver && !old.isTankOver
                let monthTurned = new.isMonthOver && !old.isMonthOver
                guard spilled || (monthTurned && wasTouched()) else { return }
                withAnimation(Motion.slosh) { rocks += 1 }
            }
    }

    private var glass: some View {
        ZStack(alignment: .bottom) {
            Theme.tankAir
            Theme.tankWater
                .overlay(alignment: .top) {
                    Theme.tankSurface.frame(height: Theme.Part.stripSurface)
                }
                .frame(height: waterHeight)
        }
        .frame(height: Theme.Part.stripTank)
        .clipShape(RoundedRectangle(cornerRadius: Theme.badgeRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.badgeRadius, style: .continuous)
                .strokeBorder(Theme.separator, lineWidth: Metric.hairline)
        }
    }

    /// 魚不跟著缸的圓角切：剛記下的那條要從缸底下面游上來，看得到它進來。
    private var fishes: some View {
        let arts: [String] = self.arts
        let isPixel: Bool = !arts.isEmpty
        return GeometryReader { geo in
            ForEach(0 ..< restingCount, id: \.self) { index in
                StripFish(color: color, art: art(index, in: arts))
                    .position(spot(index, width: geo.size.width, isPixel: isPixel))
                    .transition(.identity)
            }
            if let arriving, fishCount > 0 {
                StripFish(color: color, art: art(fishCount - 1, in: arts))
                    .modifier(SwimIn())
                    .position(spot(fishCount - 1, width: geo.size.width, isPixel: isPixel))
                    // 連著記兩筆時，第二條也要重新游一次。
                    .id(arriving)
                    .transition(.identity)
            }
            ForEach(leaving, id: \.self) { _ in
                StripFish(color: color, art: art(fishCount, in: arts))
                    .modifier(SwimAway())
                    .position(spot(fishCount, width: geo.size.width, isPixel: isPixel))
                    .transition(.identity)
            }
        }
    }

    /// 第幾條魚的中心點。超過位置數的都算最後一個位置。
    private func spot(_ index: Int, width: CGFloat, isPixel: Bool) -> CGPoint {
        let spots = Theme.Part.stripSpots
        let place = spots[min(max(0, index), spots.count - 1)]
        let depth = max(waterHeight, Theme.Part.stripWaterMin)
        let height: CGFloat = isPixel ? Theme.Part.stripPixelFishBody : Theme.Part.stripFishHeight
        let room = max(0, depth - height * 1.5)
        return CGPoint(x: width * place.x, y: Theme.Part.stripTank - height * 0.75 - room * place.y)
    }

    /// 水淺了是半滿的水滴，退潮了是空的，不只靠顏色分。
    @ViewBuilder
    private var mark: some View {
        if status.level != .roomy {
            Image(systemName: status.level == .over ? "drop" : "drop.halffull")
                .font(Typo.caption.font.weight(.bold))
                // 圓的大小固定，圖示不跟著字級撐出去。
                .dynamicTypeSize(DynamicTypeSize.large)
                .foregroundStyle(Theme.overBudget)
                .frame(width: Theme.Part.stripMark, height: Theme.Part.stripMark)
                .background(Theme.card, in: Circle())
                .padding(Gap.tight)
                .transition(.opacity)
        }
    }
}

/// 一條小魚，頭朝右。有像素圖就畫那個分類的記帳小魚，沒有就畫色塊。
private struct StripFish: View {
    let color: Color
    let art: String?

    var body: some View {
        if let art {
            Image(art)
                .interpolation(.none)
                .resizable()
                .frame(width: Theme.Part.stripPixelFish, height: Theme.Part.stripPixelFish)
        } else {
            StripFishShape()
                .fill(color)
                .frame(width: Theme.Part.stripFishWidth, height: Theme.Part.stripFishHeight)
        }
    }
}

private struct StripFishShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        // 身體。
        path.addEllipse(in: CGRect(
            x: rect.minX + rect.width * 0.25, y: rect.minY, width: rect.width * 0.75, height: rect.height
        ))
        // 尾巴。
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.1))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.4, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - rect.height * 0.1))
        path.closeSubpath()
        return path
    }
}
