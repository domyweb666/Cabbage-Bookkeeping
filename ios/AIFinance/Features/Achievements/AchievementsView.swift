import FinanceCore
import SwiftUI
import VeggieKit

/// 成就頁（多米 2026-12-15）：上面一句拿到幾個，下面照分類分區的格子，一排三個（字放很大時兩個）。
/// 沒拿到的是灰色剪影，累積型外面一圈進度環；秘密的沒拿到時名稱是「？？？」。點一個出詳情。
/// 從設定頁推進來；點橫幅時是從下面滑上來的視窗（showsClose 給「完成」）。
struct AchievementsView: View {
    var showsClose = false

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.dismiss) private var dismiss

    @State private var detail: Achievement?

    private var center: AchievementCenter { .shared }

    private var columns: [GridItem] {
        let count = typeSize.isAccessibilitySize ? 2 : 3
        return Array(repeating: GridItem(.flexible(), spacing: Gap.group, alignment: .top), count: count)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Gap.section) {
                summary
                ForEach(Achievement.Category.allCases, id: \.self) { category in
                    section(category)
                }
            }
            .padding(Gap.screenMargin)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle(Words.Achievements.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                if showsClose {
                    Button(Words.done) { dismiss() }
                        .accessibilityIdentifier("achievementsDone")
                }
            }
        }
        .sheet(item: $detail) { AchievementDetailView(achievement: $0) }
        // 離開這一頁就當作都看過了，小紅點收掉。不用一個一個點開。
        .onDisappear {
            center.markAllSeen()
        }
    }

    private var summary: some View {
        let got = center.unlockedCount
        let total = Achievement.all.count
        return VStack(alignment: .leading, spacing: Gap.item) {
            Text(Words.Achievements.summary(got, of: total))
                .font(Typo.title2.font)
                .foregroundStyle(Theme.primaryText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("achievementsSummary")
            ProgressView(value: Double(got), total: Double(max(1, total)))
                .tint(Theme.accent)
                .accessibilityHidden(true)
            Text(Words.Achievements.pageHint)
                .font(Typo.footnote.font)
                .foregroundStyle(Theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// 一個分類：標題、拿到幾個，下面一張卡放格子。
    private func section(_ category: Achievement.Category) -> some View {
        let items = Achievement.of(category)
        let got = items.filter { center.isUnlocked($0) }.count
        return VStack(alignment: .leading, spacing: Gap.item) {
            HStack(alignment: .firstTextBaseline, spacing: Gap.item) {
                Text(Words.Achievements.categoryTitle(category))
                    .font(Typo.title3.font)
                    .foregroundStyle(Theme.primaryText)
                    .accessibilityAddTraits(.isHeader)
                // 字放很大時標題那一行放不下，小字先不放。
                if !typeSize.isAccessibilitySize {
                    Text(Words.Achievements.categorySubtitle(category))
                        .font(Typo.footnote.font)
                        .foregroundStyle(Theme.secondaryText)
                }
                Spacer(minLength: Gap.item)
                Text(Words.Achievements.score(got, of: items.count))
                    .font(Typo.footnote.font.monospacedDigit())
                    .foregroundStyle(Theme.secondaryText)
            }
            LazyVGrid(columns: columns, spacing: Gap.cardPad) {
                ForEach(items) { achievement in
                    cell(achievement)
                }
            }
            .frame(maxWidth: .infinity)
            .card()
        }
    }

    /// 一格：圖章和名稱。新拿到還沒看過的，圖章右上角一個小紅點。
    private func cell(_ achievement: Achievement) -> some View {
        let day = center.day(achievement)
        let earned = day != nil
        let isNew = center.fresh.contains(achievement.id)
        let spoken = Words.Achievements.spoken(
            achievement, day: day, progress: center.progress(achievement), isNew: isNew
        )
        return Button {
            detail = achievement
        } label: {
            VStack(spacing: Gap.item) {
                AchievementBadge(achievement: achievement, earned: earned, ring: center.ring(achievement))
                    .overlay(alignment: .topTrailing) {
                        if isNew {
                            AchievementDot()
                        }
                    }
                Text(Words.Achievements.shownName(achievement, earned: earned))
                    .font(Typo.footnote.font)
                    .foregroundStyle(earned ? Theme.primaryText : Theme.secondaryText)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: Metric.touch, alignment: .top)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("achievement_\(achievement.id)")
    }
}

/// 設定頁「記帳」那一區的一列：成就，右邊寫「10／25」，有新拿到還沒看過的多一個小紅點。點了進成就頁。
/// 左半邊用 VeggieRow（圖示和名稱跟別列對齊）；它的右邊放不了小紅點，所以右半邊自己排，間距照它的。
struct AchievementsEntry: View {
    private var center: AchievementCenter { .shared }

    var body: some View {
        let score = Words.Achievements.score(center.unlockedCount, of: Achievement.all.count)
        NavigationLink {
            AchievementsView()
        } label: {
            HStack(spacing: Gap.group) {
                VeggieRow(icon: "rosette", title: Words.Achievements.title)
                HStack(spacing: Gap.item) {
                    if center.hasFresh {
                        AchievementDot()
                    }
                    Text(score)
                        .font(Typo.body.font.monospacedDigit())
                        .foregroundStyle(Theme.secondaryText)
                }
                Image(systemName: "chevron.right")
                    .font(Typo.footnote.font.weight(.semibold))
                    .foregroundStyle(Theme.tertiaryText)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.row)
        .accessibilityLabel(Words.Achievements.rowSpoken(score: score, hasNew: center.hasFresh))
        .accessibilityIdentifier("achievementsRow")
    }
}

/// 點一個成就出來的詳情（中等高度的視窗）：大圖章、名稱、條件，下面是拿到的日期或現在數到哪。
struct AchievementDetailView: View {
    let achievement: Achievement

    @Environment(\.dismiss) private var dismiss

    private var center: AchievementCenter { .shared }

    var body: some View {
        let day = center.day(achievement)
        let earned = day != nil
        ScrollView {
            VStack(spacing: Gap.group) {
                AchievementBadge(
                    achievement: achievement, earned: earned, ring: center.ring(achievement),
                    size: Theme.Part.stampLarge
                )
                .padding(.bottom, Gap.group)
                Text(Words.Achievements.shownName(achievement, earned: earned))
                    .font(Typo.title2.font)
                    .foregroundStyle(Theme.primaryText)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("achievementName")
                Text(Words.Achievements.shownCondition(achievement, earned: earned))
                    .font(Typo.body.font)
                    .foregroundStyle(Theme.secondaryText)
                    .accessibilityIdentifier("achievementCondition")
                Text(status(day: day))
                    .font(Typo.subheadline.font.monospacedDigit())
                    .foregroundStyle(earned ? Theme.accentStrong : Theme.secondaryText)
                    .accessibilityIdentifier("achievementStatus")
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, Gap.screenMargin)
            .padding(.top, Gap.pageTop)
            .padding(.bottom, Gap.section)
        }
        .background(Theme.background.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button {
                dismiss()
            } label: {
                Text(Words.close)
                    .frame(maxWidth: .infinity, minHeight: Metric.button)
                    .primaryFill()
                    .clipShape(Capsule())
            }
            .buttonStyle(.press)
            .accessibilityIdentifier("achievementClose")
            .padding(.horizontal, Gap.screenMargin)
            .padding(.vertical, Gap.group)
            .background(Theme.background)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    /// 「2026/11/25 拿到」「244／500 筆」「還沒拿到」。秘密的沒拿到時不寫數到哪。
    private func status(day: String?) -> String {
        if let day { return Words.Achievements.earned(on: day) }
        if achievement.isCumulative, !achievement.secret {
            return Words.Achievements.count(center.progress(achievement), of: achievement)
        }
        return Words.Achievements.notYet
    }
}
