import FinanceCore
import SwiftUI

/// 收藏：從館右上推進來。魚（圖鑑、記帳小魚、造景）和貼紙（以前叫成就）同一頁，最上面切換。
struct CollectionView: View {
    private enum Tab: Hashable {
        case fish, stickers
    }

    @State private var tab = Tab.fish

    private var center: AchievementCenter { .shared }

    var body: some View {
        content
            .safeAreaInset(edge: .top, spacing: 0) { tabs }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle(Words.MuseumHall.dex)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
    }

    @ViewBuilder private var content: some View {
        switch tab {
        case .fish: MuseumDexView()
        case .stickers: AchievementsContent()
        }
    }

    private var tabs: some View {
        HStack(spacing: Gap.tight) {
            cell(.fish, title: Words.MuseumNeeds.fishTab, hasNew: false, id: "collection-tab-fish")
            cell(
                .stickers, title: Words.Achievements.title, hasNew: center.hasFresh, id: "collection-tab-stickers"
            )
        }
        .padding(Gap.tight)
        .background(Theme.card, in: Capsule())
        .padding(.horizontal, Gap.screenMargin)
        .padding(.vertical, Gap.item)
        .background(Theme.background)
    }

    /// 有新拿到、還沒看過的貼紙時，那一格多一個小紅點。
    private func cell(_ target: Tab, title: String, hasNew: Bool, id: String) -> some View {
        let isOn = target == tab
        return Button {
            guard !isOn else { return }
            Haptics.selected()
            tab = target
        } label: {
            HStack(spacing: Gap.tight) {
                Text(title)
                    .font(Typo.subheadline.font.weight(.semibold))
                    .foregroundStyle(isOn ? Theme.onAccentSoft : Theme.secondaryText)
                if hasNew { AchievementDot() }
            }
            .frame(maxWidth: .infinity, minHeight: Metric.touch)
            .background(isOn ? Theme.accentSoft : Theme.card, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(hasNew ? "\(title)，\(Words.Achievements.hasNew)" : title)
        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : [.isButton])
        .accessibilityIdentifier(id)
    }
}
