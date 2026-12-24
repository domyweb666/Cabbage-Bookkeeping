import FinanceCore
import SwiftUI
import UIKit

extension Theme.Part {
    /// 揭曉的魚一顆像素畫幾點。三種大小都用同一個倍數（96、144、192），喊越低來的看起來越大。
    static let bidRevealScale = 3
    /// 揭曉時一起搬進來的寄居蟹畫多大。
    static let bidGuest: CGFloat = 64
}

/// 喊價揭曉（多米 2026-12-23）：先看到影子，過一下才知道魚有沒有留下來。
/// 打開只揭曉一次。減少動態、畫面測試時不等，直接是揭曉後的樣子。
struct BidRevealSheet: View {
    @Environment(LedgerModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 過完的那一週。揭曉後階段就變了，所以由外面帶進來。
    let bid: WeeklyBid
    let isLastWeek: Bool
    /// 接著喊這一週。關掉這個視窗、打開喊價視窗都由外面做。
    let onAgain: () -> Void

    @State private var shown: WeeklyBidReveal?
    @State private var hasAsked = false
    @State private var saveFailed = false

    /// 影子停多久才揭曉。
    private static let pause: Duration = .milliseconds(700)

    private var isStill: Bool { reduceMotion || AppConfig.current.inMemory }

    private var canBidAgain: Bool {
        if case .canBid = model.bidStage { return true }
        return false
    }

    var body: some View {
        ScrollView {
            VStack(spacing: Gap.group) {
                Text(Words.Bid.revealTitle(bid, isLastWeek: isLastWeek))
                    .font(Typo.headline.font.monospacedDigit())
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                picture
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
        .scrollBounceBehavior(.basedOnSize)
        .background(Theme.background.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if shown != nil {
                bottomBar
            }
        }
        .task { await wait() }
        .alert(Words.Failure.saveTitle, isPresented: $saveFailed) {
            Button(Words.ok, role: .cancel) { dismiss() }
        } message: {
            Text(Words.Bid.saveFailed)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    // MARK: - 魚

    /// 守住：本色、慢慢轉圈。沒守住：灰影。還沒揭曉、記得太少：跟缸裡一樣的影子。
    private var picture: some View {
        let id: String = shown?.result.fish ?? bid.group.fish(bid.level)
        let outcome: WeeklyBidOutcome? = shown?.result.outcome
        return ZStack {
            if outcome == .kept {
                BidFishArt(id: id, scale: Theme.Part.bidRevealScale, move: .spin)
                    .transition(appear)
            } else {
                BidFishArt(
                    id: id, scale: Theme.Part.bidRevealScale,
                    shade: outcome == .missed ? Theme.Aqua.stone : Theme.fishShadow, move: .wag
                )
                .transition(.opacity)
            }
        }
        .padding(Gap.section)
        .background(Theme.tankWater, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .padding(.vertical, Gap.group)
        .accessibilityHidden(true)
    }

    private var appear: AnyTransition {
        reduceMotion ? .opacity : .scale(scale: Theme.Part.dexHatchScale).combined(with: .opacity)
    }

    // MARK: - 結果

    /// 整塊合成一個元素，念 resultSpoken。
    private func result(_ shown: WeeklyBidReveal) -> some View {
        VStack(spacing: Gap.section) {
            VStack(spacing: Gap.item) {
                Text(Words.Bid.resultTitle(shown))
                    .font(Typo.title2.font)
                    .foregroundStyle(Theme.primaryText)
                if let times = Words.Bid.resultTimes(shown) {
                    Text(times)
                        .font(Typo.headline.font.monospacedDigit())
                        .foregroundStyle(Theme.accentStrong)
                }
                Text(Words.Bid.resultDetail(shown))
                    .font(Typo.body.font.monospacedDigit())
                    .foregroundStyle(Theme.secondaryText)
            }
            .fixedSize(horizontal: false, vertical: true)
            guests(shown)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Words.Bid.resultSpoken(shown))
        .accessibilityIdentifier("bidRevealResult")
    }

    /// 多來的藍鯨、搬進來的寄居蟹，這次有才畫。
    @ViewBuilder
    private func guests(_ shown: WeeklyBidReveal) -> some View {
        if let line = Words.Bid.bonus(shown), let whale = shown.result.bonusFish {
            guest(line) { BidFishArt(id: whale) }
        }
        if let line = Words.Bid.crab(shown), let crab = Fish.named("F02") {
            guest(line) { FishArt(fish: crab, size: Theme.Part.bidGuest) }
        }
    }

    /// 圖在左、字在右；字放很大時上下排。
    private func guest<Art: View>(_ line: String, @ViewBuilder art: () -> Art) -> some View {
        let isLarge: Bool = typeSize.isAccessibilitySize
        let layout: AnyLayout = isLarge
            ? AnyLayout(VStackLayout(spacing: Gap.group))
            : AnyLayout(HStackLayout(spacing: Gap.group))
        return layout {
            art()
            Text(line)
                .font(Typo.body.font.monospacedDigit())
                .foregroundStyle(Theme.primaryText)
                .multilineTextAlignment(isLarge ? .center : .leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: isLarge ? .center : .leading)
        }
        .card()
    }

    // MARK: - 底部

    /// 能接著喊才放兩顆。字放大到一排放不下時改成上下排。
    private var bottomBar: some View {
        Group {
            if canBidAgain {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Gap.group) {
                        laterButton
                        againButton
                    }
                    VStack(spacing: Gap.item) {
                        againButton
                        laterButton
                    }
                }
            } else {
                Button {
                    dismiss()
                } label: {
                    ReconcileButtonLabel(title: Words.ok)
                }
                .buttonStyle(.press)
                .accessibilityIdentifier("bidRevealOk")
            }
        }
        .padding(.horizontal, Gap.screenMargin)
        .padding(.vertical, Gap.group)
        .background(Theme.background)
    }

    private var againButton: some View {
        Button(action: onAgain) {
            ReconcileButtonLabel(title: Words.Bid.again)
        }
        .buttonStyle(.press)
        .accessibilityIdentifier("bidRevealAgain")
    }

    private var laterButton: some View {
        Button {
            dismiss()
        } label: {
            AquariumSideLabel(title: Words.Bid.later)
        }
        .buttonStyle(.press)
        .accessibilityIdentifier("bidRevealLater")
    }

    // MARK: - 揭曉

    private func wait() async {
        guard !hasAsked else { return }
        if !isStill { try? await Task.sleep(for: Self.pause) }
        guard !Task.isCancelled, !hasAsked else { return }
        reveal()
    }

    /// 存成了才換成結果。震動在 revealBid 裡面。
    private func reveal() {
        hasAsked = true
        guard let next = model.revealBid() else {
            saveFailed = true
            return
        }
        withAnimation(reduceMotion ? Motion.changeReduced : Motion.candyBack) { shown = next }
        UIAccessibility.post(notification: .announcement, argument: Words.Bid.resultSpoken(next))
    }
}
