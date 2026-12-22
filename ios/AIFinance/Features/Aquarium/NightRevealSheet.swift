import FinanceCore
import SwiftUI
import UIKit

/// 昨晚誰來過（多米 2026-12-22）：先看到黑影，過一下變成彩色的那條魚，下面寫第幾次來、補了哪一條線索。
/// 好幾晚沒看就一晚一晚看。減少動態、畫面測試時不等，直接是揭曉後的樣子。
struct NightRevealSheet: View {
    @Environment(LedgerModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var shown: NightReveal?
    @State private var saveFailed = false

    /// 黑影停多久才變成那條魚。
    private static let pause: Duration = .milliseconds(700)

    /// 現在看的是哪一晚：揭曉過的那一位，還沒揭曉就是排最前面的。
    private var guest: NightGuest? { shown?.guest ?? model.aquarium.guests.first }

    private var hasMore: Bool { shown != nil && !model.aquarium.guests.isEmpty }

    private var isStill: Bool { reduceMotion || AppConfig.current.inMemory }

    var body: some View {
        ScrollView {
            VStack(spacing: Gap.group) {
                if let guest {
                    heading(guest)
                    picture(guest)
                }
                if let shown {
                    result(shown)
                }
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, Gap.screenMargin)
            .padding(.top, Gap.pageTop)
            .padding(.bottom, Gap.section)
        }
        .background(Theme.background.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar }
        .task { await wait() }
        .alert(Words.Failure.saveTitle, isPresented: $saveFailed) {
            Button(Words.ok, role: .cancel) { dismiss() }
        } message: {
            Text(Words.NightFeed.saveFailed)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private func heading(_ guest: NightGuest) -> some View {
        let spot: String? = Words.NightFeed.spotName(guest.spot, tanks: model.dailyTanks)
        return VStack(spacing: Gap.tight) {
            Text(Words.NightFeed.revealTitle)
                .font(Typo.title2.font)
                .foregroundStyle(Theme.primaryText)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("revealTitle")
            Text(Words.NightFeed.place(night: guest.night, spot: spot))
                .font(Typo.subheadline.font.monospacedDigit())
                .foregroundStyle(Theme.secondaryText)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private func picture(_ guest: NightGuest) -> some View {
        if let fish = guest.fish.flatMap({ Fish.named($0) }) {
            ZStack {
                if shown == nil {
                    FishShadow(fish: fish, size: Theme.Part.stampLarge)
                        .transition(.opacity)
                } else {
                    FishArt(fish: fish, size: Theme.Part.stampLarge)
                        .transition(appear)
                }
            }
            .frame(width: Theme.Part.stampLarge, height: Theme.Part.stampLarge)
            .padding(Gap.section)
            .background(Theme.tankWater, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
            .padding(.vertical, Gap.group)
            .accessibilityHidden(true)
        }
    }

    /// 彩色的那條小小長出來。
    private var appear: AnyTransition {
        reduceMotion ? .opacity : .scale(scale: Theme.Part.dexHatchScale).combined(with: .opacity)
    }

    @ViewBuilder
    private func result(_ shown: NightReveal) -> some View {
        VStack(spacing: Gap.tight) {
            Text(shown.fish.map { Words.AquariumDex.name($0) } ?? Words.NightFeed.nobody)
                .font(Typo.title2.font)
                .foregroundStyle(Theme.primaryText)
                .accessibilityIdentifier("revealName")
            if let fish = shown.fish {
                Text(Words.NightFeed.result(
                    shown, homeAt: AquariumParams.standard.homeAt, livesHere: model.aquarium.livesHere(fish)
                ))
                .font(Typo.headline.font.monospacedDigit())
                .foregroundStyle(Theme.accentStrong)
                .accessibilityIdentifier("revealTimes")
                Text(Words.AquariumDex.intro(fish))
                    .font(Typo.body.font)
                    .foregroundStyle(Theme.secondaryText)
                    .padding(.top, Gap.item)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        if let line = clueLine(shown) {
            VStack(alignment: .leading, spacing: Gap.tight) {
                Text(Words.NightFeed.newClue)
                    .font(Typo.footnote.font)
                    .foregroundStyle(Theme.secondaryText)
                Text(line)
                    .font(Typo.body.font)
                    .foregroundStyle(Theme.primaryText)
                    .accessibilityIdentifier("revealClue")
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
            .padding(.top, Gap.item)
        }
    }

    /// 這一晚補的線索：「海龜：旁邊要有珊瑚或海帶林」。
    private func clueLine(_ shown: NightReveal) -> String? {
        guard let id = shown.guest.clueFish, let key = shown.guest.clue, let fish = Fish.named(id) else { return nil }
        guard let wish = fish.wishes.first(where: { $0.key == key }) else { return nil }
        return Words.NightFeed.clue(fish, wish)
    }

    private var bottomBar: some View {
        Button {
            if hasMore {
                reveal()
            } else {
                dismiss()
            }
        } label: {
            ReconcileButtonLabel(title: hasMore ? Words.NightFeed.next : Words.ok)
        }
        .buttonStyle(.press)
        .accessibilityIdentifier("revealClose")
        .padding(.horizontal, Gap.screenMargin)
        .padding(.vertical, Gap.group)
        .background(Theme.background)
    }

    private func wait() async {
        guard shown == nil else { return }
        if !isStill { try? await Task.sleep(for: Self.pause) }
        guard !Task.isCancelled, shown == nil else { return }
        reveal()
    }

    /// 記進圖鑑，成功了才變成彩色。
    private func reveal() {
        guard !model.aquarium.guests.isEmpty else { return }
        guard let next = model.revealNight() else {
            Haptics.failed()
            saveFailed = true
            return
        }
        withAnimation(reduceMotion ? Motion.changeReduced : Motion.candyBack) { shown = next }
        let name: String = next.fish.map { Words.AquariumDex.name($0) } ?? Words.NightFeed.nobody
        UIAccessibility.post(notification: .announcement, argument: name)
    }
}
