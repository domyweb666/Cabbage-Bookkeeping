import FinanceCore
import SwiftUI

// 成就（多米 2026-12-10）。這個檔的畫面只認得 FinanceCore 的 Achievement，不認得記帳，
// 其他蔬菜 app 要加成就時可以整份搬去用（或之後一起放進 VeggieKit），規則換成自己的就好。

/// 成就的內容：上面拿到幾個，下面一格一個，鎖著的灰色、帶進度。不含捲動和標題，放進哪一頁都行。
struct AchievementsView: View {
    let items: [Achievement]

    private let columns = Array(repeating: GridItem(.flexible(), spacing: Gap.group), count: 3)

    var body: some View {
        VStack(alignment: .leading, spacing: Gap.section) {
            Text(Words.Achievements.summary(AchievementProgress.unlockedCount(items), of: items.count))
                .font(Typo.headline.font)
                .foregroundStyle(Theme.primaryText)
                .accessibilityIdentifier("achievementSummary")
            LazyVGrid(columns: columns, spacing: Gap.section) {
                ForEach(items) { AchievementBadge(item: $0) }
            }
        }
    }
}

/// 側邊選單裡的「成就」那一頁。
struct AchievementsPage: View {
    @Environment(LedgerModel.self) private var model

    var body: some View {
        MenuPage(Words.Menu.achievements) {
            AchievementsView(items: model.achievements)
        }
    }
}

/// 一個成就的格子。
struct AchievementBadge: View {
    let item: Achievement

    var body: some View {
        VStack(spacing: Gap.item) {
            Image(systemName: item.icon)
                .font(Typo.title2.font)
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                .foregroundStyle(item.isUnlocked ? Theme.onAccent : Theme.tertiaryText)
                .frame(width: AchievementSize.badge, height: AchievementSize.badge)
                .background(item.isUnlocked ? Theme.accent : Theme.disabled, in: Circle())
                .overlay {
                    // 鎖著的外面一圈畫進度。
                    if !item.isUnlocked, item.progress > 0 {
                        Circle()
                            .trim(from: 0, to: item.fraction)
                            .stroke(Theme.accent, style: StrokeStyle(lineWidth: AchievementSize.ring, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                            .padding(-AchievementSize.ring)
                    }
                }
            Text(item.title)
                .font(Typo.footnote.font.weight(.semibold))
                .foregroundStyle(item.isUnlocked ? Theme.primaryText : Theme.secondaryText)
                .multilineTextAlignment(.center)
                .lineLimit(2)
            Text(item.isUnlocked ? Words.Achievements.unlocked : Words.Achievements.progress(item))
                .font(Typo.caption.font.monospacedDigit())
                .foregroundStyle(Theme.secondaryText)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Words.Achievements.spoken(item))
        .accessibilityIdentifier("achievement_\(item.id)")
    }
}

/// 剛拿到的成就。全 app 一個，記下之後檢查，有新的就跳出來。
@MainActor
@Observable
final class AchievementCenter {
    static let shared = AchievementCenter()

    /// 正在慶祝的那一個。
    private(set) var current: Achievement?
    /// 一次拿到好幾個時排隊。
    @ObservationIgnored private var queue: [Achievement] = []

    /// 跟看過的比，有新拿到的就排進去。第一次檢查只記下已經拿到的，不慶祝。
    func check(_ items: [Achievement]) {
        guard AppConfig.current.showsAchievements else { return }
        let unlocked = Set(items.filter(\.isUnlocked).map(\.id))
        guard let seen = AchievementSeen.ids else {
            AchievementSeen.ids = unlocked
            return
        }
        let fresh = AchievementProgress.newlyUnlocked(items, seen: seen)
        guard !fresh.isEmpty else { return }
        AchievementSeen.ids = seen.union(fresh.map(\.id))
        queue += fresh
        if current == nil { showNext() }
    }

    func dismiss() {
        showNext()
    }

    private func showNext() {
        current = queue.isEmpty ? nil : queue.removeFirst()
        guard let shown = current else { return }
        Haptics.saved()
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(AchievementSize.showSeconds))
            if self?.current == shown { self?.dismiss() }
        }
    }
}

/// 拿到新成就時從上面滑下來的小卡。點一下收掉。
private struct AchievementBanner: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let center = AchievementCenter.shared

    func body(content: Content) -> some View {
        content.overlay(alignment: .top) {
            if let item = center.current {
                Button { center.dismiss() } label: {
                    HStack(spacing: Gap.group) {
                        Image(systemName: item.icon)
                            .font(Typo.title3.font)
                            .foregroundStyle(Theme.onAccent)
                            .frame(width: AchievementSize.bannerIcon, height: AchievementSize.bannerIcon)
                            .background(Theme.accent, in: Circle())
                        VStack(alignment: .leading, spacing: Gap.tight) {
                            Text(Words.Achievements.new)
                                .font(Typo.caption.font.weight(.semibold))
                                .foregroundStyle(Theme.accent)
                            Text(item.title)
                                .font(Typo.headline.font)
                                .foregroundStyle(Theme.primaryText)
                            Text(item.detail)
                                .font(Typo.footnote.font)
                                .foregroundStyle(Theme.secondaryText)
                                .lineLimit(2)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(Gap.cardPad)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
                    .shadow(color: .black.opacity(AchievementSize.shadow), radius: Gap.group, y: Gap.tight)
                }
                .buttonStyle(.press)
                .padding(.horizontal, Gap.screenMargin)
                .padding(.top, Gap.item)
                .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                .accessibilityIdentifier("achievementBanner")
            }
        }
        .animation(reduceMotion ? nil : Motion.change, value: center.current)
    }
}

extension View {
    /// 放在會停留的畫面最外層：拿到新成就時跳出小卡。
    func achievementBanner() -> some View {
        modifier(AchievementBanner())
    }
}

/// 成就畫面的尺寸，只有這個檔用。
private enum AchievementSize {
    static let badge: CGFloat = 64
    static let ring: CGFloat = 3
    static let bannerIcon: CGFloat = 44
    static let shadow: Double = 0.12
    static let showSeconds: Double = 3.5
}
