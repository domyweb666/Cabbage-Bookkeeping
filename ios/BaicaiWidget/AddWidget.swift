import FinanceCore
import SwiftUI
import WidgetKit

// 鎖定畫面圓形的「＋」：點了直接打開記一筆（baicai://entry，跟其他小工具同一條路）。
// 上面沒有數字，所以不讀快照，也不用排時間表。

struct AddWidgetEntry: TimelineEntry {
    let date: Date
}

struct AddWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> AddWidgetEntry {
        AddWidgetEntry(date: Date())
    }

    func getSnapshot(in context: Context, completion: @escaping (AddWidgetEntry) -> Void) {
        completion(AddWidgetEntry(date: Date()))
    }

    func getTimeline(in context: Context, completion: @escaping (WidgetKit.Timeline<AddWidgetEntry>) -> Void) {
        completion(WidgetKit.Timeline(entries: [AddWidgetEntry(date: Date())], policy: .never))
    }
}

struct AddWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Shared.addWidgetKind, provider: AddWidgetProvider()) { _ in
            AddCircleView()
        }
        .configurationDisplayName(WidgetText.add)
        .description(AddWidgetWords.about)
        .supportedFamilies([.accessoryCircular])
    }
}

/// 鎖定畫面只有一個顏色：系統給的半透明圓底，上面一個加號。
private struct AddCircleView: View {
    var body: some View {
        ZStack {
            AccessoryWidgetBackground()
            Image(systemName: "plus")
                .font(.title.weight(.semibold))
                .widgetAccentable()
        }
        .containerBackground(for: .widget) { Color.clear }
        .widgetURL(Shared.entryURL)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(WidgetText.add)
        .accessibilityAddTraits(.isButton)
    }
}

enum AddWidgetWords {
    static let about = "放在鎖定畫面，點一下就記一筆。"
}
