import FinanceCore
import SwiftUI

/// 換招牌：今天的客人想看什麼、哪幾缸對得上，選一缸再換。
/// 選到哪一缸，上面的館就滑到那一缸，同種有兩缸以上也看得出是哪一缸。
struct MuseumStarSheet: View {
    let state: MuseumState
    let guest: MuseumGuest
    /// 今天記過了。明天有沒有門票收看這個。
    let hasRecorded: Bool
    let picked: Int
    let onPick: (Int) -> Void
    let onStar: (Int) -> Void
    let onClose: () -> Void

    /// 有缸的館。只有一館時不寫館名。
    private var halls: [Int] {
        (0..<state.halls).filter { !tanks(in: $0).isEmpty }
    }

    private func tanks(in hall: Int) -> [Int] {
        MuseumSiteTag.sites(in: hall, state: state).filter { state.tank(at: $0) != nil }
    }

    var body: some View {
        VStack(spacing: 0) {
            MuseumSheetHead(title: Words.MuseumStar.title, closeID: "museum-star-close", onClose: onClose)
            ScrollView {
                VStack(alignment: .leading, spacing: Gap.group) {
                    visitor
                    ForEach(halls, id: \.self) { hall in
                        section(hall)
                    }
                }
                .padding(.horizontal, Gap.screenMargin)
                .padding(.top, Gap.item)
                .padding(.bottom, Gap.section)
            }
            MuseumSheetFoot(note: note, title: Words.MuseumStar.give(fullName(picked)), id: "museum-star-go") {
                onStar(picked)
            }
            .disabled(picked == state.star || state.tank(at: picked)?.fish.isEmpty != false)
        }
    }

    private var visitor: some View {
        VStack(alignment: .leading, spacing: Gap.tight) {
            Text(Words.MuseumStar.today)
                .font(Typo.footnote.font)
                .foregroundStyle(Theme.secondaryText)
            Text(Words.MuseumStar.guest(guest))
                .font(Typo.headline.font)
                .foregroundStyle(Theme.primaryText)
            Text(Words.MuseumStar.rule)
                .font(Typo.footnote.font)
                .foregroundStyle(Theme.secondaryText)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("museum-star-guest")
    }

    private func section(_ hall: Int) -> some View {
        VStack(alignment: .leading, spacing: Gap.group) {
            if halls.count > 1 {
                MuseumSectionTitle(Words.Museum.hall(hall)).padding(.top, Gap.item)
            }
            ForEach(tanks(in: hall), id: \.self) { site in
                if let tank = state.tank(at: site) {
                    MuseumStarRow(
                        site: site, name: name(site), tank: tank, guest: guest,
                        popularity: MuseumIncome.score(at: site, state: state)?.popularity ?? 0,
                        isStar: site == state.star, isPicked: site == picked
                    ) { onPick(site) }
                }
            }
        }
    }

    // MARK: 字

    /// 同一館有兩缸以上一樣的才寫第幾缸。數字是缸位，跟讀螢幕念的「第 5 個缸位」同一個。
    private func name(_ site: Int) -> String {
        guard let tank = state.tank(at: site) else { return "" }
        let hall = MuseumRules.hall(ofSite: site)
        let same = tanks(in: hall).filter { state.tank(at: $0)?.kind == tank.kind }.count
        return Words.MuseumStar.tank(
            tank.kind, number: same > 1 ? site % MuseumParams.standard.sitesPerHall + 1 : nil
        )
    }

    private func fullName(_ site: Int) -> String {
        let hall = halls.count > 1 ? Words.Museum.hall(MuseumRules.hall(ofSite: site)) : ""
        return hall + name(site)
    }

    /// 換過去明天差幾張。
    private var note: String {
        guard picked != state.star else { return Words.MuseumStar.already }
        let new = bonus(picked)
        return Words.MuseumStar.change(new - bonus(state.star), hasRecorded: hasRecorded)
    }

    /// 這一缸當招牌會多賣幾張。對不上是 0。
    private func bonus(_ site: Int) -> Int {
        guard let tank = state.tank(at: site), MuseumIncome.wants(guest, tank: tank) else { return 0 }
        return MuseumIncome.score(at: site, state: state)?.popularity ?? 0
    }
}

/// 一缸：名字、人氣、裡面有誰、對不對得上。
private struct MuseumStarRow: View {
    let site: Int
    let name: String
    let tank: MuseumTank
    let guest: MuseumGuest
    let popularity: Int
    let isStar: Bool
    let isPicked: Bool
    let onPick: () -> Void

    private var isWanted: Bool { MuseumIncome.wants(guest, tank: tank) }

    /// 魚一種寫一次，沉船排最後。
    private var inside: [String] {
        var names: [String] = []
        for id in tank.fish {
            let fish = Words.Museum.fish(id)
            if !names.contains(fish) { names.append(fish) }
        }
        if !names.isEmpty, tank.hasShip, let ship = Decor.named(Decor.shipID) {
            names.append(Words.AquariumShop.name(ship))
        }
        return names
    }

    private var line: String { Words.MuseumStar.line(popularity, inside: inside) }
    private var result: String { isWanted ? Words.MuseumStar.match : Words.MuseumStar.lacks(guest) }

    private var spoken: String {
        var parts = [name, line]
        if !tank.fish.isEmpty { parts.append(result) }
        if isStar { parts.append(Words.MuseumStar.current) }
        return parts.joined(separator: "，")
    }

    var body: some View {
        Button(action: onPick) {
            MuseumItemRow(title: name, lines: [line]) {
                MuseumTankImage(tank.kind, size: Theme.Part.hallTank)
                    .clipShape(.rect(cornerRadius: Theme.Part.hallTankRadius))
            } badge: {
                if !tank.fish.isEmpty { MuseumTag(result, isWanted ? .good : .plain) }
                if isStar { MuseumTag(Words.MuseumStar.current, .plain) }
            } trailing: {
                MuseumPickMark(isOn: isPicked)
            }
            .multilineTextAlignment(.leading)
            .modifier(MuseumPickCard(isPicked: isPicked))
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .disabled(tank.fish.isEmpty)
        .accessibilityLabel(spoken)
        .accessibilityAddTraits(isPicked ? .isSelected : [])
        .accessibilityIdentifier("museum-star-\(site)")
    }
}
