import FinanceCore
import SwiftUI

/// 缸內頁（多米 2026-12-22）：從地圖點一座缸、按「進去看」推進來。
/// 示意圖：design/aquarium/tank_inside.png。
/// 上面一條預算、已經花、還能花；下面整面是那一缸的側面：水位、魚、造景、沙底。
/// 缸裡的東西就是地圖上那一缸（同一個 TankView）放大兩倍，所以魚和造景跟地圖上看到的是同一批。
/// 魚游不游由 TankView 管：減少動態、畫面測試時不游。
struct TankInsideView: View {
    @Environment(LedgerModel.self) private var model

    /// 哪一缸（TankStatus.id）。每次重畫都從現在的日常缸裡找，數字是最新的。
    let tankID: String

    var body: some View {
        let tanks: [TankStatus] = model.dailyTanks
        let index: Int? = tanks.firstIndex { $0.id == tankID }
        Group {
            if let index {
                content(tanks[index], index: index, count: tanks.count)
            } else {
                EmptyMessage(title: Words.Aquarium.insideGone, message: Words.Aquarium.insideGoneNote)
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle(title(index.map { tanks[$0] }))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }

    private func title(_ status: TankStatus?) -> String {
        guard let status else { return Words.Aquarium.title }
        return Words.Aquarium.tankName(status)
    }

    private func content(_ status: TankStatus, index: Int, count: Int) -> some View {
        let fish: [Fish] = model.aquarium.swimming(in: .daily)
        let decor: [Decor] = Decor.all.filter { model.aquarium.owns($0) }
        return VStack(spacing: Gap.group) {
            TankInsideFigures(status: status)
            TankInsideGlass(
                status: status,
                residents: AquariumShare.items(fish, tank: index, of: count),
                decor: AquariumShare.items(decor, tank: index, of: count)
            )
        }
        .padding(Gap.screenMargin)
    }
}

/// 最上面那一條：預算、已經花、還能花（超出時寫超出）。字放大到一排放不下時改成一列一項。
private struct TankInsideFigures: View {
    let status: TankStatus

    private var isOver: Bool { status.left < 0 }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: Gap.group) {
                figure(Words.Aquarium.insideBudget, Money.grouped(status.budget), Theme.primaryText)
                figure(Words.Aquarium.insideSpent, Money.grouped(status.spent), Theme.primaryText)
                figure(leftLabel, Words.Aquarium.insideLeftFigure(status), leftColor)
            }
            VStack(alignment: .leading, spacing: Gap.item) {
                figure(Words.Aquarium.insideBudget, Money.grouped(status.budget), Theme.primaryText)
                figure(Words.Aquarium.insideSpent, Money.grouped(status.spent), Theme.primaryText)
                figure(leftLabel, Words.Aquarium.insideLeftFigure(status), leftColor)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Words.Aquarium.tankSpoken(status))
        .accessibilityIdentifier("tankInsideFigures")
    }

    private var leftLabel: String { isOver ? Words.Aquarium.insideOver : Words.Aquarium.insideLeft }

    private var leftColor: Color { isOver ? Theme.overBudgetText : Theme.accentStrong }

    private func figure(_ label: String, _ value: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: Gap.tight) {
            Text(label)
                .font(Typo.footnote.font)
                .foregroundStyle(Theme.secondaryText)
            Text(value)
                .font(Typo.headline.font.monospacedDigit())
                .foregroundStyle(color)
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 整面的缸：粗外框，裡面是放大兩倍的 TankView，最下面一條沙。
/// TankView 自己有圓角，放大之後是 24 點：外框加粗一倍蓋住上面兩個角，沙往上多蓋一點蓋住下面兩個角。
private struct TankInsideGlass: View {
    let status: TankStatus
    let residents: [Fish]
    let decor: [Decor]

    private var zoom: CGFloat { Theme.Part.mapInsideZoom }

    private var frameWidth: CGFloat { Theme.Part.mapTankFrame * zoom }

    /// 沙那一條多高。沒有圖的時候畫一條沙色，一樣高。
    private var sandHeight: CGFloat { MapPiece.sand.pixels.height * Theme.Part.mapScaleLarge }

    var body: some View {
        GeometryReader { geo in
            // 水和魚佔的高：整面扣掉沙，再讓沙往上蓋住一個外框的寬。
            let water: CGFloat = max(0, geo.size.height - sandHeight + frameWidth)
            ZStack(alignment: .bottom) {
                TankView(status: status, residents: residents, decor: decor, animated: true)
                    .frame(width: geo.size.width / zoom, height: water / zoom)
                    .scaleEffect(zoom)
                    .frame(width: geo.size.width, height: water)
                    .frame(maxHeight: .infinity, alignment: .top)
                floor
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .frame(minHeight: Theme.Part.tankTall)
        .background(Theme.mapFrame)
        .overlay {
            Rectangle()
                .strokeBorder(Theme.mapFrame, lineWidth: frameWidth)
                .allowsHitTesting(false)
        }
        .clipped()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Words.Aquarium.tankSpoken(status))
        .accessibilityIdentifier("tankInside")
    }

    @ViewBuilder private var floor: some View {
        if MapPiece.sand.exists {
            MapStrip(piece: .sand, scale: Theme.Part.mapScaleLarge)
        } else {
            Theme.mapSand
                .frame(height: sandHeight)
                .accessibilityHidden(true)
        }
    }
}
