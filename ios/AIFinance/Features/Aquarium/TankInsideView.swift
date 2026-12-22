import FinanceCore
import SwiftUI

/// 缸內頁（多米 2026-12-22）：從地圖點一座缸、按「進去看」推進來。
/// 示意圖：design/aquarium/tank_inside.png。
/// 上面一條預算、已經花（花超過了多一格超出）；還能花寫在缸裡；下面整面是那一缸的側面：水位、魚、造景、沙底。
/// 缸裡的東西就是地圖上那一缸（同一個 TankView）放大兩倍，所以魚和造景跟地圖上看到的是同一批。
/// 魚游不游由 TankView 管：減少動態、畫面測試時不游。
/// 缸裡的魚點得到：每條記帳小魚對到這個月的一筆帳，點了牠轉一圈，缸下面出現那一筆的資訊卡（TankFishCard）；
/// 孵出來的魚寫名字和圖鑑那句介紹。點別條換內容，點缸裡空的地方或卡上的關閉就收起來。
struct TankInsideView: View {
    @Environment(LedgerModel.self) private var model

    /// 哪一缸（TankStatus.id）。每次重畫都從現在的日常缸裡找，數字是最新的。
    let tankID: String

    /// 現在點著哪一條魚。nil 是沒有。
    @State private var picked: TankFishTap?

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
        let residents: [Fish] = AquariumShare.items(fish, tank: index, of: count)
        let entries: [Txn] = model.tankEntries(of: status)
        return VStack(spacing: Gap.group) {
            TankInsideFigures(status: status)
            TankInsideGlass(
                status: status,
                residents: residents,
                decor: AquariumShare.items(decor, tank: index, of: count),
                entries: entries,
                rows: rows(entries: entries, residents: residents),
                onPick: { (fish: TankFishTap?) in picked = fish }
            )
            slot(entries: entries, residents: residents)
        }
        .padding(Gap.screenMargin)
    }

    /// 缸下面那一格：點了魚是資訊卡，還沒點是一句提示。缸裡有魚就一直留著這一格的高，點了缸才不會跳一下。
    /// 缸裡一條魚都沒有就整格不留。
    @ViewBuilder
    private func slot(entries: [Txn], residents: [Fish]) -> some View {
        if !entries.isEmpty || !residents.isEmpty {
            ZStack(alignment: .top) {
                if let info = info(entries: entries, residents: residents) {
                    TankFishCard(info: info, onClose: { picked = nil })
                } else if !entries.isEmpty {
                    Text(Words.Aquarium.fishHint)
                        .font(Typo.subheadline.font)
                        .foregroundStyle(Theme.secondaryText)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, minHeight: Theme.Part.tankCardMin)
                        .accessibilityIdentifier("tankFishHint")
                }
            }
            .frame(maxWidth: .infinity, minHeight: Theme.Part.tankCardMin, alignment: .top)
            // 換內容只淡入淡出，不滑不縮，減少動態時也一樣。
            .animation(Motion.changeReduced, value: picked)
        }
    }

    /// 點著的那一條要寫什麼。那一筆、那一條已經不在了（資料變了）就是 nil，卡片收掉。
    private func info(entries: [Txn], residents: [Fish]) -> TankFishInfo? {
        guard let picked else { return nil }
        switch picked {
        case .entry(let index):
            guard index >= 0, index < entries.count else { return nil }
            let row: Txn = entries[index]
            return .entry(row, model.category(of: row))
        case .resident(let id):
            guard let fish = residents.first(where: { $0.id == id }) else { return nil }
            return .resident(fish)
        }
    }

    /// 給讀螢幕的清單：先是每一筆帳，再是孵出來的魚。
    private func rows(entries: [Txn], residents: [Fish]) -> [TankFishRow] {
        var list: [TankFishRow] = []
        for (index, row) in entries.enumerated() {
            list.append(TankFishRow(fish: .entry(index), label: model.fishSpoken(row)))
        }
        for fish in residents {
            list.append(TankFishRow(fish: .resident(fish.id), label: Words.Aquarium.residentSpoken(fish)))
        }
        return list
    }
}

/// 最上面那一條：預算、已經花。花超過了才多一格超出；還能花寫在缸裡，這裡不重複（多米 2026-12-22）。
/// 讀螢幕照樣念還能花多少。字放大到一排放不下時改成一列一項。
private struct TankInsideFigures: View {
    let status: TankStatus

    private var isOver: Bool { status.left < 0 }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: Gap.group) {
                figure(Words.Aquarium.insideBudget, Money.grouped(status.budget), Theme.primaryText)
                figure(Words.Aquarium.insideSpent, Money.grouped(status.spent), Theme.primaryText)
                overFigure
            }
            VStack(alignment: .leading, spacing: Gap.item) {
                figure(Words.Aquarium.insideBudget, Money.grouped(status.budget), Theme.primaryText)
                figure(Words.Aquarium.insideSpent, Money.grouped(status.spent), Theme.primaryText)
                overFigure
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Words.Aquarium.tankSpoken(status))
        .accessibilityIdentifier("tankInsideFigures")
    }

    @ViewBuilder private var overFigure: some View {
        if isOver {
            figure(Words.Aquarium.insideOver, Words.Aquarium.insideOverFigure(status), Theme.overBudgetText)
        }
    }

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
/// 魚點得到：缸是用 scaleEffect 放大的，點的位置會跟著放大，所以魚點得到的範圍先除掉倍數，放大後剛好 44 點。
/// 點缸裡空的地方就是「沒有點著哪一條」。
/// 讀螢幕：開著的時候魚不給念（會動），改念疊在缸上面那份不會動的清單，一筆一個元素。
private struct TankInsideGlass: View {
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    let status: TankStatus
    let residents: [Fish]
    let decor: [Decor]
    /// 每條記帳小魚對到的那一筆帳。
    let entries: [Txn]
    /// 給讀螢幕的清單。
    let rows: [TankFishRow]
    /// 點了哪一條；nil 是點了空的地方。
    let onPick: (TankFishTap?) -> Void

    private var zoom: CGFloat { Theme.Part.mapInsideZoom }

    private var frameWidth: CGFloat { Theme.Part.mapTankFrame * zoom }

    /// 水位，0 到 1（跟 TankView 算的一樣）。
    private var waterLevel: CGFloat { CGFloat(min(100, max(0, status.fillPercent))) / 100 }

    /// 沙那一條多高。沒有圖的時候畫一條沙色，一樣高。
    private var sandHeight: CGFloat { MapPiece.sand.pixels.height * Theme.Part.mapScaleLarge }

    var body: some View {
        GeometryReader { geo in
            // 水和魚佔的高：整面扣掉沙，再讓沙往上蓋住一個外框的寬。
            let water: CGFloat = max(0, geo.size.height - sandHeight + frameWidth)
            ZStack(alignment: .bottom) {
                TankView(
                    status: status, residents: residents, decor: decor, animated: true,
                    entries: entries, touch: Metric.touch / zoom, onFish: { (fish: TankFishTap) in onPick(fish) }
                )
                    .frame(width: geo.size.width / zoom, height: water / zoom)
                    .scaleEffect(zoom)
                    .frame(width: geo.size.width, height: water)
                    .frame(maxHeight: .infinity, alignment: .top)
                // 每一缸本來就有的佈景和泡泡，疊在魚前面、點不到。
                TankInsideScenery(
                    size: CGSize(width: geo.size.width, height: water),
                    waterHeight: water * waterLevel,
                    hasWaterLine: status.hasBudget
                )
                    .frame(maxHeight: .infinity, alignment: .top)
                // 水位以上空的那一截寫上還能花多少（多米 2026-12-22）。花超過了、沒訂預算就不寫。
                TankInsideRoom(status: status, airHeight: water * (1 - waterLevel) - frameWidth)
                    .padding(.top, frameWidth)
                    .frame(maxHeight: .infinity, alignment: .top)
                floor
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .contentShape(Rectangle())
            .onTapGesture { onPick(nil) }
        }
        .frame(minHeight: Theme.Part.tankTall)
        .background(Theme.mapFrame)
        .overlay {
            Rectangle()
                .strokeBorder(Theme.mapFrame, lineWidth: frameWidth)
                .allowsHitTesting(false)
        }
        .clipped()
        .overlay {
            if voiceOver {
                TankFishList(rows: rows, onPick: { (fish: TankFishTap) in onPick(fish) })
            }
        }
        // 這一缸花多少、預算多少，上面那一條已經念過；這裡只把裡面的魚交給讀螢幕。
        .accessibilityElement(children: .contain)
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

extension Theme.Part {
    /// 缸內頁水位以上至少空這麼高，才放得下「還能花」那兩行；不夠高就改成一小條。
    static let insideRoomMin: CGFloat = 72
}

/// 缸內頁水位以上空的那一截：中間寫「還能花」和數字。空的那截越大，就是還能花越多。
/// 快花完、空的那截太矮時，改成貼著缸頂的一小條，數字才不會不見。花超過了、沒訂預算就不寫。
/// 上面那一條會念這個數字，這裡讀螢幕不念；點不到，不擋點魚。
private struct TankInsideRoom: View {
    let status: TankStatus
    /// 空的那一截多高（外框以下、水面以上）。
    let airHeight: CGFloat

    var body: some View {
        if status.hasBudget, status.left >= 0 {
            Group {
                if airHeight >= Theme.Part.insideRoomMin {
                    roomy
                } else {
                    strip
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity)
            // 這一截的高是照水位算的，字最多跟著放大到這裡，再大會擠出去。
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    private var roomy: some View {
        VStack(spacing: Gap.tight) {
            Text(Words.Aquarium.insideLeft)
                .font(Typo.subheadline.font)
                .foregroundStyle(Theme.secondaryText)
            Text(Money.grouped(status.left))
                .font(Typo.title1.font.monospacedDigit())
                .foregroundStyle(Theme.accentStrong)
        }
        .frame(height: airHeight)
    }

    private var strip: some View {
        Text(Words.Aquarium.tankLeft(status))
            .font(Typo.headline.font.monospacedDigit())
            .foregroundStyle(Theme.accentStrong)
            .padding(.horizontal, Gap.group)
            .padding(.vertical, Gap.tight)
            .background(Theme.accentSoft, in: Capsule())
            .padding(.top, Gap.item)
    }
}
