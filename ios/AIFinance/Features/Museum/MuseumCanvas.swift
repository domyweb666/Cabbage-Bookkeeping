import Combine
import FinanceCore
import MetalKit
import SwiftUI
import UIKit

/// 館的畫布和手勢：一指拖著看，兩指放大縮小，點一下選缸。標籤用 SwiftUI 疊在上面，靠 camera 對位置。
/// 開不了立體畫面就是一片海水色。
struct MuseumCanvas: UIViewRepresentable {
    let state: MuseumState
    @Binding var camera: MuseumCamera
    /// 整個館放得下時的倍率，縮放照這個算上下限。
    let fit: Float
    let isNight: Bool
    /// false 就停住，變了才補畫一格。
    let isMoving: Bool
    /// 魚缸主題。原本的話畫法什麼都不改。
    let theme: TankTheme
    /// 點到哪個缸位，nil 是點到空地。
    let onTap: (_ site: Int?) -> Void

    init(
        state: MuseumState, camera: Binding<MuseumCamera>, fit: Float, isNight: Bool, isMoving: Bool,
        theme: TankTheme = .original, onTap: @escaping (_ site: Int?) -> Void
    ) {
        self.state = state
        _camera = camera
        self.fit = fit
        self.isNight = isNight
        self.isMoving = isMoving
        self.theme = theme
        self.onTap = onTap
    }

    func makeUIView(context: Context) -> UIView {
        let view: UIView
        if let renderer = MuseumRenderer.shared {
            view = MuseumMetalView(renderer: renderer)
        } else {
            view = UIView()
        }
        view.backgroundColor = UIColor(Theme.hallSea)
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        (view as? MuseumMetalView)?.apply(self)
    }

    static func dismantleUIView(_ view: UIView, coordinator: ()) {
        (view as? MuseumMetalView)?.stop()
    }
}

/// 畫布和主畫面卡片都要用的。
enum MuseumToday {
    /// 今天來哪一種客人，跟 LedgerModel.museumGuest 同一套算法。
    static func guest(_ state: MuseumState) -> MuseumGuest {
        let days = Days.local
        return MuseumIncome.guest(on: AppConfig.current.today ?? days.day(of: Date()), state: state, days: days)
    }

    /// 有幾館可以看：開了的，加上下一館的工地。
    static func halls(_ state: MuseumState) -> Int { min(MuseumParams.standard.halls.count, state.halls + 1) }
}

final class MuseumMetalView: MTKView {
    private enum Pace {
        static let calm = 30
        static let held = 60
        static let recheck: Duration = .milliseconds(250)
    }

    private static let mostZoom: Float = 150

    private let renderer: MuseumRenderer
    private let world: Museum3DWorld
    private var shown: MuseumCanvas?
    private var guest: MuseumGuest?
    private var last = CACurrentMediaTime()
    private var isAway = false
    private var watches: Set<AnyCancellable> = []
    /// 停著的時候，最後一次改變畫出來了沒。
    private var isDrawn = false
    private var recheck: Task<Void, Never>?

    init(renderer: MuseumRenderer) {
        self.renderer = renderer
        world = Museum3DWorld(renderer.model)
        super.init(frame: .zero, device: renderer.device)
        colorPixelFormat = MuseumPixels.color
        depthStencilPixelFormat = MuseumPixels.depth
        sampleCount = MuseumPixels.samples
        (layer as? CAMetalLayer)?.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        preferredFramesPerSecond = Pace.calm
        // 發燙時要畫小一點，所以大小自己管。
        autoResizeDrawable = false
        enableSetNeedsDisplay = true
        isPaused = true
        isAccessibilityElement = false
        accessibilityElementsHidden = true
        isAway = UIApplication.shared.applicationState == .background
        addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(panned)))
        addGestureRecognizer(UIPinchGestureRecognizer(target: self, action: #selector(pinched)))
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))
        watch(UIApplication.didEnterBackgroundNotification) { $0.isAway = true }
        watch(UIApplication.didBecomeActiveNotification) { $0.isAway = false }
        watch(.NSProcessInfoPowerStateDidChange) { _ in }
        watch(ProcessInfo.thermalStateDidChangeNotification) { $0.fitDrawable() }
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError("只從程式建立") }

    /// 省電那兩個通知不一定從主執行緒來，一律換過去再處理。
    private func watch(_ name: Notification.Name, _ change: @escaping (MuseumMetalView) -> Void) {
        NotificationCenter.default.publisher(for: name)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self else { return }
                change(self)
                self.pace()
                self.refresh()
            }
            .store(in: &watches)
    }

    func stop() {
        watches.removeAll()
        recheck?.cancel()
        isPaused = true
        shown = nil
        releaseDrawables()
    }

    func apply(_ new: MuseumCanvas) {
        let old = shown
        shown = new
        pace()
        let today = MuseumToday.guest(new.state)
        if old?.state != new.state || guest != today {
            guest = today
            world.show(new.state, guest: today, grows: !isPaused)
        }
        refresh()
    }

    /// 該不該自己一直畫。低耗電、退到背景都停住。
    private func pace() {
        let moves = shown?.isMoving == true && !isAway && !ProcessInfo.processInfo.isLowPowerModeEnabled
        if isPaused == moves {
            last = CACurrentMediaTime()
            enableSetNeedsDisplay = !moves
            isPaused = !moves
        }
        if !moves { world.settle() }
    }

    private func refresh() {
        guard isPaused else { return }
        isDrawn = false
        setNeedsDisplay()
        drawAgain()
    }

    /// 停著時一次只畫一格，剛好拿不到畫布那一格就沒了，畫面會停在上一個鏡頭。
    /// 過一下再補一格；還是沒畫成就繼續補。
    private func drawAgain() {
        recheck?.cancel()
        recheck = Task { @MainActor [weak self] in
            try? await Task.sleep(for: Pace.recheck)
            guard !Task.isCancelled, let self, self.isPaused, self.shown != nil, self.window != nil, !self.isAway,
                  self.bounds.width > 0, self.bounds.height > 0
            else { return }
            let missed = !self.isDrawn
            self.setNeedsDisplay()
            if missed { self.drawAgain() }
        }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        fitDrawable()
        refresh()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        fitDrawable()
        refresh()
    }

    private func fitDrawable() {
        let share: CGFloat
        switch ProcessInfo.processInfo.thermalState {
        case .serious: share = 0.67
        case .critical: share = 0.5
        default: share = 1
        }
        let scale = max(1, traitCollection.displayScale) * share
        let size = CGSize(width: (bounds.width * scale).rounded(), height: (bounds.height * scale).rounded())
        if size.width > 0, size.height > 0, size != drawableSize { drawableSize = size }
    }

    override func draw(_ rect: CGRect) {
        guard let shown, window != nil, !isAway, bounds.width > 0, bounds.height > 0,
              UIApplication.shared.applicationState != .background
        else { return }
        let camera = shown.camera
        let halls = MuseumRenderer.halls(camera, size: bounds.size, count: MuseumToday.halls(shown.state))
        if !isPaused {
            let now = CACurrentMediaTime()
            world.step(Float(now - last), halls: halls)
            last = now
        }
        guard let pass = currentRenderPassDescriptor, let drawable = currentDrawable,
              let buffer = renderer.queue.makeCommandBuffer()
        else { return }
        renderer.drawHall(
            world.frame(halls: halls), camera: camera, size: bounds.size, isNight: shown.isNight, time: world.clock,
            skin: shown.theme.skin, pass: pass, buffer: buffer
        )
        buffer.present(drawable)
        buffer.commit()
        isDrawn = true
    }

    // MARK: 手勢

    /// 手還在上面時畫密一點，跟得上手指。
    private func hold(_ gesture: UIGestureRecognizer) {
        let isHeld = gesture.state == .began || gesture.state == .changed
        preferredFramesPerSecond = isHeld ? Pace.held : Pace.calm
    }

    @objc private func panned(_ pan: UIPanGestureRecognizer) {
        hold(pan)
        guard pan.state == .changed, let shown else { return }
        let moved = pan.translation(in: self)
        pan.setTranslation(.zero, in: self)
        var camera = shown.camera
        camera.pan(moved.x, moved.y, halls: shown.state.halls)
        shown.camera = camera
    }

    @objc private func pinched(_ pinch: UIPinchGestureRecognizer) {
        hold(pinch)
        guard pinch.state == .changed, let shown else { return }
        let zoom = shown.camera.zoom * Float(pinch.scale)
        pinch.scale = 1
        shown.camera.zoom = min(Self.mostZoom, max(shown.fit * 0.62, zoom))
    }

    @objc private func tapped(_ tap: UITapGestureRecognizer) {
        guard tap.state == .ended, let shown else { return }
        shown.onTap(
            MuseumScene.site(at: tap.location(in: self), camera: shown.camera, size: bounds.size, spots: world.spots)
        )
    }
}
