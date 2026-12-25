import SwiftUI

/// 記帳水族館的手錶 app：只做「記一筆支出」。跟著 iPhone 的 app 一起裝，不能單獨用。
/// 買了完整版才能記（買斷的鎖在 iPhone，手錶只聽 iPhone 說買了沒）。
@main
struct BaicaiWatchApp: App {
    @State private var store = WatchStore.shared

    init() {
        WatchStore.shared.start()
    }

    var body: some Scene {
        WindowGroup {
            WatchRootView()
                .environment(store)
        }
    }
}

/// 照現在的狀態選畫面：能記就是記一筆，不能記就是一句話。
struct WatchRootView: View {
    @Environment(WatchStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            switch store.status {
            case .ready: WatchEntryFlow()
            case .locked: WatchMessage(text: WatchWords.locked, pending: store.pending)
            case .waiting: WatchMessage(text: WatchWords.waiting, pending: store.pending)
            case .needsUpdate: WatchMessage(text: WatchWords.needsUpdate, pending: store.pending)
            }
        }
        .onChange(of: scenePhase) { _, phase in
            // 抬手回到 app：重讀手機最後送來的，重數還沒送到的。
            if phase == .active { store.sync() }
        }
    }
}

/// 只有一句話的那一頁。退款之後還有沒送到的帳，下面多一行小字（那些照樣會記進去）。
struct WatchMessage: View {
    let text: String
    let pending: Int

    var body: some View {
        ScrollView {
            VStack(spacing: WatchTheme.messageGap) {
                Text(text)
                    .font(.body)
                    .multilineTextAlignment(.center)
                if pending > 0 {
                    Text(WatchWords.pending(pending))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, WatchTheme.messageGap)
        }
    }
}
