import FinanceCore
import SwiftUI
import UIKit

/// 造景（白菜水族館第二段，多米 2026-12-20）：上面一行手上的珍珠，下面八種造景的格子，一排三個（字放很大時兩個）。
/// 點一格：珍珠夠就問一次再買；不夠，那一格改寫還差幾顆。買的時候選擺在哪一缸。買過的寫在哪一缸，點了可以換。
/// 從水族館頁推進來。能不能買照 AquariumRules.buyProblem。
struct DecorShopView: View {
    @Environment(LedgerModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize

    /// 正在問要不要買的那一個。問完不清掉：確認框收起來的途中，標題和按鈕還要用它。
    @State private var asking: Decor?
    @State private var confirming = false
    /// 點了但珍珠不夠的那一個（代號）：那一格的價錢改寫成還差幾顆。
    @State private var shortID: String?
    @State private var saveFailed = false

    private var state: AquariumState { model.aquarium }

    /// 擺得了造景的缸：日常缸。
    private var tanks: [TankStatus] { model.dailyTanks }

    private var columns: [GridItem] {
        let count = typeSize.isAccessibilitySize ? 2 : 3
        return Array(repeating: GridItem(.flexible(), spacing: Gap.group, alignment: .top), count: count)
    }

    private var confirmTitle: String {
        guard let asking else { return "" }
        return state.owns(asking) ? Words.AquariumShop.moveTitle(asking) : Words.AquariumShop.confirmTitle(asking)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Gap.section) {
                summary
                LazyVGrid(columns: columns, spacing: Gap.cardPad) {
                    ForEach(Decor.all) { decor in
                        cell(decor)
                    }
                }
                .frame(maxWidth: .infinity)
                .card()
            }
            .padding(Gap.screenMargin)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle(Words.AquariumShop.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        // 珍珠拿得慢，花掉不能反悔，所以先問一次。
        .confirmationDialog(confirmTitle, isPresented: $confirming, titleVisibility: .visible) {
            ForEach(tanks) { tank in
                Button(tanks.count > 1 ? Words.AquariumShop.put(in: tank) : Words.AquariumShop.confirm) {
                    if let asking { put(asking, in: tank) }
                }
            }
            Button(Words.cancel, role: .cancel) {}
        }
        .alert(Words.Failure.saveTitle, isPresented: $saveFailed) {
            Button(Words.ok, role: .cancel) {}
        } message: {
            Text(Words.AquariumShop.saveFailed)
        }
    }

    /// 手上的珍珠，買了之後數字滾下去；下面一句怎麼拿。
    private var summary: some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            AmountText(text: Words.AquariumShop.pearls(state.pearls), value: state.pearls, font: Typo.title2.font)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("decorPearls")
            Text(Words.AquariumShop.pearlsHint)
                .font(Typo.footnote.font)
                .foregroundStyle(Theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// 一格：造景的畫、名字、一行小字（價錢、還差幾顆、在哪一缸）。
    private func cell(_ decor: Decor) -> some View {
        let owned = state.owns(decor)
        let line = cellNote(of: decor)
        return Button {
            pick(decor)
        } label: {
            VStack(spacing: Gap.item) {
                DecorArt(decor: decor, size: Theme.Part.stamp)
                    .frame(width: Theme.Part.stamp, height: Theme.Part.stamp)
                    .accessibilityHidden(true)
                Text(Words.AquariumShop.name(decor))
                    .font(Typo.footnote.font)
                    .foregroundStyle(Theme.primaryText)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Text(line)
                    .font(Typo.caption.font.monospacedDigit())
                    .foregroundStyle(owned ? Theme.accentStrong : Theme.secondaryText)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: Metric.touch, alignment: .top)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        // 只有一缸就沒得換。
        .disabled(owned && tanks.count < 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Words.AquariumShop.spoken(decor, note: line))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("decor_\(decor.id)")
    }

    /// 格子上那一行小字。
    private func cellNote(of decor: Decor) -> String {
        guard let problem = AquariumRules.buyProblem(decor, state: state) else {
            return Words.AquariumShop.price(decor.cost)
        }
        switch problem {
        case .alreadyBought:
            let place: String? = AquariumRules.placements(state, tanks: tanks.map(\.id))[decor.id]
            guard tanks.count > 1, let tank = tanks.first(where: { $0.id == place }) else {
                return Words.AquariumShop.owned
            }
            return Words.AquariumShop.placed(in: tank)
        case .notEnoughPearls(let short):
            return shortID == decor.id ? Words.AquariumShop.shortTag(short) : Words.AquariumShop.price(decor.cost)
        }
    }

    /// 點一格：買過的問要換到哪一缸；買得起就問一次；不夠就在那一格寫還差幾顆（讀螢幕的人用念的）。
    private func pick(_ decor: Decor) {
        guard let problem = AquariumRules.buyProblem(decor, state: state) else {
            shortID = nil
            asking = decor
            confirming = true
            return
        }
        switch problem {
        case .alreadyBought:
            asking = decor
            confirming = true
        case .notEnoughPearls(let short):
            shortID = decor.id
            UIAccessibility.post(
                notification: .announcement, argument: Words.AquariumShop.shortSpoken(decor, short: short)
            )
        }
    }

    /// 用珍珠買，或把買過的換到這一缸。先存進手機，成功了畫面才變；一個動作只震一次。
    private func put(_ decor: Decor, in tank: TankStatus) {
        let day = model.today
        var done = false
        let saved = model.updateAquarium { next in
            if next.owns(decor) {
                AquariumRules.place(decor, in: tank.id, state: &next)
                done = true
            } else {
                done = AquariumRules.buy(decor, state: &next, on: day, tank: tank.id)
            }
        }
        guard saved else {
            Haptics.failed()
            saveFailed = true
            return
        }
        if done { Haptics.saved() }
    }
}
