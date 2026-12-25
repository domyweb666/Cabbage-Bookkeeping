import FinanceCore
import SwiftUI

// 帳本上面那一條（月份、分析、設定）、舊的那顆浮著的「記一筆」、底部淡出的那層。分頁列在 RootTabs.swift。

extension Theme.Part {
    /// 主畫面底部的記一筆：主要動作約 60 點高（準則 3-19）。
    static let entryButton: CGFloat = 60
    /// 記一筆上面讓清單淡出去的那段，從按鈕上緣再往上多高開始變淡。
    static let entryFade: CGFloat = 48
}

extension Theme {
    /// 記一筆按鈕底下的陰影，用深褐，讓它看得出浮在清單上面。深色時看不太到，靠底色區分。
    static let entryShadow = DomyShadow(y: 8, radius: 10, opacity: 0.28)
}

/// 帳本最上面一條：左邊月份（點了查某一天）和現在是哪一本帳、右邊月曆、分析和設定。
/// 帳本名字長、字放大時一排放不下，帳本那顆換到下一排。
struct HomeTopBar: View {
    @Environment(LedgerModel.self) private var model

    let onMonth: () -> Void
    let onLedger: () -> Void
    let onAnalysis: () -> Void
    let onSettings: () -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Gap.tight) {
                monthButton
                ledgerChip
                Spacer(minLength: 0)
                icons
            }
            VStack(alignment: .leading, spacing: Gap.tight) {
                HStack(spacing: Gap.tight) {
                    monthButton
                    Spacer(minLength: 0)
                    icons
                }
                ledgerChip
                    .padding(.leading, Gap.item)
            }
        }
        .padding(.horizontal, Gap.group)
        .frame(minHeight: Metric.touch)
    }

    /// 資料讀不出來時不能換。
    @ViewBuilder
    private var ledgerChip: some View {
        if !model.loadFailed { LedgerChip(action: onLedger) }
    }

    private var icons: some View {
        HStack(spacing: Gap.tight) {
            iconButton(
                "calendar", label: Words.LedgerDay.calendar, hint: Words.DayLookup.openHint, id: "calendarButton",
                action: onMonth
            )
            .disabled(model.loadFailed)
            iconButton("chart.bar", label: Words.Analysis.title, hint: Words.Home.analysisHint, id: "analysisButton") {
                onAnalysis()
            }
            iconButton("gearshape", label: Words.Settings.title, id: "settingsButton") {
                onSettings()
            }
        }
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
        _ name: String, label: String, hint: String = "", id: String, action: @escaping () -> Void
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
            .background(Theme.accentFill, in: Capsule())
            .contentShape(Capsule())
            .shadow(
                color: Theme.onAccent.opacity(Theme.entryShadow.opacity),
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
