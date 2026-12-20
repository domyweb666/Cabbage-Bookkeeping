#if canImport(UIKit)
import SwiftUI

/// 「有新版本」：從下面升起來的小視窗，高度跟著內容。
/// 右上角的叉、「之後再說」、往下滑都能關；按「前往 App Store」開 App Store 的頁面。
struct UpdatePromptView: View {
    let appName: String
    let version: String
    let url: URL
    let style: UpdateNoticeStyle

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var height = UpdateNoticeMetric.promptHeight

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: UpdateNoticeMetric.gapL) {
                HStack(alignment: .top, spacing: UpdateNoticeMetric.gapM) {
                    VStack(alignment: .leading, spacing: UpdateNoticeMetric.gapS) {
                        Text(UpdateNoticeText.promptTitle)
                            .font(style.titleFont)
                            .foregroundStyle(style.textPrimary)
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityIdentifier("updatePromptTitle")
                        Text(UpdateNoticeText.promptMessage(appName: appName, version: version))
                            .font(style.bodyFont)
                            .foregroundStyle(style.textSecondary)
                            .accessibilityIdentifier("updatePromptMessage")
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    closeButton
                }
                VStack(spacing: UpdateNoticeMetric.gapXS) {
                    UpdateNoticePrimaryButton(
                        title: UpdateNoticeText.goToStore, style: style, identifier: "updatePromptStore"
                    ) {
                        openURL(url)
                        dismiss()
                    }
                    Button {
                        dismiss()
                    } label: {
                        Text(UpdateNoticeText.later)
                            .font(style.buttonFont)
                            .foregroundStyle(style.accent)
                            .frame(maxWidth: .infinity, minHeight: UpdateNoticeMetric.touch)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(UpdateNoticePressStyle())
                    .accessibilityIdentifier("updatePromptLater")
                }
            }
            .padding(.horizontal, UpdateNoticeMetric.margin)
            .padding(.top, UpdateNoticeMetric.sheetTop)
            .padding(.bottom, UpdateNoticeMetric.gapS)
            .frame(maxWidth: .infinity, alignment: .leading)
            // 量內容多高，視窗就開多高；字很大、放不下時視窗開到最高，裡面可以捲。
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.size.height
            } action: { newHeight in
                height = newHeight
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(style.canvas.ignoresSafeArea())
        .presentationDetents([.height(height)])
        .presentationDragIndicator(.visible)
    }

    private var closeButton: some View {
        Button {
            dismiss()
        } label: {
            Image(systemName: "xmark")
                .font(style.footnoteFont.weight(.semibold))
                .foregroundStyle(style.textSecondary)
                .frame(width: UpdateNoticeMetric.touch, height: UpdateNoticeMetric.touch)
                .background(style.surface, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(UpdateNoticePressStyle())
        .accessibilityLabel(UpdateNoticeText.close)
        .accessibilityIdentifier("updatePromptClose")
    }
}
#endif
