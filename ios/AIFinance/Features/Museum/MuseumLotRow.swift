import FinanceCore
import SwiftUI

// 空地的小零件：開哪一館的視窗、視窗要做的事、畫面要寫的數字、小圖，和設施視窗裡一間館一列的那一列。
// 視窗本身在 MuseumLotSheet.swift。

extension Theme.Part {
    /// 設施視窗裡空地那一列左邊的小圖。
    static let lotIconSmall: CGFloat = 40
    /// 空地小圖裡的符號佔多大。
    static let lotIconShare: CGFloat = 0.42
}

/// 開哪一館的空地視窗。視窗跟著這個走（sheet(item:)），不會開到上一次那一館。
struct MuseumLotPick: Identifiable, Equatable {
    let hall: Int
    var id: Int { hall }
}

/// 空地視窗按下去要做的事。動作在 MuseumView+Lots.swift。
struct MuseumLotActions {
    let build: (MuseumLotKind) -> Void
    let upgrade: () -> Void
    /// 補幾份。
    let restock: (Int) -> Void
    let change: (MuseumLotKind) -> Void
    let close: () -> Void
}

/// 畫面要寫的幾個數字，從規則換算過來。
enum MuseumLotFacts {
    private static let params = MuseumParams.standard

    /// 這一種在這一級做什麼，一到兩行。
    static func lines(_ kind: MuseumLotKind, level: Int) -> [String] {
        guard let goods = kind.goods else {
            return [Words.Lots.lounge(boost: params.loungeBoost(level: level), own: params.loungeOwn(level: level))]
        }
        let days = max(1, params.shopDays(of: kind, level: level))
        return [
            Words.Lots.sells(params.shopPercent(of: kind, level: level)),
            Words.Lots.goods(goods, days: days, room: params.shopRoom(of: kind, level: level) / days),
        ]
    }

    /// 升到這一級換到什麼：紀念品店賣更多，小吃部一份貨開更久，休息區讓別人多賣更多。
    static func upgradeEffect(_ kind: MuseumLotKind, level: Int) -> String {
        switch kind {
        case .gift:
            return Words.Lots.sells(params.shopPercent(of: kind, level: level))
        case .snack:
            return Words.Lots.lasts(.food, days: params.shopDays(of: kind, level: level))
        case .lounge:
            return Words.Lots.lounge(boost: params.loungeBoost(level: level), own: params.loungeOwn(level: level))
        }
    }

    /// 店裡的貨算成幾份。不滿一份的算一份。
    static func items(_ lot: MuseumLot) -> Int {
        let days = max(1, params.shopDays(of: lot.kind, level: lot.level))
        return (lot.stock + days - 1) / days
    }

    /// 這間店最多放幾份。
    static func room(_ lot: MuseumLot) -> Int {
        params.shopRoom(of: lot.kind, level: lot.level) / max(1, params.shopDays(of: lot.kind, level: lot.level))
    }

    /// 照今天的客人，這一種、這一級一天大約多賣幾張。
    static func guess(_ kind: MuseumLotKind, level: Int, state: MuseumState, guest: MuseumGuest) -> Int {
        let sold = MuseumIncome.takings(state, guest: guest).total
        return MuseumIncome.lotSale(of: kind, level: level, tickets: sold, state: state)
    }

    static func guessLine(_ kind: MuseumLotKind, level: Int, state: MuseumState, guest: MuseumGuest) -> String? {
        let tickets = guess(kind, level: level, state: state, guest: guest)
        guard tickets > 0 else { return nil }
        return kind.isShop ? Words.Lots.shopGuess(tickets) : Words.Lots.loungeGuess(tickets)
    }
}

/// 空地的小圖：三種各一個符號，還沒蓋是加號。
struct MuseumLotIcon: View {
    let kind: MuseumLotKind?
    var size: CGFloat = Theme.Part.hallTank

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * Theme.Part.lotIconShare, weight: .semibold))
            .foregroundStyle(Theme.accent)
            .frame(width: size, height: size)
            .background(Theme.hallSoft, in: .rect(cornerRadius: Theme.Part.hallTankRadius, style: .continuous))
            .accessibilityHidden(true)
    }

    private var symbol: String {
        switch kind {
        case .gift?: "gift.fill"
        case .snack?: "cup.and.saucer.fill"
        case .lounge?: "sofa.fill"
        case nil: "plus"
        }
    }
}

// MARK: - 一列

/// 一間館的空地現在怎麼樣，點了開它的視窗。設施視窗裡那一區和立體畫面開不了時的清單都用這個。
struct MuseumLotRow: View {
    let state: MuseumState
    let hall: Int
    let action: () -> Void

    var body: some View {
        let lot = state.lot(at: hall)
        let words = detail(lot)
        Button(action: action) {
            HStack(spacing: Gap.group) {
                MuseumLotIcon(kind: lot?.kind, size: Theme.Part.lotIconSmall)
                VStack(alignment: .leading, spacing: 2) {
                    // 小標跟館名排同一行，下面那一句才有整排的寬度，不會折在「貨」後面。
                    MuseumFlow {
                        Text(Words.Museum.hall(hall))
                            .font(Typo.headline.font)
                            .foregroundStyle(Theme.primaryText)
                        if let mark = mark(lot) { mark }
                    }
                    Text(words)
                        .font(Typo.subheadline.font.monospacedDigit())
                        .foregroundStyle(Theme.secondaryText)
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: Gap.item)
                Image(systemName: "chevron.right")
                    .font(Typo.footnote.font.weight(.semibold))
                    .foregroundStyle(Theme.tertiaryText)
                    .accessibilityHidden(true)
            }
            .multilineTextAlignment(.leading)
            .padding(.vertical, Gap.item)
            .frame(minHeight: Metric.row)
            .contentShape(Rectangle())
        }
        .buttonStyle(.row)
        .accessibilityLabel(Words.Lots.rowSpoken(hall: hall, detail: spoken(lot, words)))
        .accessibilityIdentifier("museum-lot-row-\(hall)")
    }

    private func detail(_ lot: MuseumLot?) -> String {
        guard let lot else {
            return MuseumRules.lotsAreOpen(state)
                ? Words.Lots.rowEmpty
                : Words.Lots.lockedShort(need: MuseumParams.standard.costFromTanks)
        }
        guard lot.kind.isShop else { return Words.Lots.nameLevel(lot.kind, level: lot.level) }
        return Words.Lots.rowShop(
            lot.kind, level: lot.level, items: MuseumLotFacts.items(lot), room: MuseumLotFacts.room(lot)
        )
    }

    /// 右邊的小標：空地蓋得起、店沒貨才有。沒貨但採購員開館那天會補，就寫採購員會補。
    private func mark(_ lot: MuseumLot?) -> MuseumTag? {
        if let lot {
            guard lot.kind.isShop, lot.stock <= 0 else { return nil }
            return buyerRestocks ? MuseumTag(Words.Staff.buyerWill, .plain) : MuseumTag(Words.Lots.noStock, .warn)
        }
        return MuseumRules.canBuildLot(at: hall, state: state) ? MuseumTag(Words.Lots.rowCanBuild, .good) : nil
    }

    private func spoken(_ lot: MuseumLot?, _ detail: String) -> String {
        if let lot {
            guard lot.kind.isShop, lot.stock <= 0 else { return detail }
            return detail + "，" + (buyerRestocks ? Words.Staff.buyerWill : Words.Lots.noStock)
        }
        return MuseumRules.canBuildLot(at: hall, state: state) ? Words.Lots.rowCanBuild : detail
    }

    private var buyerRestocks: Bool {
        let plan = MuseumRules.buyerPlan(state)
        return plan.indices.contains(hall) && plan[hall] > 0
    }
}
