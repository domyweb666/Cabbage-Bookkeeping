import SwiftUI
import VeggieKit

/// 多米的其他 app：點了開 App Store。清單用 VeggieKit 內建的，
/// 頁面自己畫，因為套件那一頁的標題寫死「蔬菜家族」（多米 2026-12-24 換掉）。
struct OtherAppsView: View {
    let apps: [VeggieApp]

    var body: some View {
        DomyPage(background: Theme.background, bottomInset: 0) {
            VStack(spacing: 0) {
                ForEach(apps) { app in
                    if app.id != apps.first?.id {
                        RowDivider()
                    }
                    if let link = app.link {
                        Link(destination: link) { row(app) }
                            .buttonStyle(.row)
                    }
                }
            }
            .padding(.horizontal, Gap.cardPad)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        }
        .navigationTitle(Words.Settings.otherApps)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ app: VeggieApp) -> some View {
        HStack(spacing: Gap.group) {
            VStack(alignment: .leading, spacing: Gap.tight) {
                Text(app.name)
                    .font(Typo.headline.font)
                    .foregroundStyle(Theme.primaryText)
                Text(app.tagline)
                    .font(Typo.subheadline.font)
                    .foregroundStyle(Theme.secondaryText)
            }
            Spacer()
            Text(VeggieText.get)
                .font(Typo.body.font)
                .foregroundStyle(Theme.accentStrong)
        }
        .frame(minHeight: Metric.row)
        .padding(.vertical, Gap.item)
        .contentShape(Rectangle())
    }
}
