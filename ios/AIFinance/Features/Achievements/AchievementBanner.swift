import FinanceCore
import SwiftUI
import UIKit

/// 拿到成就時從上面滑下來的一條（多米 2026-12-15）：圖章＋「拿到成就：名稱」。
/// 好幾個一起拿到合成一條「拿到 3 個成就」，不連跳。幾秒後自己收，點了去成就頁。不發通知、不蓋整頁。
struct AchievementBanner: View {
    let achievements: [Achievement]
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: Gap.group) {
                if let first = achievements.first {
                    AchievementBadge(achievement: first, earned: true, size: Theme.Part.stampSmall)
                }
                VStack(alignment: .leading, spacing: Gap.tight) {
                    Text(Words.Achievements.bannerTitle(achievements))
                        .font(Typo.headline.font)
                        .foregroundStyle(Theme.primaryText)
                        .accessibilityIdentifier("achievementBannerTitle")
                    Text(Words.Achievements.bannerHint)
                        .font(Typo.footnote.font)
                        .foregroundStyle(Theme.secondaryText)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: Gap.item)
                Image(systemName: "chevron.right")
                    .font(Typo.footnote.font.weight(.semibold))
                    .foregroundStyle(Theme.tertiaryText)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, Gap.cardPad)
            .padding(.vertical, Gap.rowPadV)
            .frame(maxWidth: .infinity, minHeight: Metric.touch, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
            // 跟底部的提示條同一套：浮在內容上面，白卡疊白卡時靠細線和陰影分出來（深色時陰影看不到，靠細線）。
            .overlay {
                RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                    .strokeBorder(Theme.separator, lineWidth: Metric.hairline)
            }
            .shadow(
                color: DomyTokens.Neutral.shadow.opacity(DomyTokens.Elevation.level2.opacity),
                radius: DomyTokens.Elevation.level2.radius,
                y: DomyTokens.Elevation.level2.y
            )
            .contentShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Words.Achievements.bannerTitle(achievements))
        .accessibilityHint(Words.Achievements.bannerHint)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("achievementBanner")
    }
}

extension View {
    /// 掛在最外層（RootView）：開 app 時算一次成就、資料變了再算，拿到時從上面滑下橫幅。
    /// 要包在 .environment(model) 裡面，這裡要讀 LedgerModel。
    func achievementsHost() -> some View {
        AchievementsHost(content: self)
    }
}

/// 多久看一次視窗收了沒（十億分之一秒）。不是動畫，所以不放 Motion。
/// 放在外面：泛型的型別裡不能有 static let。
private let achievementPollNanoseconds: UInt64 = 400_000_000

/// 橫幅放哪、什麼時候出來。
/// 有視窗開著（記一筆、新增帳本、分享面板、確認框）就等它收了再出現：橫幅畫在最外層，視窗會蓋住它，
/// 而且人正在填東西時不該被打斷。減少動態打開時改成淡入淡出。
private struct AchievementsHost<Content: View>: View {
    let content: Content

    @Environment(LedgerModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 現在滑出來的那一條。空的就是沒有。
    @State private var shown: [Achievement] = []
    @State private var showPage = false

    private var center: AchievementCenter { .shared }

    private var motion: Animation { reduceMotion ? Motion.changeReduced : Motion.banner }

    private var slide: AnyTransition {
        reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity)
    }

    var body: some View {
        content
            .overlay(alignment: .top) {
                if !shown.isEmpty {
                    AchievementBanner(achievements: shown, onTap: open)
                        .padding(.horizontal, Gap.screenMargin)
                        .padding(.top, Gap.item)
                        .transition(slide)
                }
            }
            .onAppear {
                center.start(model)
            }
            // 有新的要說（pendingSerial 變了）才重新跑；正在等的那一次會被取消，換新的接手。
            .task(id: center.pendingSerial) {
                await showPending()
            }
            // 點橫幅：成就頁從下面滑上來。分頁停在原本那頁，看完關掉就回到剛才在做的事。
            .sheet(isPresented: $showPage) {
                NavigationStack {
                    AchievementsView(showsClose: true)
                }
                .tint(Theme.accent)
            }
    }

    private func showPending() async {
        guard !center.pending.isEmpty else { return }
        // 先等一下再看：按「記下」的那一刻視窗才正要收，等它收完。
        repeat {
            try? await Task.sleep(nanoseconds: achievementPollNanoseconds)
            if Task.isCancelled { return }
        } while Self.hasPresentedScreen
        let batch = center.takePending()
        guard !batch.isEmpty else { return }
        Haptics.selected()
        UIAccessibility.post(notification: .announcement, argument: Words.Achievements.bannerTitle(batch))
        withAnimation(motion) {
            shown = batch
        }
        // 停留的時間跟底部提示條一樣（畫面測試帶 -slowToast 時一起拉長）。
        try? await Task.sleep(nanoseconds: AppConfig.current.toastSeconds * 1_000_000_000)
        // 被取消代表又有新的要說，這一條留著，等新的那一次換掉它。
        if Task.isCancelled { return }
        withAnimation(motion) {
            shown = []
        }
    }

    private func open() {
        withAnimation(motion) {
            shown = []
        }
        showPage = true
    }

    /// 現在有沒有彈出來的畫面（跟 RootView 開記一筆前看的是同一件事）。
    private static var hasPresentedScreen: Bool {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .contains { $0.rootViewController?.presentedViewController != nil }
    }
}
