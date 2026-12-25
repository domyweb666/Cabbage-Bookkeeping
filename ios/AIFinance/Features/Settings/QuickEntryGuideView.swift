import SwiftUI

/// 教人把「記一筆」放到鎖定畫面、控制中心、動作按鈕。只有字，不改任何設定。
/// 從設定頁推進來，用外面那個 NavigationStack。
struct QuickEntryGuideView: View {
    var body: some View {
        DomyPage(background: Theme.background, bottomInset: 0) {
            Text(Words.QuickEntry.intro)
                .font(Typo.body.font)
                .foregroundStyle(Theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            GuideCard(
                title: Words.QuickEntry.lockTitle, steps: Words.QuickEntry.lockSteps, note: Words.QuickEntry.lockNote
            )
            // 控制中心能放別的 app 的按鈕是 iOS 18 才有的。
            if #available(iOS 18.0, *) {
                GuideCard(title: Words.QuickEntry.controlTitle, steps: Words.QuickEntry.controlSteps, note: nil)
            }
            GuideCard(
                title: Words.QuickEntry.actionTitle, steps: Words.QuickEntry.actionSteps,
                note: Words.QuickEntry.actionNote
            )
        }
        .navigationTitle(Words.QuickEntry.title)
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("quickEntryGuide")
    }
}

/// 一個地方一張卡：標題、照順序的幾步、最下面一句補充。
private struct GuideCard: View {
    let title: String
    let steps: [String]
    let note: String?

    var body: some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            RowCard(title) {
                VStack(alignment: .leading, spacing: Gap.group) {
                    ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                        HStack(alignment: .firstTextBaseline, spacing: Gap.item) {
                            Text("\(index + 1).")
                                .font(Typo.body.font.monospacedDigit())
                                .foregroundStyle(Theme.accentStrong)
                            Text(step)
                                .font(Typo.body.font)
                                .foregroundStyle(Theme.primaryText)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, Gap.cardPad)
            }
            if let note {
                Text(note)
                    .font(Typo.footnote.font)
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
