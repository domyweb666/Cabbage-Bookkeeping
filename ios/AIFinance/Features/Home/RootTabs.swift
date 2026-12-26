import SwiftUI

// 底部的分頁列：水族館、記一筆、帳本（多米 2026-12-25 介面重新規劃）。
// 只放在兩個根頁自己的底部，推進去的頁（分析、設定、收藏）沒有。

enum RootTab: Hashable {
    case museum
    case ledger
}

/// 從帳本推進去的頁（NavigationStack 的路徑）。預算、對帳、存錢是彈出視窗，不在這裡。
enum MenuRoute: Hashable {
    case analysis
    case settings
}

extension EnvironmentValues {
    /// 打開對帳視窗。視窗掛在 RootView 上，收掉之後才接得到「自己補記」。
    @Entry var openReconcile: () -> Void = {}
    /// 打開某個月（yyyy-MM-01）的月結。視窗也掛在 RootView 上，結完那一列不見了視窗還在。
    @Entry var closeMonth: (String) -> Void = { _ in }
}

extension Theme.Part {
    /// 分頁列中間那顆圓的加號。
    static let tabEntry: CGFloat = 56
}

struct RootTabBar: View {
    let tab: RootTab
    /// 水族館關著時沒有那一格。
    let showsMuseum: Bool
    let onPick: (RootTab) -> Void
    let onEntry: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            if showsMuseum {
                cell(.museum, title: Words.Home.tabMuseum, icon: "fish", id: "tab-museum")
            } else {
                // 空一格，加號照樣在正中間。
                Color.clear.frame(maxWidth: .infinity, maxHeight: Metric.tabBar)
            }
            entryButton
            cell(.ledger, title: Words.Tab.ledger, icon: "list.bullet", id: "tab-ledger")
        }
        .padding(.horizontal, Gap.group)
        .frame(maxWidth: .infinity, minHeight: Metric.tabBar)
        .modifier(MuseumLifted(fill: Theme.card, shape: Capsule()))
        // 字放大到這裡為止，再大就長按看系統的放大檢視。
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func cell(_ target: RootTab, title: String, icon: String, id: String) -> some View {
        let isOn = target == tab
        return Button {
            guard !isOn else { return }
            Haptics.selected()
            onPick(target)
        } label: {
            VStack(spacing: Gap.tight) {
                Image(systemName: icon)
                    .font(Typo.body.font)
                Text(title)
                    .font(Typo.caption.font)
                    .lineLimit(1)
            }
            .foregroundStyle(isOn ? Theme.accent : Theme.secondaryText)
            .frame(maxWidth: .infinity, minHeight: Metric.tabBar)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : [.isButton])
        .accessibilityShowsLargeContentViewer {
            Label(title, systemImage: icon)
        }
        .accessibilityIdentifier(id)
    }

    /// 帳本頁用金黃；館裡金黃留給下面那張卡的主按鈕，這顆用深藍綠。
    private var entryButton: some View {
        let isGold = tab == .ledger
        return Button {
            Haptics.selected()
            onEntry()
        } label: {
            Image(systemName: "plus")
                .font(Typo.title3.font.weight(.bold))
                .foregroundStyle(isGold ? Theme.onAccent : Theme.card)
                .frame(width: Theme.Part.tabEntry, height: Theme.Part.tabEntry)
                .background(isGold ? Theme.accentFill : Theme.accent, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Words.Tab.entry)
        .accessibilityAddTraits(.isButton)
        .accessibilityShowsLargeContentViewer {
            Label(Words.Tab.entry, systemImage: "plus")
        }
        .accessibilityIdentifier("entryButton")
    }
}
