import FinanceCore
import SwiftUI

/// 員工（售票員、飼育員、導覽員、採購員）：請人、培訓、請走，換日後說一句，第一次能請人時說一次。
/// 規則在 FinanceCore 的 MuseumStaff。視窗在 MuseumStaffSheet.swift，從設施視窗裡員工那一區進去。
extension MuseumView {
    /// 這一位的視窗按下去要做的事。close 由開視窗的那一邊給。
    func staffActions(_ kind: MuseumStaffKind, close: @escaping () -> Void) -> MuseumStaffActions {
        MuseumStaffActions(
            hire: { hireStaff(kind) }, train: { trainStaff(kind) }, dismiss: { dismissStaff(kind) }, close: close
        )
    }

    // MARK: 改館

    /// 請一位，或把請走的請回來。門票不夠、已經在職、沒存成都當沒做。
    func hireStaff(_ kind: MuseumStaffKind) {
        let isBack = model.museum.staff[kind].level > 0
        guard model.updateMuseum({ MuseumRules.hire(kind, state: &$0) }) else { return fail() }
        Haptics.museumBuilt()
        say(isBack ? Words.Staff.cameBack(kind) : Words.Staff.hired(kind))
    }

    /// 培訓一級。
    func trainStaff(_ kind: MuseumStaffKind) {
        guard model.updateMuseum({ MuseumRules.train(kind, state: &$0) }) else { return fail() }
        Haptics.museumBuilt()
        say(Words.Staff.trained(kind, level: model.museum.staff[kind].level))
    }

    /// 請走。不退門票，等級留著。
    func dismissStaff(_ kind: MuseumStaffKind) {
        guard model.updateMuseum({ MuseumRules.dismiss(kind, state: &$0) }) else { return fail() }
        Haptics.selected()
        say(Words.Staff.dismissed(kind))
    }

    // MARK: 換日後說一句

    /// 換日時售票員代收了門票、採購員補了貨：到館這一頁說一句。等別的視窗都收了才說，同一份只說一次。
    /// 有售票員的日子沒有門票等著收，主按鈕直接是記一筆，所以要有這一句交代門票去哪了。
    func tellStaffReport() async {
        guard let report = model.museumStaffReport, report != toldStaffReport,
              let text = MuseumStaffFacts.reportLine(report, today: model.today) else { return }
        repeat {
            try? await Task.sleep(for: Motion.hallIntroPoll)
            if Task.isCancelled { return }
        } while MuseumScreens.hasPresented
        toldStaffReport = report
        say(text, stay: MuseumScreens.isStill ? Motion.hallNoteStill : Motion.hallNoteLong)
    }

    // MARK: 第一次能請人

    /// 開了第 2 館（或舊玩家更新上來已經有兩館）：說一次可以請人了。
    /// 等自動彈出的記一筆和別的視窗都收了才出來。
    func offerStaffNote() async {
        guard wantsStaffNote else { return }
        repeat {
            try? await Task.sleep(for: Motion.hallIntroPoll)
            if Task.isCancelled { return }
        } while MuseumScreens.hasPresented
        guard wantsStaffNote, !showsStaffNote else { return }
        // 跳出來就算說過，中途關掉 app 也不再跳。
        hasToldStaff = true
        showsStaffNote = true
    }

    /// 說明上按了「看員工」：等說明收掉再開設施視窗，直接捲到員工那一區。
    func openStaffAfterNote() {
        Task { @MainActor in
            for _ in 0..<10 {
                try? await Task.sleep(for: Motion.hallIntroPoll)
                if !MuseumScreens.hasPresented { break }
            }
            mode = nil
            facilityStartsAtStaff = true
            afterPanel { showsFacility = true }
        }
    }
}
