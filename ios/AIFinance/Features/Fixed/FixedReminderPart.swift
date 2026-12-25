import FinanceCore
import SwiftUI
import UIKit

/// 固定支出編輯頁的「到期前提醒」：一個開關，開了多一排選前一天或前三天。
/// 完整版的功能。沒買的人看得到開關，一點就開付費頁，買好接著打開。
/// 第一次打開才問通知權限；通知被關掉時，下面多一句話和去設定的按鈕。
/// 選的東西先放在 choice，編輯頁按存才真的記下來（FixedReminders.save）。
struct FixedReminderPart: View {
    @Environment(\.scenePhase) private var scenePhase
    @Binding var choice: FixedReminderChoice

    @State private var gate = FullGate()
    @State private var permission = ReminderPermission.allowed

    /// 退款之後設定還留著，但開關看起來是關的，提醒也不會發。
    private var isOn: Bool { choice.isOn && FullVersion.shared.isUnlocked }

    var body: some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            VStack(spacing: 0) {
                Toggle(isOn: toggle) {
                    Text(Words.FixedReminder.title)
                        .font(Typo.body.font)
                        .foregroundStyle(Theme.primaryText)
                }
                .tint(Theme.accent)
                .frame(minHeight: Metric.row)
                .accessibilityIdentifier("fixedReminder")
                if isOn {
                    RowDivider()
                    Picker(Words.FixedReminder.when, selection: $choice.lead) {
                        ForEach(FixedReminderLead.allCases, id: \.self) { lead in
                            Text(Words.FixedReminder.lead(lead)).tag(lead)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(minHeight: Metric.row)
                    .accessibilityIdentifier("fixedReminderLead")
                }
            }
            .padding(.horizontal, Gap.cardPad)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))

            if isOn {
                if permission == .denied {
                    note(Words.FixedReminder.denied).accessibilityIdentifier("fixedReminderDenied")
                    Button(Words.FixedReminder.openSettings) { openSettings() }
                        .font(Typo.body.font.weight(.semibold))
                        .frame(minHeight: Metric.touch)
                        .accessibilityIdentifier("fixedReminderSettings")
                } else {
                    note(Words.FixedReminder.note).accessibilityIdentifier("fixedReminderNote")
                }
            }
        }
        .fullVersionGate($gate, reason: Words.FixedReminder.needsFull)
        .task { await check() }
        // 去設定打開通知再回來，那句話要跟著不見。
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await check() } }
        }
    }

    private var toggle: Binding<Bool> {
        Binding(
            get: { isOn },
            set: { wanted in
                if wanted {
                    gate.run { Task { await turnOn() } }
                } else {
                    choice.isOn = false
                }
            }
        )
    }

    /// 打開：還沒問過通知權限就在這時候問。不准也照樣開著，下面會寫通知沒開。
    private func turnOn() async {
        choice.isOn = true
        let center = FixedReminders.shared.center
        var now = await center.permission()
        if now == .notAsked {
            now = await center.ask() ? .allowed : .denied
        }
        permission = now
    }

    /// 只看，不問。還沒問過的先當開著，等真的打開開關再問。
    private func check() async {
        let now = await FixedReminders.shared.center.permission()
        permission = now == .denied ? .denied : .allowed
    }

    private func openSettings() {
        guard let url = URL(string: UIApplication.openNotificationSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(Typo.footnote.font)
            .foregroundStyle(Theme.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
    }
}
