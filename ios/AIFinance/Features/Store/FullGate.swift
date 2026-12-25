import SwiftUI

/// 要完整版才能做的事，共用的那道鎖。買了直接做；沒買先開付費頁，買好付費頁自己關，接著做剛才那件事。
/// 按「先不用」就回原本的地方，什麼都不做。
///
///     @State private var gate = FullGate()
///
///     Button("分帳") { gate.run { showsSplit = true } }
///         .fullVersionGate($gate)
///
/// 只要判斷買了沒（例如要不要畫鎖頭），問 `FullVersion.shared.isUnlocked`。
struct FullGate {
    /// 付費頁開著沒有。
    var isShown = false
    /// 買好之後要接著做的事。
    var then: (@MainActor () -> Void)?

    @MainActor
    mutating func run(_ action: @escaping @MainActor () -> Void) {
        if FullVersion.shared.isUnlocked {
            action()
        } else {
            then = action
            isShown = true
        }
    }
}

private struct FullGateSheet: ViewModifier {
    @Binding var gate: FullGate
    let reason: String?

    func body(content: Content) -> some View {
        content.sheet(isPresented: $gate.isShown, onDismiss: { finish() }) {
            FullVersionSheet(reason: reason, closesWhenBought: true)
        }
    }

    private func finish() {
        let then = gate.then
        gate.then = nil
        if FullVersion.shared.isUnlocked { then?() }
    }
}

extension View {
    /// 接上 FullGate 的付費頁。reason 是付費頁最上面多的一句，說為什麼會到這裡；不用說就不帶。
    func fullVersionGate(_ gate: Binding<FullGate>, reason: String? = nil) -> some View {
        modifier(FullGateSheet(gate: gate, reason: reason))
    }
}
