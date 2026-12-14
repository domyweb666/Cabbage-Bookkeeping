import SwiftUI
import UIKit

/// 分頁列「記一筆」那一格，在 UIKit 這一層就不讓它被選到（多米 2026-12-15：按記一筆彈出來很不順）。
///
/// 為什麼要這樣：RootView 原本只在 SwiftUI 的 selection 上擋。但系統的分頁列（UITabBarController）
/// 那時已經先切到那一格了：空白的底色頁閃一下、選取框滑過去又滑回來，同時記一筆視窗正在升起來，
/// 兩個動畫疊在一起。在 UIKit 問「可不可以選這一格」的時候就回答不行，分頁列從頭到尾不動，只剩視窗升起來這一個動畫。
///
/// 怎麼做：一個看不到的小元件放在 TabView 的背景，出現後找到那個 UITabBarController，
/// 把它的 delegate 換成 TabGate。TabGate 只回答「選不選得到」這一題，其他訊息原封不動轉給原本的 delegate
/// （SwiftUI 自己要靠它知道使用者切到哪一頁，不能斷）。
///
/// 這一段沒有真機驗過，寫得保守：找不到 UITabBarController、或 delegate 被系統換回去的時候，
/// 什麼都不會壞，RootView 原本在 selection 上的擋法照舊有效，只是回到原本的樣子。
struct EntryTabGuard: UIViewControllerRepresentable {
    /// 記一筆是分頁列的第幾格（從 0 算）。
    let index: Int
    /// 點到那一格時要做的事。
    let onTap: () -> Void

    func makeCoordinator() -> TabGate { TabGate() }

    func makeUIViewController(context: Context) -> Probe {
        let probe = Probe()
        probe.gate = context.coordinator
        context.coordinator.index = index
        context.coordinator.onTap = onTap
        return probe
    }

    func updateUIViewController(_ probe: Probe, context: Context) {
        context.coordinator.index = index
        context.coordinator.onTap = onTap
        // 畫面每次更新都再看一眼：delegate 被換回去的話重新接上。
        probe.attach()
    }

    static func dismantleUIViewController(_ probe: Probe, coordinator: TabGate) {
        probe.detach()
    }

    /// 看不到、不收觸控的空畫面，只用來找分頁列。
    final class Probe: UIViewController {
        /// SwiftUI 的 Coordinator 留著它（強參照）。UITabBarController 的 delegate 是弱參照，這裡不留的話馬上就沒了。
        var gate: TabGate?
        private weak var tabs: UITabBarController?

        override func viewDidLoad() {
            super.viewDidLoad()
            view.isUserInteractionEnabled = false
            view.backgroundColor = .clear
        }

        override func didMove(toParent parent: UIViewController?) {
            super.didMove(toParent: parent)
            attach()
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            attach()
        }

        override func viewDidLayoutSubviews() {
            super.viewDidLayoutSubviews()
            attach()
        }

        /// 找到分頁列就把 TabGate 接上去。已經接好就什麼都不做，可以放心重複叫。
        func attach() {
            guard let gate else { return }
            if tabs == nil { tabs = findTabs() }
            guard let tabs else { return }
            let current = tabs.delegate
            // 已經是我們了。
            if current === gate { return }
            // 先記下原本的，再換上去：UIKit 在換 delegate 的那一刻問「你會回答哪些訊息」，那時就要答得出來。
            gate.original = current
            tabs.delegate = gate
        }

        /// 畫面拆掉時把原本的 delegate 接回去。
        func detach() {
            guard let gate, let tabs, tabs.delegate === gate else { return }
            tabs.delegate = gate.original as? UITabBarControllerDelegate
        }

        /// TabView 背景裡的元件跟分頁列是兄弟，不是它的小孩，所以往上找通常找不到；
        /// 找不到就從這個視窗最底層的畫面往下找第一個 UITabBarController。
        private func findTabs() -> UITabBarController? {
            var up = parent
            while let controller = up {
                if let found = controller as? UITabBarController { return found }
                up = controller.parent
            }
            guard let root = view.window?.rootViewController else { return nil }
            return Self.firstTabs(under: root)
        }

        private static func firstTabs(under controller: UIViewController) -> UITabBarController? {
            if let found = controller as? UITabBarController { return found }
            for child in controller.children {
                if let found = firstTabs(under: child) { return found }
            }
            return nil
        }
    }
}

/// 站在 UITabBarController 和它原本的 delegate 中間。
/// 只有「可不可以選這一格」自己回答；其他訊息自己不處理，交給原本的 delegate。
///
/// 故意不在這一行寫 UITabBarControllerDelegate，寫在下面的 extension：
/// 寫在這一行的話整個類別會被當成只能在主執行緒用，覆寫 NSObject 的 responds(to:) 會編不過。
final class TabGate: NSObject {
    /// 原本的 delegate（SwiftUI 的）。弱參照，不改變它本來活多久。
    weak var original: NSObjectProtocol?
    var index = 1
    var onTap: () -> Void = {}
    /// 上一次擋下來是什麼時候。新舊兩種問法可能為同一下各問一次，太近的第二次不重複觸發。
    private var lastFired: CFTimeInterval = 0
    private static let repeatWindow: CFTimeInterval = 0.3

    /// 原本的 delegate 會回答的，我們也說會（然後轉給它）。
    override func responds(to aSelector: Selector!) -> Bool {
        if super.responds(to: aSelector) { return true }
        return original?.responds(to: aSelector) ?? false
    }

    /// 自己沒寫的訊息，整個交給原本的 delegate。
    override func forwardingTarget(for aSelector: Selector!) -> Any? {
        if let original, original.responds(to: aSelector) { return original }
        return super.forwardingTarget(for: aSelector)
    }

    /// 點到記一筆那一格：不選它，改做 onTap（彈出記一筆）。
    fileprivate func blocked() {
        let now = CACurrentMediaTime()
        guard now - lastFired > Self.repeatWindow else { return }
        lastFired = now
        onTap()
    }
}

extension TabGate: UITabBarControllerDelegate {
    /// iOS 17 的問法。
    func tabBarController(_ tabBarController: UITabBarController, shouldSelect viewController: UIViewController) -> Bool {
        if let picked = tabBarController.viewControllers?.firstIndex(of: viewController), picked == index {
            blocked()
            return false
        }
        // 其他格照原本的 delegate 說的；它沒意見就可以選。
        let asked = (original as? UITabBarControllerDelegate)?.tabBarController?(tabBarController, shouldSelect: viewController)
        return asked ?? true
    }

    /// iOS 18 起多的問法（分頁用 UITab 表示）。
    @available(iOS 18.0, *)
    func tabBarController(_ tabBarController: UITabBarController, shouldSelectTab tab: UITab) -> Bool {
        if let picked = tabBarController.tabs.firstIndex(where: { $0 === tab }), picked == index {
            blocked()
            return false
        }
        let asked = (original as? UITabBarControllerDelegate)?.tabBarController?(tabBarController, shouldSelectTab: tab)
        return asked ?? true
    }
}
