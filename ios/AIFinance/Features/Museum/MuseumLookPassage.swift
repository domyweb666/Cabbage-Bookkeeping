import SwiftUI

extension Motion {
    /// 走進看魚頁：館的鏡頭先往那一缸推這麼久，還在推的時候看魚頁就淡進來。兩段加起來不到 0.6 秒。
    static let lookApproach: Duration = .milliseconds(180)
    private static let lookInSeconds: Double = 0.3
    static let lookIn = Animation.smooth(duration: lookInSeconds)
    /// 離開比走進來快，只淡出。
    private static let lookOutSeconds: Double = 0.2
    static let lookOut = Animation.smooth(duration: lookOutSeconds)
}

/// 館和看魚頁中間那一段過場。要看哪一缸由外面決定，這裡只管兩頁什麼時候在畫面上。
/// 兩個立體畫面只在淡入淡出那一下同時在，淡完就把看不到的那個整個拿掉。
struct MuseumLookPassage<Hall: View, Look: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 在看哪一缸，nil 是在館裡。
    let site: Int?
    /// 畫面測試：直接換，不等過場。
    let isInstant: Bool
    @ViewBuilder let hall: () -> Hall
    @ViewBuilder let look: (Int) -> Look

    @State private var showsHall = true
    /// 看魚頁在畫面上時是哪一缸。離開時 site 已經是 nil，淡出那一下還要靠它。
    @State private var shown: Int?
    @State private var approach: Task<Void, Never>?

    var body: some View {
        ZStack {
            if showsHall {
                hall().allowsHitTesting(site == nil)
            }
            if let shown {
                look(site ?? shown)
                    .allowsHitTesting(site != nil)
                    .transition(.opacity)
                    .zIndex(1)
            }
        }
        .onChange(of: site) { old, now in pass(from: old, to: now) }
        .onAppear {
            // 推到一半離開過這一頁，回來要接著走完。
            if site != nil, shown == nil { pass(from: nil, to: site) }
        }
        .onDisappear { approach?.cancel() }
    }

    private func pass(from old: Int?, to now: Int?) {
        // 在看魚頁裡換一缸，不用過場。
        if old != nil, let now, shown != nil {
            shown = now
            return
        }
        approach?.cancel()
        guard !isInstant else {
            showsHall = now == nil
            shown = now
            return
        }
        guard let now else {
            showsHall = true
            withAnimation(reduceMotion ? Motion.changeReduced : Motion.lookOut) { shown = nil }
            return
        }
        // 減少動態時鏡頭不推，直接淡進來。
        guard !reduceMotion else { return fadeIn(now) }
        approach = Task { @MainActor in
            try? await Task.sleep(for: Motion.lookApproach)
            guard !Task.isCancelled else { return }
            fadeIn(now)
        }
    }

    private func fadeIn(_ now: Int) {
        withAnimation(reduceMotion ? Motion.changeReduced : Motion.lookIn) {
            shown = now
        } completion: {
            // 淡到一半就離開的話，館要留著。
            if shown != nil { showsHall = false }
        }
    }
}
