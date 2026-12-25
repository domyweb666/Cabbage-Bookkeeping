import AppIntents

/// 讓「記一筆」出現在「捷徑」App、Spotlight 和動作按鈕的捷徑清單裡，也可以跟 Siri 講。
/// 只編進 App（捷徑要放在 App 本體，不放小工具）；動作本身在 Shared/AddEntryIntent.swift。
/// 每一句都要有 App 的名字，系統才收。
struct BaicaiShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: AddEntryIntent(),
            phrases: [
                "用\(.applicationName)記一筆",
                "\(.applicationName)記一筆",
                "打開\(.applicationName)記帳",
            ],
            shortTitle: "記一筆",
            systemImageName: "square.and.pencil"
        )
    }
}
