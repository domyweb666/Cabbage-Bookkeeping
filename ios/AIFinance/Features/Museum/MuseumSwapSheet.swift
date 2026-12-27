import FinanceCore
import SwiftUI

/// 換材料（2026-12-27 接手水族館）：3 份同一種換 1 份自選材料，玩家自己按才換。
/// 從資源列點材料進來（ResourceBar 自己管這個視窗）。最上面寫自選材料現在有幾份，下面四種材料一種一列。
/// 規則在 MuseumRules.swap，這裡只管畫和按。
struct MuseumSwapSheet: View {
    @Environment(LedgerModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let onClose: () -> Void

    /// 這次沒有存成。
    @State private var hasFailed = false

    var body: some View {
        let state = model.museum
        VStack(spacing: 0) {
            MuseumSheetHead(
                title: Words.MuseumSwap.title, note: Words.MuseumSwap.note, closeID: "museum-swap-close",
                onClose: onClose
            )
            ScrollView {
                VStack(alignment: .leading, spacing: Gap.group) {
                    freeLine(state.free)
                    VStack(spacing: 0) {
                        ForEach(MuseumKind.allCases, id: \.self) { kind in
                            if kind != MuseumKind.allCases.first { RowDivider() }
                            row(kind, state)
                        }
                    }
                    .padding(.horizontal, Gap.cardPad)
                    .background(Theme.card, in: .rect(cornerRadius: Theme.cardRadius, style: .continuous))
                    if hasFailed {
                        Text(Words.MuseumHall.saveFailed)
                            .font(Typo.footnote.font)
                            .foregroundStyle(Theme.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, Gap.tight)
                            .accessibilityIdentifier("museum-swap-failed")
                    }
                }
                .padding(.horizontal, Gap.screenMargin)
                .padding(.top, Gap.item)
                .padding(.bottom, Gap.section)
            }
            foot
        }
        .background(Theme.background)
    }

    // MARK: 自選材料現在有幾份

    private func freeLine(_ count: Int) -> some View {
        HStack(spacing: Gap.group) {
            MuseumMaterialIcon(nil, size: Theme.Part.hallIcon)
                .accessibilityHidden(true)
            Text(Words.MuseumSwap.freeNow(count))
                .font(Typo.subheadline.font.weight(.semibold).monospacedDigit())
                .foregroundStyle(Theme.primaryText)
                .fixedSize(horizontal: false, vertical: true)
                .contentTransition(reduceMotion ? .opacity : .numericText(value: Double(count)))
        }
        .frame(maxWidth: .infinity, minHeight: Metric.touch, alignment: .leading)
        .padding(.horizontal, Gap.group)
        .background(Theme.hallSoft, in: .rect(cornerRadius: Theme.badgeRadius, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("museum-swap-free")
    }

    // MARK: 一種材料

    private func row(_ kind: MuseumKind, _ state: MuseumState) -> some View {
        let held = state.mats[kind]
        return MuseumSplit {
            HStack(spacing: Gap.group) {
                MuseumMaterialIcon(kind, size: Theme.Part.hallFish)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(Words.Museum.material(kind))
                        .font(Typo.headline.font)
                        .foregroundStyle(Theme.primaryText)
                    Text(Words.MuseumSwap.held(held))
                        .font(Typo.footnote.font.monospacedDigit())
                        .foregroundStyle(Theme.secondaryText)
                        .contentTransition(reduceMotion ? .opacity : .numericText(value: Double(held)))
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("museum-swap-held-\(kind.rawValue)")
        } trailing: {
            Button {
                swap(kind)
            } label: {
                MuseumSoftLabel(title: Words.MuseumSwap.go)
            }
            .buttonStyle(.press)
            .disabled(!MuseumRules.canSwap(kind, state: state))
            .accessibilityLabel(Words.MuseumSwap.spokenGo(kind))
            .accessibilityIdentifier("museum-swap-\(kind.rawValue)")
        }
        .padding(.vertical, Gap.rowPadV)
    }

    private func swap(_ kind: MuseumKind) {
        var isSaved = false
        withAnimation(reduceMotion ? Motion.changeReduced : Motion.change) {
            isSaved = model.swapMuseumMaterial(kind)
            hasFailed = !isSaved
        }
        guard isSaved else {
            Haptics.failed()
            AccessibilityNotification.Announcement(Words.MuseumHall.saveFailed).post()
            return
        }
        Haptics.selected()
        AccessibilityNotification.Announcement(Words.MuseumSwap.swapped).post()
    }

    // MARK: 下面那一顆

    /// 換材料沒有「確定」這一步，按一次換一次；下面這顆只是收掉視窗，所以用淡的。
    private var foot: some View {
        VStack(spacing: 0) {
            RowDivider()
            Button(action: onClose) {
                MuseumMainLabel(title: Words.MuseumSwap.done, isSoft: true)
            }
            .buttonStyle(.press)
            .accessibilityIdentifier("museum-swap-done")
            .padding(.horizontal, Gap.screenMargin)
            .padding(.vertical, Gap.group)
        }
        .background(Theme.background)
        // 再大的話這一塊會把上面的清單擠光。
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }
}
