import FinanceCore
import SwiftUI

// 地圖最上面、海面下的那張卡（多米 2026-12-22）：一次只講一件事。
// 1. 昨晚有魚來過、還沒看：一條黑影和「看看是誰」。
// 2. 今晚有飼料：放在哪一缸，點缸名可以換。
// 3. 今晚還沒有飼料：記一筆就有；今天沒花錢按一下也算。
// 以前玩過舊水位的人，上面多一張只出現一次的說明。

/// 水位換方向的說明看過沒有。
@MainActor
enum WaterNote {
    static let storageKey = "baicai.aquarium.waterNoteSeen"

    /// 只有拿過舊玩法飼料的人才需要看。畫面測試每次都當沒看過。
    static func isNeeded(_ state: AquariumState) -> Bool {
        guard state.feedEarned > 0 else { return false }
        return AppConfig.current.inMemory || !UserDefaults.standard.bool(forKey: storageKey)
    }

    static func markSeen() {
        UserDefaults.standard.set(true, forKey: storageKey)
    }
}

struct NightCard: View {
    @Environment(LedgerModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 去看昨晚誰來過。
    let onReveal: () -> Void

    @State private var noteClosed = false
    @State private var saveFailed = false

    var body: some View {
        VStack(spacing: Gap.group) {
            if !noteClosed, WaterNote.isNeeded(model.aquarium) {
                waterNote
            }
            VStack(alignment: .leading, spacing: Gap.item) {
                if model.aquarium.guests.isEmpty {
                    tonight
                } else {
                    lastNight
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
        }
        .animation(reduceMotion ? Motion.changeReduced : Motion.change, value: noteClosed)
        .alert(Words.Failure.saveTitle, isPresented: $saveFailed) {
            Button(Words.ok, role: .cancel) {}
        } message: {
            Text(Words.NightFeed.saveFailed)
        }
    }

    // MARK: - 昨晚

    private var lastNight: some View {
        let guest: Fish? = model.aquarium.guests.first.flatMap { $0.fish }.flatMap { Fish.named($0) }
        return VStack(alignment: .leading, spacing: Gap.group) {
            HStack(spacing: Gap.group) {
                VStack(alignment: .leading, spacing: Gap.tight) {
                    title(Words.NightFeed.someoneCame)
                    note(Words.NightFeed.waiting(model.aquarium.guests.count))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let guest {
                    FishShadow(fish: guest, size: Theme.Part.stampSmall)
                }
            }
            Button(action: onReveal) {
                ReconcileButtonLabel(title: Words.NightFeed.look)
            }
            .buttonStyle(.press)
            .accessibilityIdentifier("nightReveal")
        }
    }

    // MARK: - 今晚

    @ViewBuilder private var tonight: some View {
        if model.isFedTonight {
            baitMenu
            note(Words.NightFeed.tomorrow)
        } else {
            title(Words.NightFeed.notYet)
                .accessibilityIdentifier("aquariumFeed")
            note(Words.NightFeed.howToFeed)
            Button(action: feed) {
                AquariumSideLabel(title: Words.NightFeed.noSpending)
            }
            .buttonStyle(.press)
            .accessibilityIdentifier("nightNoSpending")
        }
    }

    /// 「今晚的飼料放在 飲食缸」，點了選別缸。
    private var baitMenu: some View {
        let night: Night = model.tonight
        let tanks: [TankStatus] = model.dailyTanks
        let now: NightSpot? = night.spot(bait: model.aquarium.bait)
        let name: String = now.flatMap { Words.NightFeed.spotName($0.id, tanks: tanks) } ?? ""
        return Menu {
            ForEach(night.spots) { spot in
                Button {
                    place(spot.id)
                } label: {
                    if spot.id == now?.id {
                        Label(Words.NightFeed.choice(spot, tanks: tanks), systemImage: "checkmark")
                    } else {
                        Text(Words.NightFeed.choice(spot, tanks: tanks))
                    }
                }
            }
        } label: {
            VStack(alignment: .leading, spacing: Gap.tight) {
                note(Words.NightFeed.tonight)
                HStack(spacing: Gap.item) {
                    Text(name)
                        .font(Typo.headline.font)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(Typo.footnote.font)
                }
                .foregroundStyle(Theme.accentStrong)
            }
            .frame(maxWidth: .infinity, minHeight: Metric.touch, alignment: .leading)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(Words.NightFeed.baitSpoken(name))
        .accessibilityIdentifier("aquariumFeed")
    }

    // MARK: - 水位說明

    private var waterNote: some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            title(Words.NightFeed.waterTitle)
                .accessibilityIdentifier("waterNote")
            note(Words.NightFeed.waterNote)
            Button {
                WaterNote.markSeen()
                noteClosed = true
            } label: {
                AquariumSideLabel(title: Words.NightFeed.gotIt)
            }
            .buttonStyle(.press)
            .accessibilityIdentifier("waterNoteClose")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    // MARK: - 零件

    private func title(_ text: String) -> some View {
        Text(text)
            .font(Typo.headline.font)
            .foregroundStyle(Theme.primaryText)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(Typo.subheadline.font)
            .foregroundStyle(Theme.secondaryText)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func place(_ id: String) {
        if !model.setBait(id) { saveFailed = true }
    }

    private func feed() {
        if !model.feedWithoutSpending() { saveFailed = true }
    }
}

/// 還不知道是誰的那條魚：整條壓成黑影。
struct FishShadow: View {
    let fish: Fish
    let size: CGFloat

    var body: some View {
        Theme.fishShadow
            .mask { FishArt(fish: fish, size: size) }
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}
