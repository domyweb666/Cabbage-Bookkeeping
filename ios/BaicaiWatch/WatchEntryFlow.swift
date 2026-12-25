import SwiftUI
import WatchKit

/// 記一筆的三步：打金額 → 點分類 → 「記好了」停一秒，回到打金額。
struct WatchEntryFlow: View {
    @Environment(WatchStore.self) private var store
    @State private var amount = 0
    @State private var isPicking = false
    @State private var isDone = false

    private var sign: String { store.context?.sign ?? "" }

    /// 金額上面那一行小字：有沒送到的先說這個，再來是還能花多少，都沒有就寫現在是哪一本帳。
    private var caption: String {
        if store.pending > 0 { return WatchWords.pending(store.pending) }
        return store.context?.budgetLine ?? store.context?.ledgerName ?? ""
    }

    var body: some View {
        NavigationStack {
            WatchAmountPad(amount: $amount, caption: caption, sign: sign) { isPicking = true }
                .navigationDestination(isPresented: $isPicking) {
                    WatchCategoryList(
                        title: sign + WatchAmount.grouped(amount),
                        categories: store.context?.categories ?? [],
                        pick: record
                    )
                }
        }
        .overlay {
            if isDone { WatchDoneView() }
        }
    }

    private func record(_ category: WatchCategory) {
        // 連點兩下只記一次：第一下記完金額就歸零了。
        guard store.record(amount: amount, category: category) else { return }
        amount = 0
        isPicking = false
        isDone = true
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1))
            isDone = false
        }
    }
}

/// 第一步：數字鍵。三排數字加一排「倒退、0、下一步」，鍵會撐滿剩下的高度，小錶大錶都一樣排。
struct WatchAmountPad: View {
    @Binding var amount: Int
    let caption: String
    let sign: String
    let next: () -> Void

    private enum Key: Hashable {
        case digit(Int)
        case delete
        case next
    }

    private static let rows: [[Key]] = [
        [.digit(1), .digit(2), .digit(3)],
        [.digit(4), .digit(5), .digit(6)],
        [.digit(7), .digit(8), .digit(9)],
        [.delete, .digit(0), .next],
    ]

    var body: some View {
        VStack(spacing: WatchTheme.gap) {
            Text(caption)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(WatchTheme.captionShrink)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(sign + WatchAmount.grouped(amount))
                .font(.system(.title3, design: .rounded).weight(.semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(WatchTheme.amountShrink)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .accessibilityIdentifier("watchAmount")
            ForEach(Self.rows, id: \.self) { row in
                HStack(spacing: WatchTheme.gap) {
                    ForEach(row, id: \.self) { key in
                        button(key)
                    }
                }
            }
        }
        .padding(.horizontal, WatchTheme.edge)
    }

    private func button(_ key: Key) -> some View {
        let isNext = key == .next
        // 金額還是 0 的時候，下一步和倒退都沒有東西可以做。
        let isOff = amount == 0 && !isDigit(key)
        return Button {
            tap(key)
        } label: {
            label(key)
                .font(.system(.title3, design: .rounded).weight(.medium))
                .foregroundStyle(isNext ? WatchTheme.onAccent : Color.white)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(
                    isNext ? WatchTheme.accentFill : WatchTheme.key,
                    in: RoundedRectangle(cornerRadius: WatchTheme.keyRadius)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isOff)
        .opacity(isOff ? WatchTheme.disabledOpacity : 1)
        .accessibilityLabel(spoken(key))
    }

    private func isDigit(_ key: Key) -> Bool {
        if case .digit = key { return true }
        return false
    }

    @ViewBuilder
    private func label(_ key: Key) -> some View {
        switch key {
        case .digit(let digit): Text(String(digit))
        case .delete: Image(systemName: "delete.left")
        case .next: Image(systemName: "arrow.right")
        }
    }

    private func spoken(_ key: Key) -> String {
        switch key {
        case .digit(let digit): String(digit)
        case .delete: WatchWords.delete
        case .next: WatchWords.next
        }
    }

    private func tap(_ key: Key) {
        switch key {
        case .digit(let digit):
            amount = WatchAmount.typing(digit, after: amount)
            WKInterfaceDevice.current().play(.click)
        case .delete:
            amount = WatchAmount.deleting(amount)
            WKInterfaceDevice.current().play(.click)
        case .next:
            guard amount > 0 else { return }
            next()
        }
    }
}

/// 第二步：分類。一列一個，點了就記下。標題是剛打的金額。
struct WatchCategoryList: View {
    let title: String
    let categories: [WatchCategory]
    let pick: (WatchCategory) -> Void

    var body: some View {
        List(categories) { category in
            Button {
                pick(category)
            } label: {
                HStack(spacing: WatchTheme.rowGap) {
                    Image(systemName: category.icon)
                        .font(.body)
                        .foregroundStyle(WatchTheme.onTint)
                        .frame(width: WatchTheme.badge, height: WatchTheme.badge)
                        .background(
                            WatchTheme.tint(category.tint),
                            in: RoundedRectangle(cornerRadius: WatchTheme.badgeRadius)
                        )
                    Text(category.name)
                        .font(.body)
                        .lineLimit(1)
                }
            }
        }
        .navigationTitle(title)
    }
}

/// 第三步：記好了。蓋住整個畫面一秒。
struct WatchDoneView: View {
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: WatchTheme.messageGap) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: WatchTheme.doneMark))
                    .foregroundStyle(WatchTheme.accentFill)
                Text(WatchWords.saved)
                    .font(.headline)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
