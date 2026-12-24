import FinanceCore
import SwiftUI

// 主畫面放水族館的幾個位置（草稿 B）：卡片、上個月還沒月結那一列、「今天沒花錢」那一列。
// 要不要出現都在這裡決定；水族館關著、帶 -oldAquarium 時一個都不出現，不留空白。

/// 主畫面是清單，還是一筆紀錄都沒有時直接排在頁面上。
enum MuseumPlace {
    case list
    case page
}

/// 一塊卡片：清單裡自己一段，頁面上自己畫底。inset 是清單列、卡片裡面的留白。
private struct MuseumHomeBlock<Content: View>: View {
    let place: MuseumPlace
    let inset: EdgeInsets
    @ViewBuilder let content: Content

    var body: some View {
        switch place {
        case .list:
            Section {
                content.listRowInsets(inset)
            }
            .listSectionSpacing(Gap.group)
        case .page:
            content
                .padding(inset)
                .background(Theme.card)
                .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
                .padding(.horizontal, Gap.screenMargin)
                .padding(.top, Gap.group)
        }
    }
}

extension EdgeInsets {
    /// 一列字的留白，跟主畫面的存錢那一條一樣。
    fileprivate static let museumRow = EdgeInsets(
        top: Gap.group, leading: Gap.cardPad, bottom: Gap.group, trailing: Gap.cardPad
    )
}

// MARK: - 卡片、月結

struct MuseumHomeSlot: View {
    @Environment(LedgerModel.self) private var model
    /// 設定頁的水族館開關，一動就跟著變。
    @AppStorage(GameLayer.storageKey) private var aquariumOn = true

    let place: MuseumPlace
    /// 月結的視窗掛在外面整頁上：結完這一列馬上不見，視窗要留著看結果。
    @Binding var closing: MonthCloseTarget?
    let onAquarium: () -> Void

    var body: some View {
        if MuseumLayer.shows(aquariumOn) {
            MuseumHomeBlock(place: place, inset: EdgeInsets()) {
                MuseumHomeCard(action: onAquarium)
            }
            if let month = model.pendingMonthClose {
                MuseumHomeBlock(place: place, inset: .museumRow) {
                    MuseumMonthRow(month: month) { closing = MonthCloseTarget(month: month) }
                }
            }
        }
    }
}

/// 「11 月過完了」：整列點了打開月結。
private struct MuseumMonthRow: View {
    let month: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Gap.group) {
                VStack(alignment: .leading, spacing: Gap.tight) {
                    Text(Words.AquariumMonth.over(month))
                        .font(Typo.headline.font.monospacedDigit())
                        .foregroundStyle(Theme.primaryText)
                    Text(Words.MuseumHome.monthReview(MuseumParams.standard.monthClose))
                        .font(Typo.subheadline.font.monospacedDigit())
                        .foregroundStyle(Theme.secondaryText)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(Typo.footnote.font)
                    .foregroundStyle(Theme.accent)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: Metric.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(.row)
        .accessibilityIdentifier("museum-month")
    }
}

// MARK: - 今天沒花錢

struct MuseumNoSpendSlot: View {
    @Environment(LedgerModel.self) private var model
    @AppStorage(GameLayer.storageKey) private var aquariumOn = true

    let place: MuseumPlace

    var body: some View {
        if MuseumLayer.shows(aquariumOn) {
            switch model.museumNoSpend {
            case .hidden: EmptyView()
            case .ask: block(isDone: false)
            case .done: block(isDone: true)
            }
        }
    }

    private func block(isDone: Bool) -> some View {
        MuseumHomeBlock(place: place, inset: .museumRow) {
            MuseumNoSpendRow(isDone: isDone, action: take)
        }
    }

    /// 放到隔天才按的話，先對一次今天。沒有復原。
    private func take() {
        model.refreshToday()
        guard model.museumNoSpend == .ask else { return }
        let count = model.takeNoSpendDay()
        guard count > 0 else {
            model.fail(Words.Failure.saveToast)
            return
        }
        Haptics.saved()
        let gains = [MuseumGain(free: count)]
        model.show(Toast(message: Words.MuseumHome.noSpendSaved(gains), gains: gains))
    }
}

private struct MuseumNoSpendRow: View {
    let isDone: Bool
    let action: () -> Void

    private var note: String {
        isDone ? Words.MuseumHome.noSpendDone : Words.MuseumHome.noSpendNote(MuseumParams.standard.noSpend)
    }

    var body: some View {
        if isDone {
            words.accessibilityIdentifier("museum-no-spend-done")
        } else {
            MuseumSplit {
                words
            } trailing: {
                Button(action: action) { MuseumSoftLabel(title: Words.MuseumHome.noSpendButton) }
                    .buttonStyle(.press)
                    // 只念「記下」聽不出記什麼。
                    .accessibilityLabel("\(Words.MuseumHome.noSpendButton)，\(Words.MuseumHome.noSpend)")
                    .accessibilityIdentifier("museum-no-spend")
            }
        }
    }

    private var words: some View {
        HStack(spacing: Gap.group) {
            Image(systemName: isDone ? "checkmark" : "checkmark.circle")
                .font(Typo.body.font.weight(.semibold))
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                .foregroundStyle(Theme.onAccentSoft)
                .frame(width: Theme.Part.badge, height: Theme.Part.badge)
                .background(
                    Theme.accentSoft, in: RoundedRectangle(cornerRadius: Theme.badgeRadius, style: .continuous)
                )
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Gap.tight) {
                Text(Words.MuseumHome.noSpend)
                    .font(Typo.headline.font)
                    .foregroundStyle(Theme.primaryText)
                Text(note)
                    .font(Typo.footnote.font.monospacedDigit())
                    .foregroundStyle(Theme.secondaryText)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
}
