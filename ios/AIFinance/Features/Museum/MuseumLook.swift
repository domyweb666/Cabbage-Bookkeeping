import FinanceCore
import MetalKit
import simd
import SwiftUI
import UIKit

/// 看魚：一缸近看。左右拖著轉、上下拖一點點、兩指放大縮小、點魚。手感照草稿 look.js。
struct MuseumLookCanvas: UIViewRepresentable {
    let state: MuseumState
    let site: Int
    let isNight: Bool
    /// false 就停住，碰了才補畫。
    let isMoving: Bool
    /// 鏡頭跟著第幾條魚，照存檔 tank.fish 的順序。nil 是看整缸。
    let picked: Int?
    /// 魚缸主題。原本的話畫法什麼都不改。
    var theme = TankTheme.original
    /// 點一次魚加一，再點同一條也會加。變了就叫那條魚轉過來打招呼。
    var greets = 0
    /// 點到第幾條魚；nil 是點到空的地方。
    let onTapFish: (_ index: Int?) -> Void

    func makeUIView(context: Context) -> UIView {
        if let renderer = MuseumRenderer.shared { return MuseumLookMetalView(renderer: renderer) }
        let plain = UIView()
        plain.backgroundColor = UIColor(Theme.hallSea)
        return plain
    }

    func updateUIView(_ view: UIView, context: Context) { (view as? MuseumLookMetalView)?.apply(self) }

    static func dismantleUIView(_ view: UIView, coordinator: ()) { (view as? MuseumLookMetalView)?.stop() }
}

// MARK: - 畫布

/// 動的時候由 MTKView 的時鐘一直叫 draw；停住時要 setNeedsDisplay 才畫一格。
final class MuseumLookMetalView: MTKView, UIGestureRecognizerDelegate {
    private enum Pace {
        static let calm = 30
        static let held = 60
        /// 手機發燙時，一點最多畫幾個像素。
        static let hot: CGFloat = 1.5
    }

    private let renderer: MuseumRenderer
    private let mirror = MuseumLookMirror()
    private let pan = UIPanGestureRecognizer()
    private let pinch = UIPinchGestureRecognizer()
    private var shown: MuseumLookCanvas?
    private var looking: MuseumLookScene?
    private var move = MuseumLookMotion()
    /// 換了一缸，下一格先把鏡頭擺好（那時才知道畫面多大）。
    private var isFresh = false
    private var isAway = false
    private var clock: Float = 0
    private var last = CACurrentMediaTime()
    private var lastDrag = CACurrentMediaTime()

    init(renderer: MuseumRenderer) {
        self.renderer = renderer
        super.init(frame: .zero, device: renderer.device)
        colorPixelFormat = MuseumPixels.color
        depthStencilPixelFormat = MuseumPixels.depth
        sampleCount = MuseumPixels.samples
        (layer as? CAMetalLayer)?.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        preferredFramesPerSecond = Pace.calm
        autoResizeDrawable = false
        enableSetNeedsDisplay = true
        isPaused = true
        isAccessibilityElement = false
        accessibilityElementsHidden = true
        addGestures()
        listen()
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError("只從程式建立") }

    private func addGestures() {
        pan.addTarget(self, action: #selector(panned))
        pan.maximumNumberOfTouches = 1
        pan.delegate = self
        pinch.addTarget(self, action: #selector(pinched))
        pinch.delegate = self
        addGestureRecognizer(pan)
        addGestureRecognizer(pinch)
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))
    }

    private func listen() {
        let center = NotificationCenter.default
        center.addObserver(
            self, selector: #selector(wentAway), name: UIApplication.didEnterBackgroundNotification, object: nil
        )
        center.addObserver(
            self, selector: #selector(cameBack), name: UIApplication.willEnterForegroundNotification, object: nil
        )
        let names: [Notification.Name] = [
            .NSProcessInfoPowerStateDidChange, ProcessInfo.thermalStateDidChangeNotification,
        ]
        for name in names {
            center.addObserver(self, selector: #selector(powerChanged), name: name, object: nil)
        }
    }

    // MARK: 換內容

    func apply(_ new: MuseumLookCanvas) {
        let old = shown
        shown = new
        load(new.state.tank(at: new.site), site: new.site)
        if new.picked != old?.picked { move.select(new.picked != nil) }
        settle()
        if let old, new.greets != old.greets { greet(new.picked) }
    }

    /// 點到的魚往鏡頭這邊反應一下。停住（減少動態、低耗電、畫面測試）時不做。
    private func greet(_ picked: Int?) {
        guard runs, let picked, let looking else { return }
        looking.tank.greet(picked, toward: move.shot.eye)
    }

    /// 同一缸只換魚，種類、大小、沉船、造景變了才重組。缸不見了就清空。
    private func load(_ tank: MuseumTank?, site: Int) {
        guard let tank else {
            looking = nil
            return
        }
        if let now = looking, now.site == site, now.kind == tank.kind, now.level == tank.level,
           now.hasShip == tank.hasShip, now.decor == tank.decor {
            now.tank.stock(tank.fish)
            return
        }
        let spot = Museum3DPlan.spot(site, tank: tank)
        if looking?.site != site { isFresh = true }
        let size = SIMD3<Float>(spot.w, spot.h, spot.d)
        looking = MuseumLookScene(
            site: site, tank: Museum3DTank(tank, site: site, model: renderer.model), kind: tank.kind,
            level: tank.level, hasShip: tank.hasShip, decor: tank.decor, size: size, isBack: spot.isBack
        )
        move.size = size
        move.isBack = spot.isBack
    }

    func stop() {
        shown = nil
        looking = nil
        enableSetNeedsDisplay = true
        isPaused = true
        releaseDrawables()
    }

    // MARK: 動或停

    private var runs: Bool {
        guard let shown, looking != nil, window != nil else { return false }
        return shown.isMoving && !isAway && !ProcessInfo.processInfo.isLowPowerModeEnabled
    }

    private func settle() {
        let runs = self.runs
        if isPaused == runs {
            enableSetNeedsDisplay = !runs
            isPaused = !runs
            last = CACurrentMediaTime()
        }
        refresh()
    }

    /// 停住時補畫一格。
    private func refresh() {
        if isPaused, shown != nil { setNeedsDisplay() }
    }

    @objc private func wentAway() {
        isAway = true
        settle()
    }

    @objc private func cameBack() {
        isAway = false
        settle()
    }

    /// 這兩個通知不一定從主執行緒來。
    @objc private nonisolated func powerChanged() {
        DispatchQueue.main.async { [weak self] in
            self?.setNeedsLayout()
            self?.settle()
        }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        setNeedsLayout()
        settle()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let heat = ProcessInfo.processInfo.thermalState
        let full = window?.screen.scale ?? max(1, traitCollection.displayScale)
        let scale = heat == .serious || heat == .critical ? min(full, Pace.hot) : full
        let pixels = CGSize(
            width: (bounds.width * scale).rounded(), height: (bounds.height * scale).rounded()
        )
        if pixels.width > 0, pixels.height > 0, pixels != drawableSize { drawableSize = pixels }
        refresh()
    }

    // MARK: 畫

    override func draw(_ rect: CGRect) {
        guard let shown, window != nil, !isAway, bounds.width > 0, bounds.height > 0, drawableSize.width > 0,
              let pass = currentRenderPassDescriptor, let drawable = currentDrawable,
              let buffer = renderer.queue.makeCommandBuffer()
        else { return }
        if let looking {
            step(looking, shown)
            renderer.drawLook(
                looking, shot: move.shot, size: bounds.size, isNight: shown.isNight, time: clock,
                skin: shown.theme.skin, mirror: mirror, pass: pass, buffer: buffer
            )
        } else {
            renderer.drawNothing(isNight: shown.isNight, pass: pass, buffer: buffer)
        }
        buffer.present(drawable)
        buffer.commit()
    }

    private func step(_ looking: MuseumLookScene, _ shown: MuseumLookCanvas) {
        let now = CACurrentMediaTime()
        let calm = !runs
        let dt = calm ? 0 : Float(min(0.05, max(0, now - last)))
        last = now
        move.width = Float(bounds.width)
        move.height = Float(bounds.height)
        if isFresh {
            isFresh = false
            move.enter(calm: calm)
        }
        if !calm {
            clock += dt
            looking.tank.step(dt)
        }
        // 點著的魚被收走了就看整缸。
        let fish = shown.picked.flatMap { index in seen(looking, shown).first { $0.index == index } }
        move.step(dt, fish: fish, isPicked: fish != nil, calm: calm)
        let pace = move.isHeld || abs(move.speed) > 0.2 ? Pace.held : Pace.calm
        if preferredFramesPerSecond != pace { preferredFramesPerSecond = pace }
    }

    private func seen(_ looking: MuseumLookScene, _ shown: MuseumLookCanvas) -> [Museum3DTank.Seen] {
        looking.tank.seen(shown.state.tank(at: looking.site)?.fish ?? [])
    }

    // MARK: 手勢

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesBegan(touches, with: event)
        move.touch()
    }

    func gestureRecognizer(
        _ one: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
    ) -> Bool {
        other === pan || other === pinch
    }

    @objc private func panned() {
        let now = CACurrentMediaTime()
        switch pan.state {
        case .began:
            move.grab()
            pan.setTranslation(.zero, in: self)
            lastDrag = now
        case .changed:
            let moved = pan.translation(in: self)
            pan.setTranslation(.zero, in: self)
            // 兩指在縮放時不要跟著轉。
            if pinch.state != .began, pinch.state != .changed {
                move.drag(Float(moved.x), Float(moved.y), Float(now - lastDrag))
            }
            lastDrag = now
        case .ended, .cancelled, .failed:
            // 停了一下才放手，就不要再滑出去。
            move.drop(stopped: now - lastDrag > 0.09 || !runs)
        default:
            break
        }
        refresh()
    }

    @objc private func pinched() {
        guard pinch.state == .changed else { return }
        move.pinch(Float(pinch.scale))
        pinch.scale = 1
        refresh()
    }

    @objc private func tapped(_ tap: UITapGestureRecognizer) {
        guard let shown else { return }
        let point = tap.location(in: self)
        shown.onTapFish(looking.flatMap { move.pick(point, among: seen($0, shown)) })
    }
}
