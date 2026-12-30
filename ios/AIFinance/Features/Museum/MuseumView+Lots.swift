import FinanceCore
import SwiftUI

/// 空地（紀念品店、小吃部、休息區）：開視窗、蓋、升級、補貨、改蓋。規則在 FinanceCore 的 MuseumLots。
/// 視窗有兩個入口：立體畫面點空地（tapLot），和設施視窗裡空地那一區（MuseumFacilitySheet 自己再開一層）。
extension MuseumView {
    /// 點了第幾館的空地：開那塊空地的視窗。立體畫面的點擊也叫這個，簽名不要改。
    /// 館還沒開就不動。還不能蓋（缸不到 3 個）也開，視窗裡會說要先修好幾個缸。
    func tapLot(hall: Int) {
        guard model.museum.lots.indices.contains(hall) else { return }
        Haptics.selected()
        mode = nil
        lotHall = hall
        afterPanel { showsLot = true }
    }

    /// 空地的視窗。開到最高，幾張卡用捲的。
    func lotSheet(_ state: MuseumState) -> some View {
        MuseumLotSheet(
            state: state, hall: lotHall, guest: model.museumGuest, hasRecorded: hasRecorded(state),
            said: note?.text, actions: lotActions(lotHall) { showsLot = false }
        )
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.background)
    }

    /// 這塊空地的視窗按下去要做的事。close 由開視窗的那一邊給。
    func lotActions(_ hall: Int, close: @escaping () -> Void) -> MuseumLotActions {
        MuseumLotActions(
            build: { kind in buildLot(kind, at: hall) },
            upgrade: { upgradeLot(at: hall) },
            restock: { items in restockLot(at: hall, items: items) },
            change: { kind in changeLot(to: kind, at: hall) },
            close: close
        )
    }

    /// 立體畫面開不了時，缸位清單下面多的那一列。
    func lotListRow(_ state: MuseumState) -> some View {
        MuseumLotRow(state: state, hall: hall) { tapLot(hall: hall) }
            .padding(.horizontal, Gap.cardPad)
            .background(Theme.card, in: .rect(cornerRadius: Theme.cardRadius, style: .continuous))
    }

    // MARK: 改館

    /// 蓋一樣。門票或材料不夠、已經蓋了、沒存成都當沒做。
    func buildLot(_ kind: MuseumLotKind, at hall: Int) {
        guard model.updateMuseum({ MuseumRules.buildLot(kind, at: hall, state: &$0) }) else { return fail() }
        Haptics.museumBuilt()
        say(Words.Lots.built(kind))
    }

    /// 升一級。
    func upgradeLot(at hall: Int) {
        guard model.updateMuseum({ MuseumRules.upgradeLot(at: hall, state: &$0) }) else { return fail() }
        Haptics.museumBuilt()
        guard let lot = model.museum.lot(at: hall) else { return }
        say(Words.Lots.upgraded(lot.kind, level: lot.level))
    }

    /// 補貨。放不下或手上沒有就少補；一份都沒補到當沒做。說的是真的補進去幾份。
    func restockLot(at hall: Int, items: Int) {
        var count = 0
        let saved = model.updateMuseum { state in
            count = MuseumRules.restock(at: hall, items: items, state: &state)
            return count > 0
        }
        guard saved else { return fail() }
        Haptics.museumPlaced()
        say(Words.Lots.restocked(count))
    }

    /// 改蓋別種。等級留著，剩的貨規則會退回手上。
    func changeLot(to kind: MuseumLotKind, at hall: Int) {
        guard model.updateMuseum({ MuseumRules.changeLot(to: kind, at: hall, state: &$0) }) else { return fail() }
        Haptics.museumBuilt()
        say(Words.Lots.changed(kind))
    }
}
