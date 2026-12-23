import MetalKit
import SwiftUI
import UIKit

// 主畫面 3D 轉盤魚缸的畫面元件（介面：docs/3D魚缸-程式介面-2026-12-23.md）。
// 這裡管畫布、手勢、什麼時候畫一格；東西怎麼動在 TankScene，怎麼畫在 TankRenderer。

/// 一缸。
struct TankRingItem: Equatable, Identifiable {
    /// TankStatus.id
    let id: String
    /// 佈景代號，不含 "scene-"。
    let scene: String
    /// 模型名字，一條一個，最多 8。
    let fish: [String]
    let waterPercent: Int
}

/// 剛剛發生的事。
struct TankRingEvents: Equatable {
    /// 剛記下的那一筆。id 變了就掉一條進去（fish 裡已經含牠）。
    var arriving: Arrival?
    /// 剛刪的，搭配 leavingTank：那一缸有一條游走淡掉。
    var leaving: [UUID]
    var leavingTank: [UUID: String]
    /// 缸的 id → 晃過幾次，加 1 就晃。
    var rocks: [String: Int]

    struct Arrival: Equatable {
        let id: UUID
        let tank: String
        let fish: String
        /// 等幾秒才掉。
        let delay: Double
    }
}

struct TankRingView: UIViewRepresentable {
    /// 有沒有 Metal、著色器和資料檔讀不讀得到。第一次問會去開，之後直接回答。
    static var isSupported: Bool { TankGPU.shared != nil }

    let items: [TankRingItem]
    @Binding var front: Int
    let events: TankRingEvents
    /// false 就停住：不播過場，資料變了補畫一格。
    let isMoving: Bool
    let isDark: Bool
    /// 旁邊的缸往這個顏色淡掉。
    let background: UIColor
    let onTap: () -> Void

    func makeUIView(context: Context) -> TankMetalView {
        TankMetalView(gpu: TankGPU.shared)
    }

    func updateUIView(_ view: TankMetalView, context: Context) {
        view.apply(self)
    }

    static func dismantleUIView(_ view: TankMetalView, coordinator: ()) {
        view.stop()
    }
}

// MARK: - 畫布

/// 自己就是畫布。動的時候由 MTKView 的時鐘一直叫 draw；停住時要 setNeedsDisplay 才畫一格。
final class TankMetalView: MTKView {
    private enum Pace {
        static let calm = 30
        static let lively = 60
        /// 一格最多當作過了這麼久：離開再回來不會一下子衝過去。
        static let longest = 0.25
        /// 停住時拿不到畫布，隔多久再試、最多試幾次。
        static let retry = 0.1
        static let retryMost = 20
    }

    private enum Drag {
        /// 拖一個畫面寬是幾缸（樣品是 2.1 弧度，一缸 90 度）。
        static let cardsPerWidth = 2.1 / (Double.pi / 2)
    }

    private let scene: TankScene
    private let renderer: TankRenderer?
    private let pan = UIPanGestureRecognizer()
    private let tap = UITapGestureRecognizer()
    /// 上一次外面給的樣子，用來看這次有沒有變。
    private var shown: TankRingView?
    /// 外面的 front 上次是多少。變了才轉，自己轉的不算。
    private var knownFront = 0
    private var look = TankRenderer.Look(background: SIMD3(repeating: 1), isDark: false)
    /// 上一格的時間；停住或剛恢復時沒有。
    private var lastTime: Double?
    private var lastPan = 0.0
    private var retries = 0

    init(gpu: TankGPU?) {
        scene = TankScene(halfHeight: { gpu?.halfHeight(of: $0) ?? 0 })
        renderer = gpu.map { TankRenderer(gpu: $0) }
        super.init(frame: .zero, device: gpu?.device)
        setUpCanvas()
        setUpGestures()
        scene.onTurn = { [weak self] index in self?.report(index) }
        NotificationCenter.default.addObserver(
            self, selector: #selector(partLoaded), name: TankRenderer.didLoad, object: nil
        )
    }

    @available(*, unavailable)
    required init(coder: NSCoder) {
        fatalError("只從程式建立")
    }

    private func setUpCanvas() {
        colorPixelFormat = TankCanvas.color
        depthStencilPixelFormat = TankCanvas.depth
        sampleCount = TankCanvas.samples
        clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        backgroundColor = .clear
        isOpaque = false
        layer.isOpaque = false
        // 講明數值是 sRGB，旁邊的缸淡到最後才會跟頁面的底色同一個顏色。
        (layer as? CAMetalLayer)?.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        preferredFramesPerSecond = Pace.calm
        // 一開始先停住，apply 再決定。
        enableSetNeedsDisplay = true
        isPaused = true
        // 讀屏由外面包。
        isAccessibilityElement = false
        accessibilityElementsHidden = true
    }

    private func setUpGestures() {
        pan.maximumNumberOfTouches = 1
        pan.addTarget(self, action: #selector(panned))
        tap.addTarget(self, action: #selector(tapped))
        addGestureRecognizer(pan)
        addGestureRecognizer(tap)
    }

    /// 畫面拆掉：停時鐘、放掉畫布。
    func stop() {
        NotificationCenter.default.removeObserver(self)
        isPaused = true
        enableSetNeedsDisplay = false
        shown = nil
        scene.onTurn = nil
        releaseDrawables()
    }

    // MARK: 外面給的資料

    /// SwiftUI 常常叫，沒變的就不做事。這裡面不可以直接改 front。
    func apply(_ new: TankRingView) {
        let old: TankRingView? = shown
        shown = new
        let now: Double = CACurrentMediaTime()
        let front: Int = new.front
        var isChanged: Bool = old == nil

        if old == nil || old?.isMoving != new.isMoving {
            scene.setMoving(new.isMoving, now: now)
            setClock(running: new.isMoving)
            isChanged = true
        }
        // 換了順序時 front 和 items 一起變：先照 id 對好缸，再看要不要轉。
        if old == nil || old?.items != new.items || old?.events != new.events {
            scene.update(items: new.items, events: new.events, front: front, now: now)
            isChanged = true
            // 缸換了順序，scene 已經照新的 front 對好；同一缸只是編號變了，下面不要再轉一次。
            if old?.items.map(\.id) != new.items.map(\.id) { knownFront = front }
        }
        if front != knownFront {
            knownFront = front
            if scene.front != front { scene.turn(to: front) }
            isChanged = true
        }
        let paint = TankRenderer.Look(background: Self.numbers(new.background, isDark: new.isDark), isDark: new.isDark)
        if paint != look {
            look = paint
            isChanged = true
        }
        if isChanged { refresh() }
    }

    private static func numbers(_ color: UIColor, isDark: Bool) -> SIMD3<Float> {
        let traits = UITraitCollection(userInterfaceStyle: isDark ? .dark : .light)
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        color.resolvedColor(with: traits).getRed(&red, green: &green, blue: &blue, alpha: nil)
        return SIMD3<Float>(Float(red), Float(green), Float(blue))
    }

    /// 轉到別缸了，跟外面說。可能是在 updateUIView 裡面算出來的，等這一輪更新完再改。
    private func report(_ index: Int) {
        DispatchQueue.main.async { [weak self] in
            guard let self, let shown = self.shown, self.scene.front == index else { return }
            self.knownFront = index
            if shown.front != index { shown.front = index }
        }
    }

    // MARK: 時鐘

    private func setClock(running: Bool) {
        lastTime = nil
        enableSetNeedsDisplay = !running
        isPaused = !running
    }

    /// 停住的時候補畫一格；動的時候下一格自己會畫到。
    private func refresh() {
        guard isPaused else { return }
        retries = 0
        setNeedsDisplay()
    }

    @objc private func partLoaded() { refresh() }

    override func layoutSubviews() {
        super.layoutSubviews()
        refresh()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        lastTime = nil
        if window != nil { refresh() }
    }

    override func draw(_ rect: CGRect) {
        guard let renderer, window != nil, bounds.width > 0, bounds.height > 0,
              UIApplication.shared.applicationState != .background
        else {
            lastTime = nil
            return
        }
        advance()
        guard let pass = currentRenderPassDescriptor, let drawable = currentDrawable else {
            retryLater()
            return
        }
        retries = 0
        renderer.draw(scene, look: look, pixels: drawableSize, pass: pass, to: drawable)
    }

    private func advance() {
        guard !isPaused else { return }
        let now: Double = CACurrentMediaTime()
        if let lastTime { scene.step(min(Pace.longest, max(0, now - lastTime)), now: now) }
        lastTime = now
        let pace: Int = scene.isLively ? Pace.lively : Pace.calm
        if preferredFramesPerSecond != pace { preferredFramesPerSecond = pace }
    }

    /// 停住時只有這一次機會，沒畫到會一直空白，所以晚一點再試。
    private func retryLater() {
        guard isPaused, shown != nil, retries < Pace.retryMost else { return }
        retries += 1
        DispatchQueue.main.asyncAfter(deadline: .now() + Pace.retry) { [weak self] in
            self?.setNeedsDisplay()
        }
    }

    // MARK: 手勢

    /// 一開始往左右動才算拖魚缸，往上下就讓給外面捲動。
    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard gestureRecognizer === pan else { return super.gestureRecognizerShouldBegin(gestureRecognizer) }
        let speed: CGPoint = pan.velocity(in: self)
        return abs(speed.x) > abs(speed.y)
    }

    @objc private func panned() {
        let place = Double(pan.translation(in: self).x)
        let width = Double(max(1, bounds.width))
        switch pan.state {
        case .began:
            lastPan = place
            scene.beginDrag()
        case .changed:
            let moved: Double = place - lastPan
            lastPan = place
            // 手指往左是看後面那一缸。
            scene.drag(cards: -moved / width * Drag.cardsPerWidth, points: moved)
        case .ended:
            letGo(speed: -Double(pan.velocity(in: self).x) / width * Drag.cardsPerWidth)
        case .cancelled, .failed:
            letGo(speed: 0)
        default:
            break
        }
    }

    private func letGo(speed: Double) {
        let index: Int = scene.endDrag(velocity: speed)
        knownFront = index
        if let shown, shown.front != index { shown.front = index }
        refresh()
    }

    @objc private func tapped() {
        scene.startleFront()
        shown?.onTap()
    }
}
