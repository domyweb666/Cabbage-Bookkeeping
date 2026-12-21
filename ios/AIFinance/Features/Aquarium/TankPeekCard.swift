import FinanceCore
import SwiftUI

// 點地圖上一座缸，底下升起來的小卡（多米 2026-12-22）：分類名、還能花多少、主按鈕「進去看」、次要「調缸」。
// 用系統的視窗、只升到一小段高：往下拉或點外面就收掉，讀螢幕和大字系統都會處理。
// 兩顆按鈕都是先收掉小卡，等它收完才做事（由水族館頁接手），不會兩個視窗疊在一起。

/// 點了哪一座缸（TankStatus.id）。小卡和缸內頁都用這個找缸，數字永遠拿最新的。
struct TankPeek: Identifiable, Hashable {
    let id: String
}

/// 小卡上按了哪一顆。
enum TankPeekAction: Equatable {
    /// 進去看，帶著是哪一缸。
    case enter(String)
    case move
}

struct TankPeekCard: View {
    @Environment(LedgerModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    let tankID: String
    let onPick: (TankPeekAction) -> Void

    private var tanks: [TankStatus] { model.dailyTanks }

    private var status: TankStatus? { tanks.first { $0.id == tankID } }

    /// 調缸要有兩缸以上訂了預算，而且這一缸是其中一缸。
    private var canMove: Bool {
        let movable: [TankStatus] = AquariumView.movable(tanks)
        return movable.count > 1 && movable.contains { $0.id == tankID }
    }

    /// 字放很大時小卡的高度不夠，改成半頁、可以拉到全頁。
    private var detents: Set<PresentationDetent> {
        if typeSize.isAccessibilitySize { return [.medium, .large] }
        return [.height(Theme.Part.mapPeekHeight)]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Gap.section) {
                if let status {
                    header(status)
                }
                buttons
            }
            .padding(.horizontal, Gap.screenMargin)
            .padding(.top, Gap.section + Gap.item)
            .padding(.bottom, Gap.group)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(Theme.background.ignoresSafeArea())
        .presentationDetents(detents)
        .presentationDragIndicator(.visible)
    }

    private func header(_ status: TankStatus) -> some View {
        VStack(alignment: .leading, spacing: Gap.tight) {
            Text(Words.Aquarium.tankName(status))
                .font(Typo.title3.font)
                .foregroundStyle(Theme.primaryText)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("tankPeekName")
            Text(Words.Aquarium.tankLeft(status))
                .font(Typo.headline.font.monospacedDigit())
                .foregroundStyle(status.left < 0 ? Theme.overBudgetText : Theme.accentStrong)
                .accessibilityIdentifier("tankPeekLeft")
            Text(Words.Aquarium.tankFigure(status))
                .font(Typo.subheadline.font.monospacedDigit())
                .foregroundStyle(Theme.secondaryText)
                .accessibilityLabel(Words.Aquarium.tankSpoken(status))
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
    }

    /// 字放大到一排放不下時，兩顆改成上下排，主要的在上面。
    private var buttons: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Gap.group) {
                moveButton
                enterButton
            }
            VStack(spacing: Gap.item) {
                enterButton
                moveButton
            }
        }
    }

    private var enterButton: some View {
        Button {
            onPick(.enter(tankID))
            dismiss()
        } label: {
            ReconcileButtonLabel(title: Words.Aquarium.peekEnter)
        }
        .buttonStyle(.press)
        .accessibilityIdentifier("tankPeekEnter")
    }

    private var moveButton: some View {
        Button {
            onPick(.move)
            dismiss()
        } label: {
            AquariumSideLabel(title: Words.Aquarium.move)
        }
        .buttonStyle(.press)
        .disabled(!canMove)
        .accessibilityIdentifier("tankPeekMove")
    }
}
