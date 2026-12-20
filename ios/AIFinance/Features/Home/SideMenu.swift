import FinanceCore
import SwiftUI

// 主畫面左上的選單（主畫面 B，多米 2026-12-15）。從左邊滑出來，後面一層暗幕，點暗幕或往左拖就收起來。
// 設計稿：.uiux/改版設計-2026-12-15/canvas/project/NavB-Menu.dc.html
// iPhone 內建的選單（Menu）放不了「這個月花了多少」和右邊的小字，所以自己畫，做法照蒜日子的側邊欄。

extension Theme.Part {
    /// 選單每一列左邊圖示那一欄的寬，名稱才會對齊。
    static let menuIcon: CGFloat = 28
    /// 在列上開始拖、放手時按鈕也會收到一下點擊；拖完這麼久以內的點擊不算。
    static let menuTapGap: TimeInterval = 0.3
}

/// 選單裡的一項。
enum MenuItem: Hashable {
    case ledger
    case analysis
    case budget
    /// 對帳（水族館第一段，2026-12-20）。工具功能，水族館關掉也在。
    case reconcile
    case achievements
    case fixed
    case categories
    case savings
    case settings

    /// 分隔線上面那幾項，照設計稿的順序（對帳排在預算後面）。設定放在分隔線下面。
    static let upper: [MenuItem] = [
        .ledger, .analysis, .budget, .reconcile, .achievements, .fixed, .categories, .savings,
    ]

    var title: String {
        switch self {
        case .ledger: Words.Tab.ledger
        case .analysis: Words.Analysis.title
        case .budget: Words.Home.budget
        case .reconcile: Words.Reconcile.title
        case .achievements: Words.Achievements.title
        case .fixed: Words.Fixed.title
        case .categories: Words.Categories.title
        case .savings: Words.Saving.title
        case .settings: Words.Settings.title
        }
    }

    /// 圖示跟設定頁同一個功能用的一樣，換地方點也認得出來。
    var icon: String {
        switch self {
        case .ledger: "list.bullet"
        case .analysis: "chart.bar"
        case .budget: "creditcard"
        case .reconcile: "checkmark.shield"
        case .achievements: "rosette"
        case .fixed: "calendar.badge.clock"
        case .categories: "square.grid.2x2"
        case .savings: "banknote"
        case .settings: "gearshape"
        }
    }

    /// 點了要推進去的頁。明細就是主畫面、預算和對帳是彈出視窗，這三項沒有。
    var route: MenuRoute? {
        switch self {
        case .ledger, .budget, .reconcile: nil
        case .analysis: .analysis
        case .achievements: .achievements
        case .fixed: .fixed
        case .categories: .categories
        case .savings: .savings
        case .settings: .settings
        }
    }
}

/// 從主畫面推進去的頁（NavigationStack 的路徑）。
enum MenuRoute: Hashable {
    case analysis
    case achievements
    case fixed
    case categories
    case savings
    case settings
}

/// 蓋在整個畫面上：後面一層暗幕，左邊一條選單。
struct SideMenu: View {
    @Binding var isOpen: Bool
    let onPick: (MenuItem) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .leading) {
            if isOpen {
                Theme.scrim
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture { isOpen = false }
                    .accessibilityLabel(Words.Home.closeMenu)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityIdentifier("menuScrim")
                    .transition(.opacity)
                SideMenuPanel(close: { isOpen = false }, onPick: onPick)
                    // 螢幕窄的時候，右邊至少留一條暗幕點得到。
                    .containerRelativeFrame(.horizontal) { length, _ in
                        min(Theme.Part.menuWidth, length - Theme.Part.menuScrimMin)
                    }
                    // 開了「減少動態效果」就不滑，只淡入淡出。
                    .transition(reduceMotion ? .opacity : .move(edge: .leading))
                    // 收起來的途中也要壓在暗幕上面。
                    .zIndex(1)
            }
        }
        // 打開時是一層蓋上來的視窗：VoiceOver 只念選單和暗幕，不念後面的主畫面。
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(isOpen ? .isModal : [])
        .animation(Motion.sideMenu, value: isOpen)
    }
}

/// 選單本體：最上面帳本名和這個月花了多少，下面一列一列，分隔線下面是設定。
private struct SideMenuPanel: View {
    let close: () -> Void
    let onPick: (MenuItem) -> Void

    @Environment(LedgerModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 往左拖的距離（只會是 0 或負的）。放手就彈回 0，夠遠的話同時收起來。
    @GestureState(resetTransaction: SwiftUI.Transaction(animation: Motion.sideMenu)) private var drag: CGFloat = 0
    @State private var dragEndedAt = Date.distantPast
    /// 打開時讀屏的焦點先放在最上面的帳本名，不留在後面看不到的主畫面。
    @AccessibilityFocusState private var headerFocused: Bool

    private var center: AchievementCenter { .shared }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Gap.tight) {
                header
                    .padding(.horizontal, Gap.group)
                    .padding(.bottom, Gap.section)
                ForEach(MenuItem.upper, id: \.self) { item in
                    row(item)
                }
                RowDivider()
                    .padding(.horizontal, Gap.group)
                    .padding(.vertical, Gap.group)
                row(.settings)
            }
            .padding(.horizontal, Gap.group)
            .padding(.top, Gap.cardPad)
            .padding(.bottom, Gap.section)
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(maxHeight: .infinity)
        .background {
            UnevenRoundedRectangle(
                topLeadingRadius: 0, bottomLeadingRadius: 0,
                bottomTrailingRadius: Theme.Part.menuRadius, topTrailingRadius: Theme.Part.menuRadius,
                style: .continuous
            )
            .fill(Theme.card)
            .shadow(
                color: DomyTokens.Neutral.shadow.opacity(DomyTokens.Elevation.level2.opacity),
                radius: DomyTokens.Elevation.level2.radius,
                x: DomyTokens.Elevation.level2.y
            )
            .ignoresSafeArea()
        }
        .offset(x: drag)
        // 上下捲不算。往左拖得夠遠、或甩得夠快才收；往右拖不動。
        .simultaneousGesture(dragToClose)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, close)
        .accessibilityIdentifier("sideMenu")
        .onAppear { headerFocused = true }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: Gap.tight) {
            // 現在這本帳的名字。沒改過就是預設的「我的帳本」。
            Text(model.currentLedger.name)
                .font(Typo.title2.font)
                .foregroundStyle(Theme.primaryText)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($headerFocused)
            // 讀不出來的時候不寫 0 元，那是錯的。
            if !model.loadFailed {
                Text(Words.Home.monthSpent(Days.shortMonth(of: model.today), model.home.expense))
                    .font(Typo.subheadline.font.monospacedDigit())
                    .foregroundStyle(Theme.secondaryText)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// 選單的一列：圖示、名稱，右邊有的話放小字（還能花多少、成就幾個）。
    /// 明細是現在所在的主畫面，整列用淡梅紫標起來。字放大排不下時，小字換到名稱下面。
    private func row(_ item: MenuItem) -> some View {
        let isCurrent = item == .ledger
        let value = detail(of: item)
        return Button {
            // 從這一列上開始拖、放手時按鈕也會收到點擊，那一次不算。
            guard drag == 0, Date().timeIntervalSince(dragEndedAt) > Theme.Part.menuTapGap else { return }
            onPick(item)
        } label: {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Gap.group) {
                    nameLabel(item, isCurrent: isCurrent)
                    Spacer(minLength: Gap.item)
                    valueView(item, value: value)
                }
                VStack(alignment: .leading, spacing: Gap.tight) {
                    nameLabel(item, isCurrent: isCurrent)
                    valueView(item, value: value)
                        .padding(.leading, Theme.Part.menuIcon + Gap.group)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .foregroundStyle(isCurrent ? Theme.accentStrong : Theme.primaryText)
            .padding(.horizontal, Gap.group)
            .padding(.vertical, Gap.item)
            .frame(maxWidth: .infinity, minHeight: Metric.row, alignment: .leading)
            .background(
                isCurrent ? Theme.accentSoft : Color.clear,
                in: RoundedRectangle(cornerRadius: Theme.keyRadius, style: .continuous)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.row)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(item, value: value))
        .accessibilityAddTraits(isCurrent ? [.isButton, .isSelected] : [.isButton])
        .accessibilityIdentifier("menu_\(item.title)")
    }

    private func nameLabel(_ item: MenuItem, isCurrent: Bool) -> some View {
        HStack(spacing: Gap.group) {
            Image(systemName: item.icon)
                .font(Typo.body.font)
                // 圖示那一欄寬度固定，放大到這裡為止，名稱才對得齊。
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                .frame(width: Theme.Part.menuIcon)
                .accessibilityHidden(true)
            Text(item.title)
                .font(Typo.body.font.weight(isCurrent ? .semibold : .regular))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private func valueView(_ item: MenuItem, value: String?) -> some View {
        if item == .achievements || value != nil {
            HStack(spacing: Gap.item) {
                if item == .achievements, center.hasFresh {
                    AchievementDot()
                }
                if let value {
                    Text(value)
                        .font(Typo.subheadline.font.monospacedDigit())
                        .foregroundStyle(Theme.secondaryText)
                        .lineLimit(1)
                }
            }
        }
    }

    /// 右邊的小字。預算：還能花多少或超出多少，沒訂就不寫；對帳：這週對了沒，還沒對過不寫；成就：拿到幾個。
    private func detail(of item: MenuItem) -> String? {
        switch item {
        case .budget:
            guard !model.loadFailed, let status = model.home.budget else { return nil }
            return Words.Home.budgetValue(status)
        case .reconcile:
            guard !model.loadFailed, model.hasReconciled else { return nil }
            return model.reconciledThisWeek ? Words.Reconcile.menuDone : Words.Reconcile.menuTodo
        case .achievements:
            return Words.Achievements.score(center.unlockedCount, of: Achievement.all.count)
        default:
            return nil
        }
    }

    private func spoken(_ item: MenuItem, value: String?) -> String {
        if item == .achievements, let value {
            return Words.Achievements.rowSpoken(score: value, hasNew: center.hasFresh)
        }
        return [item.title, value].compactMap { $0 }.joined(separator: "，")
    }

    private var dragToClose: some Gesture {
        DragGesture(minimumDistance: Theme.Part.menuDragStart)
            .updating($drag) { value, offset, transaction in
                let across = value.translation.width
                guard abs(value.translation.height) < abs(across) else { return }
                // 放手後的動畫接著手指的速度走；減少動態時一樣跟手，只是不接速度。
                transaction.tracksVelocity = !reduceMotion
                offset = min(0, across)
            }
            .onEnded { value in
                let across = value.translation.width
                guard abs(value.translation.height) < abs(across) else { return }
                dragEndedAt = Date()
                let far = -across > Theme.Part.menuWidth * Theme.Part.menuCloseFraction
                let flung = -value.predictedEndTranslation.width > Theme.Part.menuWidth / 2
                if far || flung { close() }
            }
    }
}
