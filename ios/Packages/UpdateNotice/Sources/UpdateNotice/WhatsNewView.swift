#if canImport(UIKit)
import SwiftUI

/// 「新功能」：更新完第一次打開出現一次。標題、哪一版、幾條短句，下面一顆「知道了」。
struct WhatsNewView: View {
    let appName: String
    let version: String
    let lines: [String]
    let style: UpdateNoticeStyle

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: UpdateNoticeMetric.gapL) {
                VStack(alignment: .leading, spacing: UpdateNoticeMetric.gapXS) {
                    Text(UpdateNoticeText.whatsNewTitle)
                        .font(style.titleFont)
                        .foregroundStyle(style.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("whatsNewTitle")
                    Text(UpdateNoticeText.whatsNewVersion(appName: appName, version: version))
                        .font(style.footnoteFont)
                        .foregroundStyle(style.textSecondary)
                        .accessibilityIdentifier("whatsNewVersion")
                }
                VStack(alignment: .leading, spacing: UpdateNoticeMetric.gapM) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                        HStack(alignment: .firstTextBaseline, spacing: UpdateNoticeMetric.gapS) {
                            Text(verbatim: "•")
                                .font(style.bodyFont)
                                .foregroundStyle(style.accent)
                                .accessibilityHidden(true)
                            Text(line)
                                .font(style.bodyFont)
                                .foregroundStyle(style.textPrimary)
                                .accessibilityIdentifier("whatsNewLine")
                        }
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(UpdateNoticeMetric.gapL)
                .background(style.surface, in: RoundedRectangle(cornerRadius: style.cardRadius, style: .continuous))
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, UpdateNoticeMetric.margin)
            .padding(.top, UpdateNoticeMetric.sheetTop)
            .padding(.bottom, UpdateNoticeMetric.gapXL)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(style.canvas.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            UpdateNoticePrimaryButton(title: UpdateNoticeText.gotIt, style: style, identifier: "whatsNewDone") {
                dismiss()
            }
            .padding(.horizontal, UpdateNoticeMetric.margin)
            .padding(.vertical, UpdateNoticeMetric.gapM)
            .background(style.canvas)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}
#endif
