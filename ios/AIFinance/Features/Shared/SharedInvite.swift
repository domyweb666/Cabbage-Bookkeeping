import CloudKit
import FinanceCore
import SwiftUI
import UIKit

/// 邀請：系統的邀請畫面，和對方點連結之後 App 收到的那一下。
@MainActor
enum SharedInvite {
    typealias Metadata = CKShare.Metadata
    typealias Share = CKShare

    /// 點連結打開 App 時資料還在讀，先放著，讀好了再加入。
    static var waiting: Metadata?

    /// 要打開系統邀請畫面的那一本。
    struct Sheet: Identifiable {
        let ledger: Ledger
        let share: CKShare
        let container: CKContainer

        var id: UUID { ledger.id }
    }
}

/// 蘋果內建的邀請畫面：加人、看誰加入了、移出、停止共用都在裡面。
struct SharedInviteSheet: UIViewControllerRepresentable {
    let sheet: SharedInvite.Sheet
    let onChange: (CKShare) -> Void
    let onStop: () -> Void
    let onFail: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> UICloudSharingController {
        let controller = UICloudSharingController(share: sheet.share, container: sheet.container)
        controller.availablePermissions = [.allowPrivate, .allowReadWrite]
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: UICloudSharingController, context: Context) {}

    final class Coordinator: NSObject, UICloudSharingControllerDelegate {
        private let parent: SharedInviteSheet

        init(_ parent: SharedInviteSheet) { self.parent = parent }

        func itemTitle(for controller: UICloudSharingController) -> String? { parent.sheet.ledger.name }

        func cloudSharingController(_ controller: UICloudSharingController, failedToSaveShareWithError error: any Error) {
            parent.onFail()
        }

        func cloudSharingControllerDidSaveShare(_ controller: UICloudSharingController) {
            if let share = controller.share { parent.onChange(share) }
        }

        func cloudSharingControllerDidStopSharing(_ controller: UICloudSharingController) { parent.onStop() }
    }
}

/// 接邀請連結，沒開放共用時不接。另外在啟動時設好「app 開著也顯示到期提醒」。
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        // 對方改了帳，iCloud 用不出聲的通知叫醒 App。不會跳出詢問。
        if SharedLedgers.isCloudReady { application.registerForRemoteNotifications() }
        // 固定支出的到期提醒，app 開著時也要跳出來（Features/Fixed/FixedReminders.swift）。
        ForegroundReminders.install()
        return true
    }

    func application(
        _ application: UIApplication, configurationForConnecting session: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: session.role)
        if SharedLedgers.isCloudReady { configuration.delegateClass = SceneDelegate.self }
        return configuration
    }
}

final class SceneDelegate: NSObject, UIWindowSceneDelegate {
    /// App 沒開著，點連結才打開。
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        if let metadata = options.cloudKitShareMetadata { SharedLedgers.shared.open(metadata) }
    }

    /// App 本來就開著。
    func windowScene(_ windowScene: UIWindowScene, userDidAcceptCloudKitShareWith metadata: CKShare.Metadata) {
        SharedLedgers.shared.open(metadata)
    }
}
