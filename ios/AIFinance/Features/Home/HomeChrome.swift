import FinanceCore
import SwiftUI

// 主畫面 B（多米 2026-12-15 選的）：一個主畫面就是明細，選單在左上。
// 這個檔放主畫面上面那一條（選單、月份、分析）和下面那顆浮著的「記一筆」。
// 設計稿：.uiux/改版設計-2026-12-15/canvas/project/Main.dc.html

extension Theme.Part {
    /// 主畫面底部的記一筆：主要動作約 60 點高（準則 3-19）。
    static let entryButton: CGFloat = 60
    /// 記一筆上面讓清單淡出去的那段，從按鈕上緣再往上多高開始變淡。
    static let entryFade: CGFloat = 48
    /// 左上選單的寬，螢幕窄的時候會讓出 menuScrimMin 給暗幕。
    static let menuWidth: CGFloat = 304
    /// 選單右邊兩個角的圓角。
    static let menuRadius: CGFloat = 28
    /// 選單打開時，右邊至少露出這麼寬的暗幕，點得到、看得出點了會關。
    static let menuScrimMin: CGFloat = 56
    /// 手指橫著動超過這麼多才算拖選單，免得上下捲被當成拖。
    static let menuDragStart: CGFloat = 10
    /// 往左拖超過選單寬的幾分之一，放手就收起來。
    static let menuCloseFraction: CGFloat = 1.0 / 3.0
}

extension Theme {
    /// 選單打開時蓋在主畫面上的暗幕。
    static let scrim = DomyTokens.Neutral.shadow.opacity(0.38)
    /// 記一筆按鈕底下的陰影，用深梅紫，讓它看得出浮在清單上面。深色時看不太到，靠底色區分。
    static let entryShadow = DomyShadow(y: 8, radius: 10, opacity: 0.28)
}

/// 主畫面最上面一條：左邊選單、中間月份（點了查某一天）、右邊分析。
/// 左右兩顆都是 44×44，中間的月份才會剛好置中。
struct HomeTopBar: View {
    @Environment(LedgerModel.self) private var model

    let onMenu: () -> Void
    let onMonth: () -> Void
    let onAnalysis: () -> Void

    var body: some View {
        HStack(spacing: Gap.item) {
            iconButton("line.3.horizontal", label: Words.Home.menu, hint: Words.Home.menuHint, id: "menuButton") {
                Haptics.selected()
                onMenu()
            }
            Spacer(minLength: 0)
            monthButton
            Spacer(minLength: 0)
            iconButton("chart.bar", label: Words.Analysis.title, hint: Words.Home.analysisHint, id: "analysisButton") {
                onAnalysis()
            }
        }
        .padding(.horizontal, Gap.group)
        .frame(minHeight: Metric.touch)
    }

    /// 點一下跳月曆，查某一天花了多少。旁邊的小箭頭讓人看得出點得下去。
    private var monthButton: some View {
        Button(action: onMonth) {
            HStack(spacing: Gap.tight) {
                Text(Days.shortMonth(of: model.today))
                    .font(Typo.title3.font)
                    .foregroundStyle(Theme.primaryText)
                Image(systemName: "chevron.down")
                    .font(Typo.subheadline.font.weight(.semibold))
                    .foregroundStyle(Theme.accent)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, Gap.item)
            .frame(minHeight: Metric.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .disabled(model.loadFailed)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(model.days.monthTitle(of: model.today))
        .accessibilityHint(Words.DayLookup.openHint)
        .accessibilityAddTraits([.isHeader, .isButton])
        .accessibilityIdentifier("monthTitle")
    }

    /// 只有圖示的按鈕。圖示跟著字級變大，但放大到一個程度就停，不撐出 44 的格子；
    /// 再大的話長按會跳出系統的放大檢視（Large Content Viewer）。
    private func iconButton(
        _ name: String, label: String, hint: String, id: String, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: name)
                .font(Typo.title3.font)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .foregroundStyle(Theme.primaryText)
                .frame(width: Metric.touch, height: Metric.touch)
                .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityLabel(label)
        .accessibilityHint(hint)
        .accessibilityShowsLargeContentViewer()
        .accessibilityIdentifier(id)
    }
}

/// 主畫面最下面浮著的「記一筆」：左右留邊、膠囊、主色。點了彈出記一筆視窗。
struct EntryButton: View {
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.selected()
            action()
        } label: {
            HStack(spacing: Gap.item) {
                Image(systemName: "plus")
                    .font(Typo.title3.font.weight(.bold))
                    .accessibilityHidden(true)
                Text(Words.Tab.entry)
                    .lineLimit(1)
            }
            .font(Typo.title3.font)
            .foregroundStyle(Theme.onAccent)
            .padding(.horizontal, Gap.cardPad)
            .frame(maxWidth: .infinity, minHeight: Theme.Part.entryButton)
            .background(Theme.accent, in: Capsule())
            .contentShape(Capsule())
            .shadow(
                color: Theme.accentStrong.opacity(Theme.entryShadow.opacity),
                radius: Theme.entryShadow.radius,
                y: Theme.entryShadow.y
            )
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Words.Tab.entry)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("entryButton")
    }
}

/// 記一筆按鈕後面那層：上面透明、往下變成底色，清單捲到這裡淡出去，不會跟按鈕疊在一起看不清。
/// 往上多畫 entryFade 那麼高；只是底色，不擋點擊，讀屏也不唸。
struct EntryFade: View {
    var body: some View {
        VStack(spacing: 0) {
            LinearGradient(
                colors: [Theme.background.opacity(0), Theme.background],
                startPoint: .top, endPoint: .bottom
            )
            .frame(height: Theme.Part.entryFade)
            Theme.background
        }
        .padding(.top, -Theme.Part.entryFade)
        .ignoresSafeArea(edges: .bottom)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
