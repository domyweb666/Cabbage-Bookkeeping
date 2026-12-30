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
    /// 要鏡頭自己滑去哪裡。換了一趟才開始滑，手一拖就不滑了。
    let trip: MuseumCameraTrip?
    let isNight: Bool
    /// false 就停住，變了才補畫一格。
    let isMoving: Bool
    /// 魚缸主題。原本的話畫法什麼都不改。
    let theme: TankTheme
    /// 點到哪個缸位，nil 是沒點到東西。
    let onTap: (_ site: Int?) -> Void
    /// 點到第幾館空地（含蓋好的店）。
    let onLot: (_ hall: Int) -> Void
    /// 點到哪一樣設施（售票亭、導覽板、飼料間、繁殖室、表演池、過濾設備）。
    let onFacility: (_ facility: MuseumFacility) -> Void

    init(
        state: MuseumState, camera: Binding<MuseumCamera>, fit: Float, trip: MuseumCameraTrip? = nil,
        isNight: Bool, isMoving: Bool,
        theme: TankTheme = .original, onTap: @escaping (_ site: Int?) -> Void,
        onLot: @escaping (_ hall: Int) -> Void = { _ in },
        onFacility: @escaping (_ facility: MuseumFacility) -> Void = { _ in }
    ) {
        self.state = state
        _camera = camera
        self.fit = fit
        self.trip = trip
        self.isNight = isNight
        self.isMoving = isMoving
        self.theme = theme
        self.onTap = onTap
        self.onLot = onLot
        self.onFacility = onFacility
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

final class MuseumMetalView: MTKView, UIGestureRecognizerDelegate {
    private enum Pace {
        static let calm = 30
        /// 手在上面、鏡頭自己在動的時候。
        static let held = 60
        static let recheck: Duration = .milliseconds(250)
    }

    /// 兩格最多當成隔這麼久，卡一下鏡頭也不會跳一大步。
    private static let longestStep: Float = 0.05

    private let renderer: MuseumRenderer
    private let world: Museum3DWorld
    private var shown: MuseumCanvas?
    private var guest: MuseumGuest?
    private var last = CACurrentMediaTime()
    private var isAway = false
    private let pan = UIPanGestureRecognizer()
    private let pinch = UIPinchGestureRecognizer()
    private var motion = MuseumCameraMotion()
    /// 還在滑就被手按住。沒拖就放開的話，要接著回到範圍裡。
    private var isCaught = false
    private var lastDrag = CACurrentMediaTime()
    private var lastPinch: CFTimeInterval = 0
    /// 兩指中間那一點。這一次沒縮放就是 nil。
    private var pinchPoint: CGPoint?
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
        pan.addTarget(self, action: #selector(panned))
        pan.delegate = self
        pinch.addTarget(self, action: #selector(pinched))
        pinch.delegate = self
        addGestureRecognizer(pan)
        addGestureRecognizer(pinch)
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
        motion.stop()
        recheck?.cancel()
        shown = nil
        enableSetNeedsDisplay = true
        isPaused = true
        releaseDrawables()
    }

    func apply(_ new: MuseumCanvas) {
        let old = shown
        shown = new
        if new.trip != old?.trip {
            if let trip = new.trip { motion.head(to: trip.goal) } else { motion.stop() }
        }
        pace()
        let today = MuseumToday.guest(new.state)
        if old?.state != new.state || guest != today {
            guest = today
            world.show(new.state, guest: today, grows: isLive)
        }
        refresh()
    }

    /// 館裡的東西動不動。低耗電、退到背景都停住。
    private var isLive: Bool {
        shown?.isMoving == true && !isAway && !ProcessInfo.processInfo.isLowPowerModeEnabled
    }

    /// 過場不演，直接到結果。只是暫停（拉下控制中心、開了別頁）不算，回來接著演。
    private var skipsMoves: Bool {
        UIAccessibility.isReduceMotionEnabled || ProcessInfo.processInfo.isLowPowerModeEnabled
    }

    /// 該不該自己一直畫、一秒幾格。館停住時，鏡頭滑到定位那一小段還是要畫。
    private func pace() {
        // 不在畫面上（開了別頁）時不會畫，滑到一半的鏡頭走不完，不能一直空轉。
        let moves = isLive || (motion.isRunning && shown != nil && !isAway && window != nil)
        if isPaused == moves {
            last = CACurrentMediaTime()
            enableSetNeedsDisplay = !moves
            isPaused = !moves
        }
        let rate = isHeld || motion.isRunning ? Pace.held : Pace.calm
        if preferredFramesPerSecond != rate { preferredFramesPerSecond = rate }
        if skipsMoves { world.settle() }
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
        pace()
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
        guard let shown, window != nil, !isAway, bounds.width > 0, bounds.height > 0, drawableSize.width > 0,
              UIApplication.shared.applicationState != .background
        else { return }
        var camera = shown.camera
        var passed: Float = 0
        if !isPaused {
            let now = CACurrentMediaTime()
            passed = Float(now - last)
            last = now
            camera = glide(shown, passed)
        }
        let halls = MuseumRenderer.halls(camera, size: bounds.size, count: MuseumToday.halls(shown.state))
        if isLive { world.step(passed, halls: halls) }
        guard let pass = currentRenderPassDescriptor, let drawable = currentDrawable,
              let buffer = renderer.queue.makeCommandBuffer()
        else { return }
        renderer.drawHall(
            world.frame(halls: halls), camera: camera, size: bounds.size, isNight: shown.isNight, time: world.clock,
            glow: world.glow, skin: shown.theme.skin, pass: pass, buffer: buffer
        )
        buffer.present(drawable)
        buffer.commit()
        isDrawn = true
    }

    /// 鏡頭自己走一格，順便寫回去讓標籤跟上。
    private func glide(_ shown: MuseumCanvas, _ passed: Float) -> MuseumCamera {
        let camera = shown.camera
        guard motion.isRunning else { return camera }
        let dt = min(Self.longestStep, max(0, passed))
        let next = motion.step(camera, dt, size: bounds.size, in: room(shown))
        if next != camera { shown.camera = next }
        if !motion.isRunning {
            pace()
            // 館停著時，滑完就不再畫了。這一格剛好拿不到畫布的話要補，不然會停在前一個鏡頭。
            refresh()
        }
        return next
    }

    // MARK: 手勢

    private var isHeld: Bool { [pan.state, pinch.state].contains { $0 == .began || $0 == .changed } }

    private func room(_ shown: MuseumCanvas) -> MuseumCameraRoom {
        MuseumCameraRoom(fit: shown.fit, halls: shown.state.halls)
    }

    /// 兩指可以一邊移一邊縮放。
    func gestureRecognizer(
        _ one: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
    ) -> Bool {
        (one === pan && other === pinch) || (one === pinch && other === pan)
    }

    /// 放手之後還在滑，手一碰就停。滑去定位的不停，點一下不會讓鏡頭卡在半路；拖了才停。
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesBegan(touches, with: event)
        guard motion.isCoasting else { return }
        motion.stop()
        isCaught = true
        pace()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesEnded(touches, with: event)
        lifted()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesCancelled(touches, with: event)
        lifted()
    }

    private func lifted() {
        guard isCaught else { return }
        isCaught = false
        letGo(.zero)
    }

    /// 手接過去：鏡頭自己動的那一段到此為止。
    private func take() {
        motion.stop()
        pace()
    }

    /// 手指都放開了：照手指的速度滑一小段，出了範圍就彈回來。
    /// 減少動態、低耗電、停住時不滑也不彈，直接到範圍裡。
    private func letGo(_ velocity: CGPoint) {
        guard !isHeld, let shown else { return }
        let camera = shown.camera
        let point = pinchPoint ?? CGPoint(x: bounds.midX, y: bounds.midY)
        if isLive {
            motion.coast(camera.shift(velocity.x, velocity.y), around: point)
        } else {
            motion.stop()
            var settled = camera
            settled.settle(in: room(shown), around: point, size: bounds.size)
            if settled != camera { shown.camera = settled }
        }
        pace()
    }

    /// 放手那一下多快。停了一下才放、剛縮放完、太慢，都不滑。
    private func fling() -> CGPoint {
        let now = CACurrentMediaTime()
        guard now - lastDrag < Motion.cameraFlingWait, now - lastPinch > Motion.cameraPinchWait else { return .zero }
        let velocity = pan.velocity(in: self)
        let fast = hypot(velocity.x, velocity.y)
        guard fast > Motion.cameraFlingLeast else { return .zero }
        let share = min(1, Motion.cameraFlingMost / fast)
        return CGPoint(x: velocity.x * share, y: velocity.y * share)
    }

    @objc private func panned() {
        switch pan.state {
        case .began:
            take()
            if pinch.state != .began, pinch.state != .changed { pinchPoint = nil }
            pan.setTranslation(.zero, in: self)
            lastDrag = CACurrentMediaTime()
        case .changed:
            take()
            let moved = pan.translation(in: self)
            pan.setTranslation(.zero, in: self)
            lastDrag = CACurrentMediaTime()
            guard let shown else { return }
            var camera = shown.camera
            camera.pan(moved.x, moved.y, in: room(shown))
            shown.camera = camera
        case .ended, .cancelled, .failed:
            letGo(fling())
        default:
            break
        }
    }

    @objc private func pinched() {
        switch pinch.state {
        case .began, .changed:
            take()
            let scale = Float(pinch.scale)
            pinch.scale = 1
            // 剩一根手指時，中間那一點會跳到那根手指上，不能算。
            guard pinch.numberOfTouches >= 2, let shown else { return }
            let point = pinch.location(in: self)
            pinchPoint = point
            lastPinch = CACurrentMediaTime()
            var camera = shown.camera
            camera.pinch(scale, around: point, size: bounds.size, in: room(shown))
            shown.camera = camera
        case .ended, .cancelled, .failed:
            // 兩指同時放開時，拖的那邊可能已經開始滑了，不要蓋掉。
            if motion.isRunning { pace() } else { letGo(.zero) }
        default:
            break
        }
    }

    @objc private func tapped(_ tap: UITapGestureRecognizer) {
        guard tap.state == .ended, let shown else { return }
        let hit = MuseumScene.tap(
            at: tap.location(in: self), camera: shown.camera, size: bounds.size, spots: world.spots, lots: world.lots,
            facilities: world.facilities
        )
        switch hit {
        case .lot(let hall): shown.onLot(hall)
        case .facility(let facility): shown.onFacility(facility)
        case .site(let site): shown.onTap(site)
        case nil: shown.onTap(nil)
        }
    }
}
