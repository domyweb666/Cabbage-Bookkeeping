import FinanceCore
import SwiftUI

// 新的水族館裡，第一次記某個分類時跳的小卡（多米 2026-12-25）。什麼時候出由 smallFishHost() 決定。
// 舊水族館那張是 SmallFishMetCard。這一版只說牠來了、現在買得到，沒有「放進缸裡」。

extension Theme.Part {
    /// 小卡上的魚。
    static let smallFishMuseum: CGFloat = 128
    /// 小卡升起來的高度（字放很大時改用半頁）。照內容算：上留白 20、卡片內距 16、魚 128、間隔 12、小標 18、間隔 4、
    /// 魚名 28、間隔 8、兩行說明 40、卡片內距 16、下留白 12，按鈕那一條 76，共 378；多的一點點上下平分。
    static let smallFishMuseumHeight: CGFloat = 396
}

struct SmallFishMuseumCard: View {
    /// MuseumFish.id
    let fish: String
    /// 分類的名字，使用者改過的用改過的。
    let category: String

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    /// 字放很大時小卡的高度不夠，改成半頁、可以拉到全頁。
    private var detents: Set<PresentationDetent> {
        if typeSize.isAccessibilitySize { return [.medium, .large] }
        return [.height(Theme.Part.smallFishMuseumHeight)]
    }

    private var words: some View {
        VStack(spacing: Gap.group) {
            MuseumFishImage(fish, size: Theme.Part.smallFishMuseum)
            VStack(spacing: Gap.item) {
                VStack(spacing: Gap.tight) {
                    Text(Words.EntryMaterials.newFish)
                        .font(Typo.footnote.font)
                        .foregroundStyle(Theme.secondaryText)
                    Text(Words.Museum.fish(fish))
                        .font(Typo.title2.font)
                        .foregroundStyle(Theme.primaryText)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("smallFishMetTitle")
                }
                Text(Words.EntryMaterials.newFishNote(
                    category, tickets: MuseumParams.standard.tickets(for: .small)
                ))
                .font(Typo.subheadline.font)
                .foregroundStyle(Theme.primaryText)
                .accessibilityIdentifier("smallFishMetNote")
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
        .card()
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
            .accessibilityIdentifier("smallFishMetOK")
            .padding(.horizontal, Gap.screenMargin)
            .padding(.vertical, Gap.group)
            .background(Theme.background)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("smallFishMetCard")
        .presentationDetents(detents)
        .presentationDragIndicator(.visible)
    }
}
