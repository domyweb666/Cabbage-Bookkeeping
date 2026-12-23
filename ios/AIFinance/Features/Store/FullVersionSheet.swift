import SwiftUI
import VeggieKit

/// 付費頁。只從「邀請一起記」、分析頁最下面的兩個入口和設定頁打開，App 不會自己跳出來。
/// 由上往下：得到什麼、選每年或每月、訂閱鈕、怎麼扣款、不訂也能用、恢復和條款。
struct FullVersionSheet: View {
    @Environment(\.dismiss) private var dismiss

    /// 從「邀請一起記」來的：上面多一句為什麼，買完自己關掉，外面接著邀請。
    var isForInvite = false
    /// 從長期趨勢、年度回顧來的：買完自己關掉，外面接著打開那一頁。
    var isForLongView = false

    private var closesWhenSubscribed: Bool { isForInvite || isForLongView }

    private var full: FullVersion { .shared }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Gap.section) {
                    if isForInvite, !full.isSubscribed { note(Words.Store.forInvite) }
                    benefits
                    if !full.isSubscribed { purchase } else { messageLine }
                    note(full.isSubscribed ? Words.Store.thanks : Words.Store.free)
                        .accessibilityIdentifier("fullNote")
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
                    Button(full.isSubscribed ? Words.close : Words.Store.notNow) { dismiss() }
                        .accessibilityIdentifier("fullClose")
                }
            }
        }
        .tint(Theme.accent)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .task {
            if closesWhenSubscribed, full.isSubscribed { dismiss() }
            await full.open()
        }
        .onChange(of: full.isSubscribed) { _, subscribed in
            if subscribed, closesWhenSubscribed { dismiss() }
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(Typo.subheadline.font)
            .foregroundStyle(Theme.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, Gap.tight)
    }

    // MARK: - 得到什麼

    private var benefits: some View {
        VStack(alignment: .leading, spacing: Gap.group) {
            benefit("person.2", Words.Store.share)
            benefit("chart.bar", Words.Store.trends)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func benefit(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Gap.group) {
            Image(systemName: icon)
                .foregroundStyle(Theme.accent)
                .frame(minWidth: Metric.touch / 2)
                .accessibilityHidden(true)
            Text(text)
                .foregroundStyle(Theme.primaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(Typo.body.font)
    }

    // MARK: - 訂閱

    private var purchase: some View {
        VStack(alignment: .leading, spacing: Gap.group) {
            ForEach(full.offers) { offer in planRow(offer) }
            messageLine
            buyButton
            if let offer = full.offer {
                note(Words.Store.charge(offer))
                    .accessibilityIdentifier("fullCharge")
            }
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

    /// 一種訂法一列：選了沒、每年或每月、價格。點了只是選，不會跳付款。
    private func planRow(_ offer: FullOffer) -> some View {
        let isPicked = offer == full.offer
        return Button {
            full.plan = offer.plan
        } label: {
            HStack(spacing: Gap.group) {
                Image(systemName: isPicked ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isPicked ? Theme.accent : Theme.tertiaryText)
                    .accessibilityHidden(true)
                Text(Words.Store.each(offer.plan))
                Spacer(minLength: Gap.item)
                Text(offer.price).monospacedDigit()
            }
            .font(Typo.body.font)
            .foregroundStyle(Theme.primaryText)
            .padding(.horizontal, Gap.cardPad)
            .padding(.vertical, Gap.item)
            .frame(maxWidth: .infinity, minHeight: Metric.button)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.keyRadius, style: .continuous))
            .overlay {
                if isPicked {
                    RoundedRectangle(cornerRadius: Theme.keyRadius, style: .continuous)
                        .strokeBorder(Theme.accent, lineWidth: Metric.hairline)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .disabled(full.isBusy)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isPicked ? .isSelected : [])
        .accessibilityIdentifier(offer.plan == .yearly ? "fullPlanYearly" : "fullPlanMonthly")
    }

    /// 價格還沒讀到時，按下去是再讀一次，不會跳付款。
    private var buyButton: some View {
        Button {
            Task {
                if full.offer == nil { await full.loadOffers() } else { await full.buy() }
            }
        } label: {
            Group {
                if full.isBusy || full.isLoadingOffers {
                    ProgressView().tint(Theme.secondaryText)
                } else {
                    Text(buyTitle)
                }
            }
            .frame(maxWidth: .infinity, minHeight: Metric.button)
            .primaryFill()
            .clipShape(Capsule())
        }
        .buttonStyle(.press)
        .disabled(full.isBusy || full.isLoadingOffers)
        .accessibilityIdentifier("fullBuy")
    }

    private var buyTitle: String {
        guard let offer = full.offer else { return Words.Store.retry }
        return offer.trial.map { Words.Store.tryButton($0) } ?? Words.Store.subscribe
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
