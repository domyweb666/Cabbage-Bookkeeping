import FinanceCore
import SwiftUI

/// 開銷和設施：開設施的視窗、升級、第一次有開銷時說一次。規則在 FinanceCore 的 MuseumCosts、MuseumFacility。
extension MuseumView {
    /// 設施和今天的門票怎麼算。開到最高，兩張卡用捲的。
    func facilitySheet(_ state: MuseumState) -> some View {
        MuseumFacilitySheet(
            state: state, guest: model.museumGuest, hasRecorded: hasRecorded(state), said: note?.text,
            staffReport: MuseumStaffFacts.reportLine(model.museumStaffReport, today: model.today),
            startsAtStaff: facilityStartsAtStaff,
            onUpgrade: upgradeFacility, lotActions: { hall, close in lotActions(hall, close: close) },
            staffActions: { kind, close in staffActions(kind, close: close) },
            onClose: { showsFacility = false }
        )
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.background)
    }

    /// 館上面那一條說的是員工的事（請人、培訓），打開就先捲到員工那一區。
    func openFacility() {
        Haptics.selected()
        mode = nil
        if case .goal(.staff, _) = MuseumSideHint.current(model.museum) {
            facilityStartsAtStaff = true
        } else {
            facilityStartsAtStaff = false
        }
        afterPanel { showsFacility = true }
    }

    /// 升一級。門票或材料不夠、滿級了、沒存成都當沒做。
    func upgradeFacility(_ facility: MuseumFacility) {
        guard model.updateMuseum({ MuseumRules.upgradeFacility(facility, state: &$0) }) else { return fail() }
        Haptics.museumBuilt()
        say(Words.Costs.upgraded(facility, level: model.museum.level(of: facility)))
    }

    // MARK: 第一次有開銷

    /// 修好第 3 個缸、或舊玩家更新上來，開館那天開始扣飼料和水電：說一次就好。
    /// 等自動彈出的記一筆和別的視窗都收了才出來。
    func offerCostsNote() async {
        guard wantsCostsNote else { return }
        repeat {
            try? await Task.sleep(for: Motion.hallIntroPoll)
            if Task.isCancelled { return }
        } while MuseumScreens.hasPresented
        guard wantsCostsNote, !showsCostsNote else { return }
        // 跳出來就算說過，中途關掉 app 也不再跳。
        hasToldCosts = true
        toldCostsNow = true
        showsCostsNote = true
    }

    /// 說明上按了「看設施」：等說明收掉再開視窗，不然系統會吃掉這一下。
    func openFacilityAfterNote() {
        Task { @MainActor in
            for _ in 0..<10 {
                try? await Task.sleep(for: Motion.hallIntroPoll)
                if !MuseumScreens.hasPresented { break }
            }
            mode = nil
            facilityStartsAtStaff = false
            afterPanel { showsFacility = true }
        }
    }
}
