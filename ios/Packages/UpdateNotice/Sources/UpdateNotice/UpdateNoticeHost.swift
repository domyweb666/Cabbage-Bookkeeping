#if canImport(UIKit)
import SwiftUI
import UIKit

public extension View {
    /// 掛在 app 最外層的主畫面上，一個 app 掛一次。
    /// 主畫面出來時決定要不要顯示新功能頁、去查有沒有新版本；回到前景時今天還沒查過會再查。
    /// 要顯示的視窗等「沒有別的視窗開著」才升起來，不會蓋到使用者正在用的畫面（例如開 app 自動彈出的記一筆）。
    /// - hasExistingData: app 裡是不是已經有使用者的資料，只在主畫面出來那一下問一次。
    func updateNoticeHost(
        _ center: UpdateNoticeCenter,
        style: UpdateNoticeStyle,
        hasExistingData: @escaping () -> Bool
    ) -> some View {
        modifier(UpdateNoticeHost(center: center, style: style, hasExistingData: hasExistingData))
    }
}

struct UpdateNoticeHost: ViewModifier {
    let center: UpdateNoticeCenter
    let style: UpdateNoticeStyle
    let hasExistingData: () -> Bool

    @Environment(\.scenePhase) private var scenePhase
    /// 現在升起來的那一張。nil 就是沒有。
    @State private var shown: UpdateNoticeCenter.Notice?

    func body(content: Content) -> some View {
        content
            .onAppear {
                center.start(hasExistingData: hasExistingData())
            }
            // 查詢放背景，不擋開啟畫面。
            .task {
                await center.checkIfDue()
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    Task { await center.checkIfDue() }
                }
            }
            // 排著的有變（serial 變了）才重新跑；正在等的那一次會被取消，換新的接手。
            .task(id: center.serial) {
                await showNext()
            }
            .sheet(item: $shown, onDismiss: { center.noticeClosed() }, content: { notice in
                sheet(for: notice)
            })
    }

    @ViewBuilder
    private func sheet(for notice: UpdateNoticeCenter.Notice) -> some View {
        switch notice {
        case .whatsNew(let version, let lines):
            WhatsNewView(appName: center.config.appName, version: version, lines: lines, style: style)
        case .update(let version, let url):
            UpdatePromptView(appName: center.config.appName, version: version, url: url, style: style)
        }
    }

    /// 有別的視窗開著（記一筆、分享面板、確認框）就等它收了再出現：人正在填東西時不打斷。
    private func showNext() async {
        guard center.hasPending, shown == nil else { return }
        try? await Task.sleep(for: UpdateNoticeMetric.settle)
        while !Task.isCancelled, Self.hasPresentedScreen {
            try? await Task.sleep(for: UpdateNoticeMetric.poll)
        }
        if Task.isCancelled || shown != nil { return }
        shown = center.take()
    }

    /// 現在有沒有彈出來的畫面。
    @MainActor
    private static var hasPresentedScreen: Bool {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .contains { $0.rootViewController?.presentedViewController != nil }
    }
}
#endif
