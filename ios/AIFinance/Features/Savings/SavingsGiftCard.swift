import FinanceCore
import SwiftUI
import UIKit

// 存錢存到了送一條魚，升起一張小卡說一聲（多米 2026-12-25）。樣子照記帳小魚那張小卡（SmallFishMetCard）。
// 魚什麼時候送、送哪一種：LedgerModel+SavingsGift.swift、FinanceCore 的 MuseumSavings.swift。

extension Theme.Part {
    /// 小卡升起來的高度（字放很大時改用半頁）。比記帳小魚那張多一行小字。
    static let savingsGiftCardHeight: CGFloat = 320
}

/// 小卡要說的：哪一條魚、另外還有幾條。
struct SavingsGiftNews: Identifiable, Hashable {
    /// MuseumFish.id
    let fish: String
    let more: Int

    var id: String { "\(fish)-\(more)" }
}

struct SavingsGiftCard: View {
    let news: SavingsGiftNews

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    /// 字放很大時小卡的高度不夠，改成半頁、可以拉到全頁。
    private var detents: Set<PresentationDetent> {
        if typeSize.isAccessibilitySize { return [.medium, .large] }
        return [.height(Theme.Part.savingsGiftCardHeight)]
    }

    private var words: some View {
        VStack(spacing: Gap.group) {
            if let fish = Fish.named(news.fish) {
                FishArt(fish: fish, size: Theme.Part.smallFishCard)
            }
            VStack(spacing: Gap.item) {
                Text(Words.SavingMore.giftTitle(Words.Museum.fish(news.fish)))
                    .font(Typo.title2.font)
                    .foregroundStyle(Theme.primaryText)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("savingsGiftTitle")
                Text(Words.SavingMore.giftNote(more: news.more))
                    .font(Typo.footnote.font)
                    .foregroundStyle(Theme.secondaryText)
                    .accessibilityIdentifier("savingsGiftNote")
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, Gap.screenMargin)
        .padding(.top, Gap.screenMargin)
        .padding(.bottom, Gap.group)
    }

    var body: some View {
        // 放得下就上下置中；放不下（字放大）才改成可以捲。
        ViewThatFits(in: .vertical) {
            words
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            ScrollView {
                words
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(Theme.background.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button {
                dismiss()
            } label: {
                ReconcileButtonLabel(title: Words.ok)
            }
            .buttonStyle(.press)
            .accessibilityIdentifier("savingsGiftOK")
            .padding(.horizontal, Gap.screenMargin)
            .padding(.vertical, Gap.group)
            .background(Theme.background)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("savingsGiftCard")
        .presentationDetents(detents)
        .presentationDragIndicator(.visible)
    }
}

extension View {
    /// 掛在最外層（跟 smallFishHost 同一層）：存到了、魚送出去之後，等視窗都收了升起一張小卡。
    func savingsGiftHost() -> some View {
        SavingsGiftHost(content: self)
    }
}

/// 多久看一次視窗收了沒（十億分之一秒）。故意跟記帳小魚那張錯開，兩張不會同一刻一起升。
/// 放在外面：泛型的型別裡不能有 static let。
private let savingsGiftPollNanoseconds: UInt64 = 650_000_000

/// 小卡什麼時候出來。排隊的方法跟記帳小魚那張同一套：
/// 有視窗開著就等它收了才出；成就橫幅、記帳小魚的小卡正要出來就讓它們先。
private struct SavingsGiftHost<Content: View>: View {
    let content: Content

    @State private var shown: SavingsGiftNews?

    private var gifts: SavingsGifts { .shared }

    var body: some View {
        content
            // 有新送的（pendingSerial 變了）才重新跑；正在等的那一次會被取消，換新的接手。
            .task(id: gifts.pendingSerial) {
                await showPending()
            }
            .sheet(item: $shown) { news in
                SavingsGiftCard(news: news)
            }
    }

    private func showPending() async {
        guard !gifts.pending.isEmpty else { return }
        // 先等一下再看：按「記下」的那一刻視窗才正要收，等它收完。
        repeat {
            try? await Task.sleep(nanoseconds: savingsGiftPollNanoseconds)
            if Task.isCancelled { return }
        } while Self.hasPresentedScreen || othersGoFirst
        let fish = gifts.takePending()
        // 等的時候水族館被關掉了就不跳（魚照樣收著）。
        guard let first = fish.first, MuseumLayer.isOn else { return }
        Haptics.selected()
        shown = SavingsGiftNews(fish: first, more: fish.count - 1)
    }

    private var othersGoFirst: Bool {
        !AchievementCenter.shared.pending.isEmpty || SmallFishDex.shared.pending != nil
    }

    /// 現在有沒有彈出來的畫面（跟成就橫幅、記帳小魚的小卡看的是同一件事）。
    private static var hasPresentedScreen: Bool {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .contains { $0.rootViewController?.presentedViewController != nil }
    }
}
