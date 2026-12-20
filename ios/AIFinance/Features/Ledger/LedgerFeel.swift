import FinanceCore
import SwiftUI

// 明細的手感（docs/handoff/gamified-changes.md「手感」一節，多米 2026-12-20）。
// 這裡是「遊戲層關掉」那一欄：掉進今天（掉進清單＋數字滾動）、揉掉紙條。
// 水族館開著時換成魚游進缸裡、游走，在 Features/Aquarium/AquariumFeel.swift。
// 兩個都只是過場：資料在按下去那一刻就存好、提示條也已經出來，動畫期間不擋點擊；減少動態時不做。
// 都不加震動：記下、刪除原本各有一次（LedgerModel），一個動作最多一次。

extension Toast {
    /// 這則提示是「剛記下一筆」的話，是哪一筆；不是就是 nil。
    var addedId: UUID? {
        if case .added(let row) = undo { return row.id }
        return nil
    }
}

/// 掉進今天：剛記下的那一列從下面升上來落定。
/// 這一列在記下那一刻就已經在清單裡了，這裡只是晚一點把它畫到位：
/// 記一筆的視窗還蓋著明細，等它收掉（Motion.afterSheet）才看得到。
/// 放在列的內容上、讀屏用的那一層裡面：還沒落定時讀屏和畫面測試照樣找得到這一列。
struct Landing: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 是不是剛記下的那一筆。只在這一列出現的那一下有用。
    let isFresh: Bool

    @State private var landed = false

    func body(content: Content) -> some View {
        let waiting = isFresh && !landed && !reduceMotion
        content
            .offset(y: waiting ? Motion.dropRise : 0)
            .opacity(waiting ? 0 : 1)
            .onAppear {
                guard isFresh, !landed else { return }
                withAnimation(Motion.drop) { landed = true }
            }
    }
}

/// 揉掉紙條：左滑刪掉的那一列縮成一團、轉一點、淡掉。
/// 資料當下就刪了；清單多留這一列一下（LedgerView.crumpling），揉完才拿掉。
struct Crumple: ViewModifier {
    let active: Bool

    func body(content: Content) -> some View {
        content
            .scaleEffect(active ? Motion.crumpleScale : 1)
            .rotationEffect(.degrees(active ? Motion.crumpleDegrees : 0))
            .opacity(active ? 0 : 1)
            .animation(Motion.crumple, value: active)
    }
}
