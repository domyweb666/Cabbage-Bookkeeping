import FinanceCore
import SwiftUI

// 星等：館上面那顆「3 星」按下去的視窗，裡面三張卡：開館布置（MuseumSetupCard）、星等（這裡）、裝修（MuseumRefitCard）。
// 注意：state.star 是招牌缸在第幾個缸位，跟星等無關。星等一律叫 stars。

extension Theme.Part {
    /// 星等卡上那一排星星一顆多大。
    static let starMark: CGFloat = 22
}

/// 一排星星：有的實心、還沒有的空心。純裝飾，幾星由旁邊的字說。
struct MuseumStarMarks: View {
    let stars: Int
    var size: CGFloat = Theme.Part.starMark

    var body: some View {
        HStack(spacing: Gap.tight) {
            ForEach(1...max(1, MuseumTakeover.topStars()), id: \.self) { number in
                Image(systemName: number <= stars ? "star.fill" : "star")
                    .resizable()
                    .scaledToFit()
                    .frame(width: size, height: size)
                    .foregroundStyle(number <= stars ? Theme.accentFill : Theme.tertiaryText)
            }
        }
        .accessibilityHidden(true)
    }
}

/// 星等卡：現在幾星、有沒有稱號、升下一顆星還差什麼（夠了的打勾）。
struct MuseumStarsCard: View {
    let state: MuseumState

    var body: some View {
        let stars = MuseumTakeover.stars(state)
        let all = MuseumIncome.popularity(state)
        VStack(alignment: .leading, spacing: Gap.group) {
            head(stars)
            honor(all)
            if let needs = MuseumTakeover.starNeeds(state) {
                list(needs)
                if let wanted = MuseumRules.nextHallStars(state), stars < wanted {
                    note(Words.Takeover.hallHint(stars: wanted, hall: state.halls))
                        .accessibilityIdentifier("museum-stars-hall")
                }
            } else {
                Text(Words.Takeover.starsTop(stars))
                    .font(Typo.body.font)
                    .foregroundStyle(Theme.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("museum-stars-top")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func head(_ stars: Int) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: Gap.item) {
                name(stars)
                Spacer(minLength: Gap.item)
                MuseumStarMarks(stars: stars)
            }
            VStack(alignment: .leading, spacing: Gap.item) {
                name(stars)
                MuseumStarMarks(stars: stars)
            }
        }
    }

    private func name(_ stars: Int) -> some View {
        Text(Words.Takeover.starsTitle(stars))
            .font(Typo.title3.font.monospacedDigit())
            .foregroundStyle(Theme.primaryText)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("museum-stars-title")
    }

    /// 稱號：有了寫每天多賣幾張，還沒有寫再多幾個缸就有。
    @ViewBuilder
    private func honor(_ all: MuseumPopularity) -> some View {
        let spec = all.spec
        if spec.hasTitle {
            VStack(alignment: .leading, spacing: Gap.tight) {
                Text(Words.Takeover.title(spec.kind))
                    .font(Typo.headline.font)
                    .foregroundStyle(Theme.primaryText)
                Text(Words.Takeover.titleExtra(all.specExtra))
                    .font(Typo.subheadline.font.monospacedDigit())
                    .foregroundStyle(Theme.secondaryText)
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("museum-stars-honor")
        } else if let more = spec.moreForNext {
            note(Words.Takeover.noTitle(spec.kind, more: more))
                .accessibilityIdentifier("museum-stars-honor")
        }
    }

    private func list(_ needs: MuseumStarNeeds) -> some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            Text(Words.Takeover.needsTitle(needs.next))
                .font(Typo.headline.font.monospacedDigit())
                .foregroundStyle(Theme.primaryText)
                .accessibilityIdentifier("museum-needs-title")
            ForEach(needs.items, id: \.key) { item in
                row(item)
            }
        }
    }

    private func row(_ item: MuseumStarNeeds.Item) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Gap.item) {
            Image(systemName: item.isMet ? "checkmark.circle.fill" : "circle")
                .font(Typo.subheadline.font)
                .foregroundStyle(item.isMet ? Theme.income : Theme.tertiaryText)
            Text(Words.Takeover.need(item))
                .font(Typo.subheadline.font.monospacedDigit())
                .foregroundStyle(item.isMet ? Theme.secondaryText : Theme.primaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Words.Takeover.needSpoken(item))
        .accessibilityIdentifier("museum-need-\(item.key.rawValue)")
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(Typo.subheadline.font.monospacedDigit())
            .foregroundStyle(Theme.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - 視窗

/// 按上面那顆「3 星」開的視窗：開館布置、星等，六樣裝完多一張裝修。
/// said 是剛做完的事那一句（還了一期、做好了、升星），館上面那一句被視窗蓋住，所以這裡自己再寫一次。
struct MuseumStarsSheet: View {
    let state: MuseumState
    let setup: MuseumSetup
    let said: String?
    let onInstall: () -> Void
    let onRefit: (MuseumRefit) -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            MuseumSheetHead(
                title: Words.Takeover.starsTitle(MuseumTakeover.stars(state)), closeID: "museum-stars-close",
                onClose: onClose
            )
            ScrollView {
                VStack(spacing: Gap.section) {
                    MuseumSetupCard(state: state, setup: setup, onInstall: onInstall)
                    MuseumStarsCard(state: state)
                    if MuseumTakeover.refitsOpen(state) {
                        MuseumRefitCard(state: state, onRefit: onRefit)
                    }
                }
                .padding(.horizontal, Gap.screenMargin)
                .padding(.top, Gap.item)
                .padding(.bottom, Gap.section)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(Theme.background.ignoresSafeArea())
        .overlay(alignment: .bottom) { saidView }
    }

    @ViewBuilder private var saidView: some View {
        if let said {
            Text(said)
                .font(Typo.subheadline.font.monospacedDigit())
                .foregroundStyle(Theme.background)
                .multilineTextAlignment(.center)
                .padding(.horizontal, Gap.cardPad)
                .padding(.vertical, Gap.item)
                .background(Theme.primaryText, in: .rect(cornerRadius: Theme.keyRadius, style: .continuous))
                .padding(.horizontal, Gap.screenMargin)
                .padding(.bottom, Gap.group)
                .allowsHitTesting(false)
                .transition(.opacity)
                .accessibilityIdentifier("museum-stars-note")
        }
    }
}
