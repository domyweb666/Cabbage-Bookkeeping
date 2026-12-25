import FinanceCore
import SwiftUI

/// 收藏：從館右上推進來。最上面一列進成就，下面是魚和造景（MuseumDexView）。
struct CollectionView: View {
    var body: some View {
        MuseumDexView()
            .safeAreaInset(edge: .top, spacing: 0) { achievementsRow }
            .navigationTitle(Words.MuseumHall.dex)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
    }

    private var achievementsRow: some View {
        let center = AchievementCenter.shared
        let score = Words.Achievements.score(center.unlockedCount, of: Achievement.all.count)
        return NavigationLink {
            AchievementsView()
        } label: {
            HStack(spacing: Gap.item) {
                Text(Words.Achievements.title)
                    .font(Typo.headline.font)
                    .foregroundStyle(Theme.primaryText)
                if center.hasFresh { AchievementDot() }
                Spacer(minLength: Gap.item)
                Text(score)
                    .font(Typo.subheadline.font.monospacedDigit())
                    .foregroundStyle(Theme.secondaryText)
                Image(systemName: "chevron.right")
                    .font(Typo.footnote.font)
                    .foregroundStyle(Theme.secondaryText)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Words.Achievements.rowSpoken(score: score, hasNew: center.hasFresh))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("collection-achievements")
        .padding(.horizontal, Gap.screenMargin)
        .padding(.vertical, Gap.item)
        .background(Theme.background)
    }
}
