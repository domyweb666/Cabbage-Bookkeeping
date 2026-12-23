import FinanceCore
import StoreKit
import SwiftUI
import UIKit
import UpdateNotice
import VeggieKit

/// 設定頁照蔬菜家族的順序：app 專屬 → 一般 → 資料 → 購買 → 支援 → 關於 → 頁尾。
/// 只放現在真的能用的列。寄信回饋、評分、分享、隱私權政策等 Veggie.swift 填了值再加。
struct SettingsView: View {
    @Environment(LedgerModel.self) private var model
    @AppStorage(Appearance.storageKey) private var appearance = Appearance.system
    @AppStorage(VeggieHaptics.storageKey) private var haptics = true
    /// 多米回了幾則還沒讀，所有回報加起來（App 回到前景時問官網、清單頁撈到時加總，SupportChatUnread 存的）
    @AppStorage(SupportChatSetup.unreadKey) private var supportUnread = 0
    /// App Store 有新版本時要不要提醒。關掉就不查、不提醒（Packages/UpdateNotice 讀同一個鍵）。
    @AppStorage(UpdateNoticeSetup.enabledKey) private var productUpdates = true
    /// 水族館（遊戲層）開著沒有。沒存過算開著；關掉後記帳、預算、分析、對帳都照舊（Data/GameLayer.swift）。
    @AppStorage(GameLayer.storageKey) private var aquariumOn = true

    @State private var exportFile: ExportFile?
    @State private var alertText: String?
    @State private var showsFull = false
    @State private var showsManage = false
    @State private var confirmDelete = false
    @State private var confirmDeleteAgain = false

    private let config = VeggieConfig.baicai

    /// 匯出的是全部帳本的，所以看全部帳本有沒有紀錄。
    private var canExport: Bool { model.hasAnyRecord && !model.loadFailed }

    /// 從主畫面左上選單推進來（主畫面 B，2026-12-15），用外面那個 NavigationStack，自己不再包一層。
    /// 導覽列寫「設定」、左上角回主畫面；下面各列照舊推進各自的頁。
    var body: some View {
        DomyPage(background: Theme.background, bottomInset: 0) {
            appSection
            generalSection
            dataSection
            purchaseSection
            supportSection
            aboutSection
            updateTestSection
            VeggieFooter(config: config, logo: Image("AppLogo")) {
                model.notice($0)
                // 這個回呼只有長按版本號、複製好版本資訊時才會來。有一個秘密成就看這件事。
                AchievementCenter.shared.recordVersionCopied()
            }
            .buttonStyle(.plain)
        }
        .navigationTitle(Words.Settings.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .safeAreaInset(edge: .bottom) {
            ToastSlot().padding(.horizontal, Gap.screenMargin)
        }
        // 問兩次，兩次的按鈕字不同；第一次附「先匯出」。讀不出來時匯出會是空的，就不附。
        .alert(Words.Settings.eraseTitle, isPresented: $confirmDelete) {
            if !model.loadFailed {
                Button(Words.Settings.exportFirst) { export() }
            }
            Button(Words.Settings.eraseContinue, role: .destructive) { confirmDeleteAgain = true }
            Button(Words.cancel, role: .cancel) {}
        } message: {
            Text(Words.Settings.eraseMessage + SharedLedgers.shared.eraseWarning)
        }
        .alert(Words.Settings.eraseAgainTitle, isPresented: $confirmDeleteAgain) {
            Button(Words.Settings.eraseConfirm, role: .destructive) {
                let erased = model.deleteAll()
                if erased { SharedLedgers.shared.leaveAll() }
                alertText = erased ? Words.Settings.erased : Words.Failure.eraseAll
            }
            Button(Words.cancel, role: .cancel) {}
        }
        .alert(alertText ?? "", isPresented: Binding(get: { alertText != nil }, set: { if !$0 { alertText = nil } })) {
            Button(Words.ok, role: .cancel) {}
        }
        .sheet(item: $exportFile) { ActivityView(url: $0.url) }
        .sheet(isPresented: $showsFull) { FullVersionSheet() }
        // 系統的管理訂閱畫面：換年月、取消都在裡面。關掉後重問一次。
        .manageSubscriptionsSheet(isPresented: $showsManage)
        .onChange(of: showsManage) { _, isShown in
            if !isShown { Task { await FullVersion.shared.refresh() } }
        }
        .veggieStyle(.baicai)
        .tint(Theme.accent)
    }

    /// 這一區只剩帳本。常用分類、固定支出、存錢、成就在左上選單裡，多米 2026-12-22 說兩邊不要重複，設定頁的拿掉。
    private var appSection: some View {
        RowCard(Words.Settings.appSection) {
            // 右邊寫現在這本，點進去換、新增、改名字、刪除。
            NavigationLink {
                LedgerListView()
            } label: {
                VeggieRow(
                    icon: "book.closed", title: Words.Ledgers.title, value: model.currentLedger.name, accessory: .push
                )
            }
            .buttonStyle(.row)
            .accessibilityIdentifier("ledgersRow")
        }
    }

    /// 一般。水族館准出現的時候（畫面測試預設不准，AppConfig.aquarium）多一列開關，卡片下面一句說明關掉會怎樣。
    private var generalSection: some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            generalCard
            if GameLayer.allowed {
                Text(Words.Aquarium.settingsNote)
                    .font(Typo.footnote.font)
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("settings_aquariumNote")
            }
        }
    }

    private var generalCard: some View {
        RowCard(VeggieText.general) {
            Menu {
                Picker(VeggieText.appearance, selection: $appearance) {
                    ForEach(Appearance.allCases) { option in
                        Text(option.title).tag(option)
                    }
                }
            } label: {
                VeggieRow(icon: "circle.lefthalf.filled", title: VeggieText.appearance, value: appearance.title)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("appearanceRow")
            .onChange(of: appearance) { _, value in
                value.apply()
            }
            RowDivider()
            VeggieToggleRow(icon: "iphone.radiowaves.left.and.right", title: VeggieText.haptics, isOn: $haptics)
            RowDivider()
            VeggieToggleRow(icon: "bell.badge", title: UpdateNoticeText.settingsTitle, isOn: $productUpdates)
            if GameLayer.allowed {
                RowDivider()
                VeggieToggleRow(icon: "fish", title: Words.Aquarium.title, isOn: $aquariumOn)
                    .accessibilityIdentifier("settings_aquarium")
            }
        }
    }

    private var dataSection: some View {
        RowCard(VeggieText.data) {
            Button {
                export()
            } label: {
                VeggieRow(icon: "square.and.arrow.up", title: VeggieText.exportData)
                    .opacity(canExport ? 1 : Motion.pressOpacity / 2)
            }
            .buttonStyle(.row)
            .disabled(!canExport)
            .accessibilityIdentifier("exportButton")
            RowDivider()
            Button {
                confirmDelete = true
            } label: {
                VeggieRow(icon: "trash", title: VeggieText.eraseAll, destructive: true)
            }
            .buttonStyle(.row)
            .accessibilityIdentifier("deleteAllButton")
        }
    }

    /// 完整版（自動續訂）和恢復購買。有沒有訂都看得到恢復，訂閱中才有「管理訂閱」。
    private var purchaseSection: some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            RowCard(VeggieText.purchase) {
                Button {
                    showsFull = true
                } label: {
                    VeggieRow(
                        icon: "checkmark.seal", title: Words.Store.title,
                        value: fullStatus
                    )
                }
                .buttonStyle(.row)
                .accessibilityIdentifier("fullVersionRow")
                RowDivider()
                if FullVersion.shared.isSubscribed {
                    Button {
                        showsManage = true
                    } label: {
                        VeggieRow(icon: "creditcard", title: Words.Store.manage)
                    }
                    .buttonStyle(.row)
                    .accessibilityIdentifier("manageSubscriptionRow")
                    RowDivider()
                }
                Button {
                    Task {
                        await FullVersion.shared.restore()
                        alertText = FullVersion.shared.message?.text
                    }
                } label: {
                    VeggieRow(icon: "arrow.clockwise", title: VeggieText.restore)
                }
                .buttonStyle(.row)
                .disabled(FullVersion.shared.isBusy)
                .accessibilityIdentifier("restoreRow")
            }
            Text(Words.Store.settingsNote)
                .font(Typo.footnote.font)
                .foregroundStyle(Theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// 沒訂過、還沒問到都不寫。
    private var fullStatus: String? {
        switch FullVersion.shared.status {
        case .subscribed: Words.Store.subscribed
        case .expired: Words.Store.expired
        case .free, .unknown: nil
        }
    }

    /// 支援對話：點進去是「我的回報」清單，再點一張（或「回報新問題」）才是對話頁。
    /// 白菜沒有分頁列，onChatVisible 不用接。原本沒有寄信回饋的列（Veggie.swift 的 supportEmail 是 nil）
    @ViewBuilder private var supportSection: some View {
        if let chat = SupportChatSetup.config {
            VStack(alignment: .leading, spacing: Gap.item) {
                RowCard(VeggieText.support) {
                    NavigationLink {
                        SupportChatListView(config: chat, style: SupportChatSetup.style)
                            .toolbar(.visible, for: .navigationBar)
                    } label: {
                        VeggieRow(
                            icon: "bubble.left",
                            title: SupportChatText.title,
                            value: supportUnread > 0 ? SupportChatText.unreadBadge(supportUnread) : nil,
                            accessory: .push
                        )
                    }
                    .buttonStyle(.row)
                    .accessibilityIdentifier("supportChatRow")
                }
                Text(SupportChatText.settingsFooter)
                    .font(Typo.footnote.font)
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var aboutSection: some View {
        RowCard(VeggieText.about) {
            if !VeggieApp.others(excluding: config.slug).isEmpty {
                NavigationLink {
                    VeggieFamilyView(config: config)
                        .toolbar(.visible, for: .navigationBar)
                } label: {
                    VeggieRow(icon: "carrot", title: VeggieText.family, accessory: .push)
                }
                .buttonStyle(.row)
                .accessibilityIdentifier("familyRow")
                RowDivider()
            }
            NavigationLink {
                PrivacyView()
            } label: {
                VeggieRow(icon: "hand.raised", title: Words.Settings.privacy, accessory: .push)
            }
            .buttonStyle(.row)
        }
    }

    /// 更新提示的測試開關：只在 Debug 和 TestFlight 版出現，App Store 下載的版本看不到。
    @ViewBuilder private var updateTestSection: some View {
        if UpdateNoticeSetup.showsTestTools {
            VStack(alignment: .leading, spacing: Gap.item) {
                RowCard(UpdateNoticeText.testSection) {
                    Button {
                        UpdateNoticeSetup.center.simulateUpdate()
                    } label: {
                        VeggieRow(icon: "arrow.down.circle", title: UpdateNoticeText.simulateUpdate)
                    }
                    .buttonStyle(.row)
                    .accessibilityIdentifier("updateSimulatePrompt")
                    RowDivider()
                    Button {
                        UpdateNoticeSetup.center.simulateWhatsNew()
                    } label: {
                        VeggieRow(icon: "sparkles", title: UpdateNoticeText.simulateWhatsNew)
                    }
                    .buttonStyle(.row)
                    .accessibilityIdentifier("updateSimulateWhatsNew")
                    RowDivider()
                    Button {
                        UpdateNoticeSetup.center.clearRecords()
                        model.notice(UpdateNoticeText.cleared)
                    } label: {
                        VeggieRow(icon: "arrow.counterclockwise", title: UpdateNoticeText.clearRecords)
                    }
                    .buttonStyle(.row)
                    .accessibilityIdentifier("updateClearRecords")
                }
                Text(UpdateNoticeText.testFooter)
                    .font(Typo.footnote.font)
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func export() {
        do {
            exportFile = ExportFile(url: try model.exportCSV())
            // 匯出檔做好了，記一次（成就「留一手」）。橫幅會等分享面板收了才出來。
            AchievementCenter.shared.recordExport()
        } catch {
            alertText = Words.Failure.export
        }
    }
}

struct ExportFile: Identifiable {
    let id = UUID()
    let url: URL
}

/// 系統的分享面板。
struct ActivityView: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

struct PrivacyView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Gap.group) {
                ForEach(Words.Settings.privacyLines, id: \.self) { line in
                    Text(line)
                        .font(Typo.subheadline.font)
                        .foregroundStyle(Theme.primaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
            .padding(Gap.screenMargin)
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle(Words.Settings.privacy)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }
}
