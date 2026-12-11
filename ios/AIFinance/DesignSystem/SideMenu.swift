import SwiftUI

/// 多米 2026-12-10：拿掉下面的分頁列，改成一個主畫面加側邊選單。
/// 打開 app 就是主畫面；左上角的選單鈕拉出側邊選單，換到分析、預算、成就、設定。
/// 記一筆不是一頁：主畫面最下面一顆大按鈕，點了彈出記一筆視窗。
enum Page: String, CaseIterable, Identifiable, Hashable {
    case home
    case analysis
    case budget
    case achievements
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: Words.Menu.home
        case .analysis: Words.Menu.analysis
        case .budget: Words.Menu.budget
        case .achievements: Words.Menu.achievements
        case .settings: Words.Menu.settings
        }
    }

    var icon: String {
        switch self {
        case .home: "house.fill"
        case .analysis: "chart.bar.fill"
        case .budget: "target"
        case .achievements: "trophy.fill"
        case .settings: "gearshape.fill"
        }
    }
}

extension EnvironmentValues {
    /// 這一頁是不是現在看得到的那頁。藏起來的頁用它關掉只該出現一次的東西（提示條、廣告）。
    @Entry var isCurrentPage = true
    /// 打開側邊選單。每一頁左上角的選單鈕呼叫它。
    @Entry var openMenu: () -> Void = {}
}

/// 每一頁左上角的選單鈕。
struct MenuButton: View {
    @Environment(\.openMenu) private var openMenu

    var body: some View {
        Button {
            Haptics.selected()
            openMenu()
        } label: {
            Image(systemName: "line.3.horizontal")
                .font(Typo.title3.font.weight(.medium))
                .foregroundStyle(Theme.primaryText)
                .frame(width: Metric.touch, height: Metric.touch)
                .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityLabel(Words.Menu.open)
        .accessibilityIdentifier("menuButton")
    }
}

/// 頁面最上面一條細的頂列：左邊選單鈕，中間小小的頁名，右邊可以放一顆按鈕。不放大字標題（多米 2026-12-10）。
struct PageTopBar<Trailing: View>: View {
    let title: String
    let trailing: Trailing

    init(_ title: String, @ViewBuilder trailing: () -> Trailing = { EmptyView() }) {
        self.title = title
        self.trailing = trailing()
    }

    var body: some View {
        ZStack {
            Text(title)
                .font(Typo.headline.font)
                .foregroundStyle(Theme.primaryText)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("pageTitle")
            HStack {
                MenuButton()
                Spacer(minLength: 0)
                trailing
            }
        }
        .padding(.horizontal, Gap.screenMargin - Gap.item)
        .frame(minHeight: Metric.touch)
        // 底色往上蓋到狀態列，捲動的內容不會從時間後面透出來。
        .background(Theme.background.ignoresSafeArea(edges: .top))
    }
}

/// 有頂列的一頁：頂列固定，下面捲。分析、預算、成就、設定共用。
struct MenuPage<Content: View>: View {
    let title: String
    let content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Gap.section) {
                content
            }
            .padding(.horizontal, Gap.screenMargin)
            .padding(.top, Gap.item)
            .padding(.bottom, Theme.pageBottom)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(Theme.background.ignoresSafeArea())
        .safeAreaInset(edge: .top, spacing: 0) { PageTopBar(title) }
    }
}

/// 側邊選單：從左邊滑出來，右邊一層暗色，點暗色或往左滑就收起來。
struct SideMenu: View {
    @Binding var page: Page
    @Binding var isOpen: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @GestureState private var drag: CGFloat = 0

    var body: some View {
        ZStack(alignment: .leading) {
            if isOpen {
                Color.black.opacity(MenuSize.dim)
                    .ignoresSafeArea()
                    .onTapGesture { close() }
                    .accessibilityLabel(Words.Menu.close)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityIdentifier("menuDim")
                    .transition(.opacity)
                panel
                    .offset(x: min(drag, 0))
                    .gesture(
                        DragGesture()
                            .updating($drag) { value, state, _ in state = value.translation.width }
                            .onEnded { value in if value.translation.width < -MenuSize.closeDrag { close() } }
                    )
                    .transition(.move(edge: .leading))
            }
        }
        .animation(reduceMotion ? Motion.changeReduced : Motion.change, value: isOpen)
    }

    private var panel: some View {
        VStack(alignment: .leading, spacing: Gap.tight) {
            HStack(spacing: Gap.group) {
                Image("AppLogo")
                    .resizable()
                    .frame(width: MenuSize.logo, height: MenuSize.logo)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.badgeRadius, style: .continuous))
                    .accessibilityHidden(true)
                Text(Words.Menu.appName)
                    .font(Typo.title3.font)
                    .foregroundStyle(Theme.primaryText)
            }
            .padding(.horizontal, Gap.cardPad)
            .padding(.bottom, Gap.section)
            ForEach(Page.allCases) { item in
                row(item)
            }
            Spacer(minLength: 0)
        }
        .padding(.top, Gap.section)
        .padding(.horizontal, Gap.item)
        .frame(width: MenuSize.width, alignment: .leading)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Theme.background.ignoresSafeArea())
        // 先包成一個容器再給名字，不然名字會蓋到每一列上（每一列的 menu_ 名字就不見了）。
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityIdentifier("sideMenu")
    }

    private func row(_ item: Page) -> some View {
        let isCurrent = item == page
        return Button {
            if !isCurrent { Haptics.selected() }
            page = item
            close()
        } label: {
            HStack(spacing: Gap.group) {
                Image(systemName: item.icon)
                    .font(Typo.body.font)
                    .frame(width: Metric.touch)
                Text(item.title)
                    .font(Typo.body.font.weight(isCurrent ? .semibold : .regular))
                Spacer(minLength: 0)
            }
            .foregroundStyle(isCurrent ? Theme.accentStrong : Theme.primaryText)
            .frame(minHeight: Metric.row)
            .padding(.horizontal, Gap.item)
            .background(
                isCurrent ? Theme.accentSoft : .clear,
                in: RoundedRectangle(cornerRadius: Theme.keyRadius, style: .continuous)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
        .accessibilityIdentifier("menu_\(item.rawValue)")
    }

    private func close() {
        isOpen = false
    }
}

/// 側邊選單的尺寸，只有這個檔用。
private enum MenuSize {
    static let width: CGFloat = 280
    static let logo: CGFloat = 40
    static let dim: Double = 0.3
    /// 往左拖多遠就收起來。
    static let closeDrag: CGFloat = 60
}
