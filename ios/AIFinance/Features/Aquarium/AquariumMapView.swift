import FinanceCore
import SwiftUI

// 水族館地圖（多米 2026-12-22 選 A「往下潛的海」，規劃在 docs/水族館地圖佈局規劃-2026-12-22.md）。
// 一張直的海，往下捲就是下潛：海面（小船是造景、燈塔是圖鑑）→ 這週的缸、今晚的飼料 → 淺海的日常缸 → 岩石區的固定缸 → 儲蓄深海 → 最底下的月結。
// 這裡只管排版，數字和規則都沿用原本的。新加的東西都不會動；會動的只有缸裡的魚（TankView 自己管，減少動態時不游）。

/// 整張海。放在水族館頁的 ScrollView 裡。
struct AquariumMap: View {
    @Environment(LedgerModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize

    let tanks: [TankStatus]
    /// 儲蓄深海現在的深度，0 到 100。
    let depth: Int
    /// 點了一座訂了預算的缸。
    let onTank: (TankStatus) -> Void
    /// 點了還沒訂預算的那一塊礁石。
    let onBudget: () -> Void
    let onOpen: (SpecialTank) -> Void
    /// 去看昨晚誰來過。
    let onReveal: () -> Void
    /// 這週的缸按了鈕：喊價、改喊、揭曉。
    let onBid: (BidSheetKind) -> Void

    var body: some View {
        VStack(spacing: 0) {
            MapSurface()
            VStack(spacing: Gap.section) {
                BidTankCard(onOpen: onBid)
                NightCard(onReveal: onReveal)
            }
            .padding(.horizontal, Gap.screenMargin)
            .padding(.top, Gap.group)
            .frame(maxWidth: .infinity)
            .background(Theme.mapSea)
            shallow
            MapFixedSection(onOpen: { onOpen(.fixed) })
            MapDeepSection(depth: depth, onOpen: { onOpen(.deep) })
            AquariumExtras()
                .padding(.horizontal, Gap.screenMargin)
                .padding(.top, Gap.group)
                .padding(.bottom, Theme.pageBottom)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.mapAbyss)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - 淺海：日常缸

    /// 兩欄，右欄往下錯半格。只有一缸、或字放很大時一欄。
    private var shallow: some View {
        let single: Bool = tanks.count < 2 || typeSize.isAccessibilitySize
        let fish: [Fish] = model.aquarium.swimming(in: .daily)
        return Group {
            if single {
                VStack(spacing: Gap.section) {
                    ForEach(tanks.indices, id: \.self) { index in
                        tank(index, fish: fish)
                    }
                    MapDecorLedge()
                }
            } else {
                HStack(alignment: .top, spacing: Gap.group) {
                    column(0, fish: fish)
                    column(1, fish: fish)
                }
            }
        }
        .padding(.horizontal, Gap.screenMargin)
        .padding(.vertical, Gap.section)
        .frame(maxWidth: .infinity)
        .background(
            LinearGradient(colors: [Theme.mapSea, Theme.mapSeaMid], startPoint: .top, endPoint: .bottom)
        )
    }

    /// 一欄：左欄放第 0、2 缸，右欄放第 1、3 缸。
    /// 右欄最上面、左欄最下面各放一塊擺裝飾的沙台，兩欄就錯開了，裝飾也不會跟缸疊在一起。
    private func column(_ side: Int, fish: [Fish]) -> some View {
        let mine: [Int] = tanks.indices.filter { $0 % 2 == side }
        return VStack(spacing: Gap.section) {
            if side == 1 {
                MapDecorLedge(mirrored: true)
            }
            ForEach(mine, id: \.self) { index in
                tank(index, fish: fish)
            }
            if side == 0 {
                MapDecorLedge()
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func tank(_ index: Int, fish: [Fish]) -> some View {
        let status: TankStatus = tanks[index]
        return MapTank(
            status: status,
            residents: AquariumShare.items(fish, tank: index, of: tanks.count),
            decor: model.decor(in: status.id, tanks: tanks),
            guest: guest(at: status),
            onTap: {
                if guest(at: status) != nil {
                    onReveal()
                } else if status.hasBudget {
                    onTank(status)
                } else {
                    onBudget()
                }
            }
        )
    }

    /// 昨晚來過、還沒看的那一條在不在這一缸。
    private func guest(at status: TankStatus) -> Fish? {
        guard let guest = model.aquarium.guests.first, guest.spot == status.id else { return nil }
        return guest.fish.flatMap { Fish.named($0) }
    }
}

// MARK: - 海面

/// 天空到海面：左邊小船是造景店，右邊燈塔是圖鑑，底泡在海浪裡，名字寫在下面。
private struct MapSurface: View {
    var body: some View {
        let art: CGFloat = max(MapPiece.boat.height(), MapPiece.lighthouse.height())
        let wave: CGFloat = MapPiece.wave.height()
        // 天空多高：有圖的時候海浪的上緣在圖的底往上一點；沒有圖就只留海浪那一條。
        let sky: CGFloat = art > 0 ? Gap.group + art - Theme.Part.mapWaveDip + wave : wave
        HStack(alignment: .bottom, spacing: Gap.group) {
            NavigationLink {
                DecorShopView()
            } label: {
                MapEntranceLabel(piece: .boat, title: Words.AquariumShop.title, artHeight: art)
            }
            .buttonStyle(.press)
            .accessibilityLabel(Words.AquariumShop.title)
            .accessibilityIdentifier("aquariumDecor")
            Spacer(minLength: 0)
            NavigationLink {
                FishDexView()
            } label: {
                MapEntranceLabel(piece: .lighthouse, title: Words.AquariumDex.title, artHeight: art)
            }
            .buttonStyle(.press)
            .accessibilityLabel(Words.AquariumDex.title)
            .accessibilityIdentifier("aquariumDex")
        }
        .padding(.horizontal, Gap.screenMargin)
        .padding(.top, art > 0 ? Gap.group : wave + Gap.item)
        .padding(.bottom, Gap.group)
        .frame(maxWidth: .infinity)
        .background(alignment: .top) {
            VStack(spacing: 0) {
                Theme.mapSky
                    .frame(height: sky)
                Theme.mapSea
            }
        }
        // 海浪畫在小船和燈塔前面，它們的底才像泡在水裡。
        .overlay(alignment: .top) {
            MapStrip(piece: .wave)
                .padding(.top, max(0, sky - wave))
                .allowsHitTesting(false)
        }
    }
}

// MARK: - 中層：固定缸

/// 固定缸：打開了後面襯一塊岩石，住下來的魚在岩石前面；還沒開是空礁石，下面寫怎麼開。
/// 文字和按鈕跟以前那張卡一樣。
private struct MapFixedSection: View {
    @Environment(LedgerModel.self) private var model

    let onOpen: () -> Void

    var body: some View {
        let stage = SpecialTankStage(.fixed, state: model.aquarium, available: model.isTankAvailable(.fixed))
        VStack(alignment: .leading, spacing: Gap.item) {
            if stage == .open {
                ZStack {
                    MapSprite(piece: .rock, scale: Theme.Part.mapScaleLarge)
                    ResidentRow(residents: model.aquarium.swimming(in: .fixed))
                }
                .frame(maxWidth: .infinity)
            } else {
                MapEmptyReef()
            }
            VStack(alignment: .leading, spacing: Gap.item) {
                Text(Words.Aquarium.fixedTitle)
                    .font(Typo.headline.font)
                    .foregroundStyle(Theme.primaryText)
                    .accessibilityAddTraits(.isHeader)
                if stage == .open {
                    Text(list)
                        .font(Typo.subheadline.font)
                        .foregroundStyle(Theme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("aquariumFixedList")
                } else {
                    TankOpener(tank: .fixed, stage: stage, noteColor: Theme.secondaryText, onOpen: onOpen)
                }
            }
            .modifier(MapPlate())
        }
        .padding(.horizontal, Gap.screenMargin)
        .padding(.vertical, Gap.section)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(colors: [Theme.mapSeaMid, Theme.mapSeaLow], startPoint: .top, endPoint: .bottom)
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("aquariumFixed")
    }

    private var list: String {
        let names: [String] = model.aquariumFixed.map { model.title(of: $0) }
        return names.isEmpty ? Words.Aquarium.fixedEmpty : Words.Aquarium.fixedList(names)
    }
}

// MARK: - 深海：儲蓄

/// 儲蓄深海：字直接寫在深色的海上。有在存錢而且打開了，下面多一塊「潛到哪亮到哪」。
/// 深度照最後一次對帳那天為止的紀錄算，數字由 AquariumCenter 算好。
private struct MapDeepSection: View {
    @Environment(LedgerModel.self) private var model

    /// 現在的深度，0 到 100。
    let depth: Int
    let onOpen: () -> Void

    private var isSaving: Bool { model.isTankAvailable(.deep) }

    var body: some View {
        let stage = SpecialTankStage(.deep, state: model.aquarium, available: isSaving)
        VStack(spacing: 0) {
            fade(from: Theme.mapSeaLow, to: Theme.deepSea)
            VStack(alignment: .leading, spacing: Gap.item) {
                Text(stage == .open && isSaving ? Words.Aquarium.depth(depth) : Words.Aquarium.deepTitle)
                    .font(Typo.headline.font.monospacedDigit())
                    .foregroundStyle(Theme.onDeepSea)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("aquariumDepth")
                if stage == .open {
                    Text(isSaving ? Words.Aquarium.depthNote : Words.Aquarium.depthPaused(model.aquarium.deepest))
                        .font(Typo.footnote.font.monospacedDigit())
                        .foregroundStyle(Theme.onDeepSeaSoft)
                        .fixedSize(horizontal: false, vertical: true)
                    ResidentRow(residents: model.aquarium.swimming(in: .deep))
                } else {
                    MapEmptyReef()
                    TankOpener(tank: .deep, stage: stage, noteColor: Theme.onDeepSeaSoft, onOpen: onOpen)
                }
            }
            .padding(.horizontal, Gap.screenMargin)
            .padding(.vertical, Gap.group)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.deepSea)
            if stage == .open, isSaving {
                MapDepthWell(percent: depth)
            } else {
                fade(from: Theme.deepSea, to: Theme.mapAbyss)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("aquariumDeep")
    }

    private func fade(from top: Color, to bottom: Color) -> some View {
        LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom)
            .frame(height: Theme.Part.mapFade)
            .accessibilityHidden(true)
    }
}

/// 潛到哪亮到哪：從上面到現在的深度是海水的顏色，再下去是黑的，交界一條亮線、一盞燈籠魚的燈。
/// 數字寫在上面的標題，這一塊只是圖，讀螢幕不念。
private struct MapDepthWell: View {
    let percent: Int

    private var fraction: CGFloat { CGFloat(min(100, max(0, percent))) / 100 }

    var body: some View {
        let whole: CGFloat = Theme.Part.mapDepthWell
        let lit: CGFloat = whole * fraction
        let light: CGFloat = MapPiece.anglerlight.pixels.height * Theme.Part.mapScale
        ZStack(alignment: .top) {
            Theme.mapAbyss
            Theme.deepSea
                .frame(height: lit)
            Theme.deepSeaBar
                .frame(height: Theme.Part.tankSurfaceLine)
                .padding(.top, lit)
            MapSprite(piece: .anglerlight)
                .padding(.top, min(max(0, lit - light / 2), whole - light))
                .padding(.trailing, Gap.screenMargin + Gap.section)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .frame(height: whole)
        .clipped()
        .accessibilityHidden(true)
    }
}
