import FinanceCore
import SwiftUI

/// 圖鑑（草稿 K）：見過幾種、記帳小魚的入口、照喜歡的缸分四區的魚、造景。
/// 從館裡推進來。點一種魚升起介紹卡（MuseumDexCard），記帳小魚另開一頁（MuseumLittleFishPage）。
struct MuseumDexView: View {
    @Environment(LedgerModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize

    @State private var detail: MuseumFish?

    /// 入口那一列放哪三隻，照草稿。
    private static let peek = ["s1", "s113", "s3"]

    init() {}

    private var columns: [GridItem] {
        let count: Int = typeSize.isAccessibilitySize ? 2 : 3
        return Array(repeating: GridItem(.flexible(), spacing: Gap.group, alignment: .top), count: count)
    }

    var body: some View {
        // 館一頁拿一次，每一格共用。
        let museum: MuseumState = model.museum
        let records: [String: MuseumDexRecord] = MuseumDexRecord.all(museum: museum, aquarium: model.aquarium)
        return ScrollView {
            VStack(alignment: .leading, spacing: Gap.section) {
                summary(records)
                littleRow
                ForEach(MuseumKind.allCases, id: \.self) { kind in
                    section(kind, records: records)
                }
                decorSection(museum)
            }
            .padding(Gap.screenMargin)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle(Words.MuseumDex.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .sheet(item: $detail) { MuseumDexCard(fish: $0) }
    }

    private func summary(_ records: [String: MuseumDexRecord]) -> some View {
        let met: Int = MuseumFish.all.filter { records[$0.id]?.isMet == true }.count
        return VStack(alignment: .leading, spacing: Gap.item) {
            Text(Words.MuseumDex.total(met))
                .font(Typo.title2.font.monospacedDigit())
                .foregroundStyle(Theme.primaryText)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("museum-dex-total")
            Text(Words.MuseumDex.hint)
                .font(Typo.footnote.font)
                .foregroundStyle(Theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var littleRow: some View {
        NavigationLink {
            MuseumLittleFishPage()
        } label: {
            HStack(spacing: Gap.item) {
                Text(Words.SmallFish.title)
                    .font(Typo.headline.font)
                    .foregroundStyle(Theme.primaryText)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: Gap.item)
                // 字放很大時位置留給字。
                if !typeSize.isAccessibilitySize {
                    HStack(spacing: Gap.tight) {
                        ForEach(Self.peek, id: \.self) { id in
                            MuseumDexTile(name: MuseumArt.fish(id), radius: Theme.badgeRadius)
                                .frame(width: Theme.Part.museumDexPeek, height: Theme.Part.museumDexPeek)
                        }
                    }
                }
                Image(systemName: "chevron.right")
                    .font(Typo.footnote.font)
                    .foregroundStyle(Theme.secondaryText)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityLabel(Words.SmallFish.title)
        .accessibilityIdentifier("museum-dex-little")
    }

    /// 喜歡同一種缸的魚放一區。
    private func section(_ kind: MuseumKind, records: [String: MuseumDexRecord]) -> some View {
        let items: [MuseumFish] = MuseumFish.all.filter { $0.home == kind }
        let met: Int = items.filter { records[$0.id]?.isMet == true }.count
        return VStack(alignment: .leading, spacing: Gap.item) {
            DexSectionHead(title: Words.Museum.tank(kind), met: met, total: items.count)
            LazyVGrid(columns: columns, spacing: Gap.cardPad) {
                ForEach(items) { fish in
                    cell(fish, record: records[fish.id] ?? MuseumDexRecord())
                }
            }
            .frame(maxWidth: .infinity)
            .card()
        }
    }

    private func cell(_ fish: MuseumFish, record: MuseumDexRecord) -> some View {
        let name: String = Words.Museum.fish(fish.id)
        return Button {
            detail = fish
        } label: {
            VStack(spacing: Gap.tight) {
                MuseumDexTile(name: MuseumArt.fish(fish.id), look: record.look)
                MuseumDexCellText(
                    name: name, note: record.note, isKnown: record.isMet, isStrong: record.look == .full
                )
            }
            .frame(maxWidth: .infinity, minHeight: Metric.touch, alignment: .top)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Words.MuseumDex.spoken(name, record.note))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("museum-dex-fish-\(fish.id)")
    }

    /// 造景只有看的，不能點。
    private func decorSection(_ museum: MuseumState) -> some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            Text(Words.MuseumDex.decorTitle)
                .font(Typo.title3.font)
                .foregroundStyle(Theme.primaryText)
                .accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: columns, spacing: Gap.cardPad) {
                ForEach(Decor.all) { decor in
                    decorCell(decor, note: Self.note(decor, in: museum))
                }
            }
            .frame(maxWidth: .infinity)
            .card()
        }
    }

    private func decorCell(_ decor: Decor, note: String) -> some View {
        let name: String = Words.AquariumShop.name(decor)
        return VStack(spacing: Gap.tight) {
            MuseumDexTile(name: MuseumArt.decor(decor.id))
            MuseumDexCellText(name: name, note: note, isKnown: true, isStrong: note == Words.MuseumDex.decorOwned)
        }
        .frame(maxWidth: .infinity, alignment: .top)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Words.MuseumDex.spoken(name, note))
        .accessibilityIdentifier("museum-dex-decor-\(decor.id)")
    }

    /// 有的寫你有：放在缸裡、收著、以前買過都算。沒有的寫票價。
    private static func note(_ decor: Decor, in museum: MuseumState) -> String {
        let isPlaced: Bool = museum.sites.contains { tank in
            guard let tank else { return false }
            return decor.id == Decor.shipID ? tank.hasShip : tank.decor.contains(decor.id)
        }
        let isOwned: Bool = isPlaced || museum.decor.contains(decor.id)
            || MuseumDecorShelf.stored(decor, in: museum) > 0
        if isOwned { return Words.MuseumDex.decorOwned }
        return MuseumRules.decorCost(decor.id, museum).map { Words.MuseumDex.tickets($0) } ?? ""
    }
}

/// 一種魚的紀錄：館裡有幾條，加上舊水族館來過幾次。
struct MuseumDexRecord: Hashable {
    /// 現在住在缸裡的、收起來的。
    var inTanks = 0
    var stored = 0
    /// 舊水族館來過幾次、住下來過沒有。
    var visits = 0
    var isSettled = false

    var owned: Int { inTanks + stored }
    var isMet: Bool { owned > 0 || visits > 0 || isSettled }

    var look: MuseumDexTile.Look {
        if owned > 0 || isSettled { return .full }
        return isMet ? .met : .unmet
    }

    /// 格子上的小字。
    var note: String {
        if owned > 0 { return Words.MuseumDex.own(owned) }
        if isSettled { return Words.AquariumDex.livesHere }
        if visits > 0 { return Words.AquariumDex.times(visits) }
        return Words.MuseumDex.none
    }

    /// 魚的代號 → 紀錄。沒有紀錄的不在裡面。
    static func all(museum: MuseumState, aquarium: AquariumState) -> [String: MuseumDexRecord] {
        var table: [String: MuseumDexRecord] = [:]
        for tank in museum.sites.compactMap({ $0 }) {
            for id in tank.fish { table[id, default: MuseumDexRecord()].inTanks += 1 }
        }
        for id in museum.store { table[id, default: MuseumDexRecord()].stored += 1 }
        for (id, visit) in aquarium.visits { table[id, default: MuseumDexRecord()].visits = visit.times }
        for id in aquarium.settled.keys { table[id, default: MuseumDexRecord()].isSettled = true }
        return table
    }
}

/// 格子圖下面的兩行字：名字、一行小字。
struct MuseumDexCellText: View {
    let name: String
    let note: String
    let isKnown: Bool
    /// 小字用深藍綠。
    let isStrong: Bool

    var body: some View {
        VStack(spacing: 0) {
            Text(name)
                .font(Typo.footnote.font.weight(.medium))
                .foregroundStyle(isKnown ? Theme.primaryText : Theme.secondaryText)
            if !note.isEmpty {
                Text(note)
                    .font(Typo.caption.font.monospacedDigit())
                    .foregroundStyle(isStrong ? Theme.accentStrong : Theme.secondaryText)
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
    }
}
