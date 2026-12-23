import SwiftUI
import VeggieKit

/// 付費頁。只從「邀請一起記」和設定頁打開，App 不會自己跳出來。
struct FullVersionSheet: View {
    @Environment(\.dismiss) private var dismiss

    /// 從「邀請一起記」來的：上面多一句為什麼，買完自己關掉，外面接著邀請。
    var isForInvite = false

    private var full: FullVersion { .shared }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Gap.group) {
                    if isForInvite, !full.isOwned { note(Words.Store.forInvite) }
                    offer
                    note(full.isOwned ? Words.Store.thanks : Words.Store.free)
                        .accessibilityIdentifier("fullNote")
                }
                .padding(.horizontal, Gap.screenMargin)
                .padding(.vertical, Gap.group)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { actions }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle(Words.Store.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(full.isOwned ? Words.close : Words.Store.notNow) { dismiss() }
                        .accessibilityIdentifier("fullClose")
                }
            }
        }
        .tint(Theme.accent)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .task {
            if isForInvite, full.isOwned { dismiss() }
            await full.open()
        }
        .onChange(of: full.isOwned) { _, owned in
            if owned, isForInvite { dismiss() }
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(Typo.subheadline.font)
            .foregroundStyle(Theme.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, Gap.tight)
    }

    private var offer: some View {
        VStack(alignment: .leading, spacing: Gap.group) {
            Text(Words.Store.headline)
                .font(Typo.title2.font)
                .foregroundStyle(Theme.primaryText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            // 圖示寬度不一樣，用格線排，兩行字才對得齊。
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: Gap.group, verticalSpacing: Gap.group) {
                line("person.2", Words.Store.share)
                line("rectangle.slash", Words.Store.noAds)
            }
            .font(Typo.body.font)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func line(_ icon: String, _ text: String) -> some View {
        GridRow {
            Image(systemName: icon)
                .foregroundStyle(Theme.accent)
                .gridColumnAlignment(.center)
                .accessibilityHidden(true)
            Text(text)
                .foregroundStyle(Theme.primaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var actions: some View {
        VStack(spacing: Gap.group) {
            if let message = full.message {
                Text(message.text)
                    .font(Typo.subheadline.font)
                    .foregroundStyle(message.isProblem ? Theme.destructive : Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("fullMessage")
            }
            if !full.isOwned { buyButton }
            Button {
                Task { await full.restore() }
            } label: {
                Text(VeggieText.restore)
                    .font(Typo.body.font)
                    .foregroundStyle(Theme.accent)
                    .frame(minHeight: Metric.row)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .disabled(full.isBusy)
            .accessibilityIdentifier("fullRestore")
        }
        .padding(.horizontal, Gap.screenMargin)
        .padding(.vertical, Gap.group)
        .background(Theme.background)
    }

    /// 價格還沒讀到時，按下去是再讀一次，不會跳付款。
    private var buyButton: some View {
        Button {
            Task {
                if full.price == nil { await full.loadPrice() } else { await full.buy() }
            }
        } label: {
            Group {
                if full.isBusy || full.isLoadingPrice {
                    ProgressView().tint(Theme.secondaryText)
                } else {
                    Text(full.price.map { Words.Store.buyButton($0) } ?? Words.Store.retry)
                }
            }
            .frame(maxWidth: .infinity, minHeight: Metric.button)
            .primaryFill()
            .clipShape(Capsule())
        }
        .buttonStyle(.press)
        .disabled(full.isBusy || full.isLoadingPrice)
        .accessibilityIdentifier("fullBuy")
    }
}
