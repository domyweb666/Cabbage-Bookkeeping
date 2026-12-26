import SwiftUI
import VeggieKit

/// 付費頁。只從設定頁和要完整版的功能（FullGate）打開，App 不會自己跳出來。
/// 由上往下：一句話、有哪些功能、購買鈕、恢復和條款。字在 Words+Store.swift。
struct FullVersionSheet: View {
    @Environment(\.dismiss) private var dismiss

    /// 最上面多的一句，說為什麼會到這裡（例如從「邀請一起記」來的）。
    var reason: String?
    /// 從某個功能來的：買好自己關掉，外面接著做剛才那件事。
    var closesWhenBought = false

    private var full: FullVersion { .shared }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Gap.section) {
                    if let reason, !full.isUnlocked {
                        note(reason).accessibilityIdentifier("fullReason")
                    }
                    Text(Words.Store.headline)
                        .font(Typo.title3.font)
                        .foregroundStyle(Theme.primaryText)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, Gap.tight)
                        .accessibilityIdentifier("fullHeadline")
                    benefits
                    if full.isUnlocked {
                        messageLine
                        note(Words.Store.thanks).accessibilityIdentifier("fullNote")
                    } else {
                        purchase
                    }
                    links
                }
                .padding(.horizontal, Gap.screenMargin)
                .padding(.vertical, Gap.section)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle(Words.Store.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(full.isUnlocked ? Words.close : Words.Store.notNow) { dismiss() }
                        .accessibilityIdentifier("fullClose")
                }
            }
        }
        .tint(Theme.accent)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .task {
            if closesWhenBought, full.isUnlocked { dismiss() }
            await full.open()
        }
        .onChange(of: full.isUnlocked) { _, unlocked in
            if unlocked, closesWhenBought { dismiss() }
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(Typo.subheadline.font)
            .foregroundStyle(Theme.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, Gap.tight)
    }

    // MARK: - 有哪些功能

    private var benefits: some View {
        // 圖示寬度不同，用格子排，字才會對齊；字放大也一樣。
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: Gap.group, verticalSpacing: Gap.group) {
            // 共用帳本還沒開放的版本不列，不寫做不到的。
            if SharedLedgers.isOffered {
                benefit("person.2", Words.Store.share)
                benefit("arrow.left.arrow.right", Words.Store.split)
            }
            benefit("qrcode.viewfinder", Words.Store.scan)
            benefit("bell", Words.Store.reminder)
            benefit("banknote", Words.Store.savings)
            benefit("airplane", Words.Store.travel)
            benefit("paintpalette", Words.Store.tank)
            if StoreLinks.hasWatch { benefit("applewatch", Words.Store.watch) }
            benefit("chart.bar", Words.Store.trend)
            benefit("calendar", Words.Store.yearReview)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func benefit(_ icon: String, _ text: String) -> some View {
        GridRow {
            Image(systemName: icon)
                .foregroundStyle(Theme.accent)
                .accessibilityHidden(true)
            Text(text)
                .foregroundStyle(Theme.primaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(Typo.body.font)
    }

    // MARK: - 購買

    private var purchase: some View {
        VStack(alignment: .leading, spacing: Gap.group) {
            messageLine
            buyButton
        }
    }

    @ViewBuilder private var messageLine: some View {
        if let message = full.message {
            Text(message.text)
                .font(Typo.subheadline.font)
                .foregroundStyle(message.isProblem ? Theme.destructive : Theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Gap.tight)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("fullMessage")
        }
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
                    Text(full.price.map(Words.Store.buyButton) ?? Words.Store.retry)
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

    // MARK: - 恢復和條款

    /// 放得下排一列，大字時往下排。
    private var links: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Gap.section) { linkItems }
            VStack(alignment: .leading, spacing: 0) { linkItems }
        }
        .font(Typo.subheadline.font)
        .foregroundStyle(Theme.accent)
        .buttonStyle(.press)
        .padding(.horizontal, Gap.tight)
    }

    @ViewBuilder private var linkItems: some View {
        Button {
            Task { await full.restore() }
        } label: {
            linkText(VeggieText.restore)
        }
        .disabled(full.isBusy)
        .accessibilityIdentifier("fullRestore")
        if let terms = StoreLinks.terms {
            Link(destination: terms) { linkText(Words.Store.terms) }
                .accessibilityIdentifier("fullTerms")
        }
        if let privacy = StoreLinks.privacy {
            Link(destination: privacy) { linkText(VeggieText.privacy) }
                .accessibilityIdentifier("fullPrivacy")
        } else {
            NavigationLink {
                PrivacyView()
            } label: {
                linkText(VeggieText.privacy)
            }
            .accessibilityIdentifier("fullPrivacy")
        }
    }

    private func linkText(_ text: String) -> some View {
        Text(text)
            .lineLimit(1)
            .frame(minHeight: Metric.touch)
            .contentShape(Rectangle())
    }
}
