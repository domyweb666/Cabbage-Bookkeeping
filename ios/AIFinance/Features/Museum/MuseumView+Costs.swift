import FinanceCore
import SwiftUI

/// 開銷和設施：開設施的視窗、升級、第一次有開銷時說一次。規則在 FinanceCore 的 MuseumCosts、MuseumFacility。
extension MuseumView {
    /// 設施視窗要的今天的事：結算單照日期算，特展日才對。
    func facilityToday(_ state: MuseumState) -> MuseumFacilityToday {
        let isOpen = hasRecorded(state)
        return MuseumFacilityToday(
            bill: MuseumIncome.bill(state, on: model.today, days: model.days),
            show: MuseumShowStatus.current(state, today: model.today, days: model.days, hasRecorded: isOpen),
            hasRecorded: isOpen
        )
    }

    /// 整個設施的視窗。開到最高，幾張卡用捲的。
    func facilitySheet(_ state: MuseumState) -> some View {
        MuseumFacilitySheet(
            state: state, guest: model.museumGuest, today: facilityToday(state), said: note?.text,
            staffReport: MuseumStaffFacts.reportLine(model.museumStaffReport, today: model.today),
            staffFirst: facilityStaffFirst,
            lotActions: { hall, close in lotActions(hall, close: close) },
            staffActions: { kind, close in staffActions(kind, close: close) },
            facilityActions: { facility, close in facilityActions(facility, close: close) },
            onClose: { showsFacility = false }
        )
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.background)
    }

    /// 一樣設施的視窗（館上面那一條、立體畫面直接開的）。
    func facilityDetailSheet(_ state: MuseumState, _ facility: MuseumFacility) -> some View {
        let today = facilityToday(state)
        return MuseumFacilityDetailSheet(
            state: state, facility: facility, bill: today.bill, show: today.show, said: note?.text,
            actions: facilityActions(facility) { self.facility = nil }
        )
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.background)
    }

    /// 一位員工的視窗（館上面那一條直接開的）。
    func staffSheet(_ state: MuseumState, _ kind: MuseumStaffKind) -> some View {
        MuseumStaffSheet(state: state, kind: kind, said: note?.text, actions: staffActions(kind) { staff = nil })
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
            .presentationBackground(Theme.background)
    }

    /// 這樣設施的視窗按下去要做的事。close 由開視窗的那一邊給。
    func facilityActions(_ facility: MuseumFacility, close: @escaping () -> Void) -> MuseumFacilityActions {
        MuseumFacilityActions(
            upgrade: { upgradeFacility(facility) },
            placeBaby: { index, site in placeBaby(index, to: site) },
            storeBaby: { index in storeBaby(index) },
            close: close
        )
    }

    /// 按了館上面那一條：它說的是哪一樣，就直接開那一樣的視窗。都做到底了才開整個設施視窗。
    func openFacility() {
        Haptics.selected()
        mode = nil
        switch MuseumSideHint.current(model.museum) {
        case let .restock(hall, _):
            afterPanel { lot = MuseumLotPick(hall: hall) }
        case let .goal(.lot(next), _):
            afterPanel { lot = MuseumLotPick(hall: next.hall) }
        case let .goal(.staff(next), _):
            afterPanel { staff = MuseumStaffPick(kind: next.kind) }
        case let .goal(.facility(next), _):
            afterPanel { facility = MuseumFacilityPick(facility: next.facility) }
        case .done:
            openAllFacilities()
        }
    }

    /// 那一條旁邊的小圓鈕：整個設施視窗（今天的門票、空地、員工、全館的設施）。
    func openAllFacilities() {
        Haptics.selected()
        mode = nil
        facilityStaffFirst = false
        afterPanel { showsFacility = true }
    }

    /// 立體畫面點到一樣設施：開它的視窗。
    func tapFacility(_ facility: MuseumFacility) {
        Haptics.selected()
        mode = nil
        afterPanel { self.facility = MuseumFacilityPick(facility: facility) }
    }

    /// 蓋好或升一級。門票或材料不夠、滿級了、沒存成都當沒做。
    func upgradeFacility(_ facility: MuseumFacility) {
        guard model.updateMuseum({ MuseumRules.upgradeFacility(facility, state: &$0) }) else { return fail() }
        Haptics.museumBuilt()
        say(Words.Costs.upgraded(facility, level: model.museum.level(of: facility)))
    }

    // MARK: 繁殖室的小魚

    /// 把繁殖室的第幾隻放進缸。缸放不下、沒存成都當沒做。
    func placeBaby(_ index: Int, to site: Int) {
        let before = model.museum
        guard before.babies.indices.contains(index), let tank = before.tank(at: site) else { return fail() }
        let name = Words.Museum.fish(before.babies[index])
        guard model.updateMuseum({ MuseumRules.placeBaby(at: index, to: site, state: &$0) }) else { return fail() }
        Haptics.museumPlaced()
        say(Words.Late.placed(name, hall: site / MuseumParams.standard.sitesPerHall, kind: tank.kind))
    }

    /// 把繁殖室的第幾隻收起來。
    func storeBaby(_ index: Int) {
        let before = model.museum
        guard before.babies.indices.contains(index) else { return fail() }
        let name = Words.Museum.fish(before.babies[index])
        guard model.updateMuseum({ MuseumRules.storeBaby(at: index, state: &$0) }) else { return fail() }
        Haptics.museumPlaced()
        say(Words.Late.stored(name))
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
            facilityStaffFirst = false
            afterPanel { showsFacility = true }
        }
    }
}
