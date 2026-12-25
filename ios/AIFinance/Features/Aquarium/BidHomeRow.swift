import FinanceCore
import SwiftUI

// 主畫面總額卡和小魚缸中間那一行喊價（多米 2026-12-23，草稿 design/aquarium/bid-ui/index.html）。
// 沒訂預算、小魚缸沒出現時也在；沒有要顯示的時候整張卡不出現，不留空白。

extension Theme.Part {
    /// 左邊放魚影的框。寬照大魚的 64，才不會超出卡片左緣、貼到字；高 56 就夠，魚都是橫的。
    static let bidRowFishWidth: CGFloat = 64
    static let bidRowFishHeight: CGFloat = 56
}

/// 主畫面放那一行的位置，要不要出現、點了去哪都在這裡決定。
struct BidHomeSlot: View {
    enum Place {
        /// 明細的清單裡，自己一段。
        case list
        /// 一筆紀錄都沒有時，直接排在頁面上。
        case page
    }

    @Environment(LedgerModel.self) private var model
    /// 設定頁的水族館開關，一動就跟著變。
    @AppStorage(GameLayer.storageKey) private var aquariumOn = true

    private let place: Place
    @Binding private var sheet: BidSheetKind?
    private let onAquarium: () -> Void

    init(_ place: Place, sheet: Binding<BidSheetKind?>, onAquarium: @escaping () -> Void) {
        self.place = place
        self._sheet = sheet
        self.onAquarium = onAquarium
    }

    private var row: WeeklyBidHomeRow? {
        GameLayer.shows(aquariumOn) ? model.bidHomeRow : nil
    }

    var body: some View {
        if let row {
            switch place {
            case .list:
                // 內距和段距跟小魚缸那張卡一樣。
                Section {
                    BidHomeRow(row: row, action: open)
                        .listRowInsets(
                            EdgeInsets(top: Gap.group, leading: Gap.cardPad, bottom: Gap.group, trailing: Gap.cardPad)
                        )
                }
                .listRowBackground(Theme.card)
                .listSectionSpacing(Gap.group)
            case .page:
                BidHomeRow(row: row, action: open)
                    .card()
                    .padding(.horizontal, Gap.screenMargin)
                    .padding(.top, Gap.group)
            }
        }
    }

    /// app 放到隔天才點，先對一次今天，照現在的階段開。
    private func open() {
        model.refreshToday()
        guard let now = model.bidHomeRow else { return }
        if let kind = now.sheetKind {
            sheet = kind
        } else {
            onAquarium()
        }
    }
}

/// 那一行：左邊魚影，中間兩排字。進行中下面多一條，畫還剩多少能花。
struct BidHomeRow: View {
    @Environment(LedgerModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    let row: WeeklyBidHomeRow
    let action: () -> Void

    var body: some View {
        let ledger: String? = model.bidLedgerName
        Button(action: action) {
            VStack(alignment: .leading, spacing: Gap.item) {
                line(ledger)
                if let now = row.progress { bar(now) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.row)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Words.Bid.homeSpoken(row, ledger: ledger))
        .accessibilityHint(Words.Bid.homeHint(row))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("bidHomeRow")
    }

    /// 字放很大時魚影在上面，字才有整排的寬。
    @ViewBuilder
    private func line(_ ledger: String?) -> some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Gap.item) {
                shadow
                words(ledger)
            }
        } else {
            HStack(spacing: Gap.group) {
                shadow
                words(ledger)
                Image(systemName: "chevron.right")
                    .font(Typo.footnote.font)
                    .foregroundStyle(Theme.accent)
            }
        }
    }

    private var shadow: some View {
        BidFishArt(id: row.fishId, shade: Theme.fishShadow)
            .frame(width: Theme.Part.bidRowFishWidth, height: Theme.Part.bidRowFishHeight)
    }

    private func words(_ ledger: String?) -> some View {
        VStack(alignment: .leading, spacing: Gap.tight) {
            Text(Words.Bid.homeTitle(row))
                .font(Typo.headline.font.monospacedDigit())
                .foregroundStyle(Theme.primaryText)
            Text(Words.Bid.homeDetail(row, ledger: ledger))
                .font(Typo.subheadline.font.monospacedDigit())
                .foregroundStyle(Theme.secondaryText)
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func bar(_ now: WeeklyBidProgress) -> some View {
        ProgressView(value: Double(now.waterPercent) / 100)
            .tint(Theme.accent)
            .animation(settle, value: now.waterPercent)
    }

    /// 剛記下一筆時，等記一筆的視窗收掉才動，跟總額卡的數字一樣。
    private var settle: Animation? {
        if reduceMotion { return nil }
        return model.toast?.addedId != nil ? Motion.changeAfterSheet : Motion.change
    }
}
