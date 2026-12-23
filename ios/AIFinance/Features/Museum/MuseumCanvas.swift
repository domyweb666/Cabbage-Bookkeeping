import MetalKit
import SwiftUI
import UIKit

/// 館的畫布和手勢：一指拖著看，兩指放大縮小。標籤用 SwiftUI 疊在上面，靠 camera 對位置。
struct MuseumCanvas: UIViewRepresentable {
    let renderer: MuseumRenderer
    @Binding var camera: MuseumCamera
    /// 整個館放得下時的倍率，縮放照這個算上下限。
    let fit: Float
    let isNight: Bool
    /// false 就停住，變了才補畫一格。
    let isMoving: Bool

    func makeUIView(context: Context) -> MuseumMetalView { MuseumMetalView(renderer: renderer) }
    func updateUIView(_ view: MuseumMetalView, context: Context) { view.apply(self) }
    static func dismantleUIView(_ view: MuseumMetalView, coordinator: ()) { view.stop() }
}

final class MuseumMetalView: MTKView {
    private enum Pace {
        static let calm = 30
        static let held = 60
    }

    private static let mostHalls = 2
    private static let mostZoom: Float = 150

    private let renderer: MuseumRenderer
    private var shown: MuseumCanvas?
    private let start = CACurrentMediaTime()

    init(renderer: MuseumRenderer) {
        self.renderer = renderer
        super.init(frame: .zero, device: renderer.device)
        colorPixelFormat = MuseumPixels.color
        depthStencilPixelFormat = MuseumPixels.depth
        sampleCount = MuseumPixels.samples
        (layer as? CAMetalLayer)?.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        preferredFramesPerSecond = Pace.calm
        enableSetNeedsDisplay = true
        isPaused = true
        isAccessibilityElement = false
        accessibilityElementsHidden = true
        let pan = UIPanGestureRecognizer(target: self, action: #selector(panned))
        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(pinched))
        addGestureRecognizer(pan)
        addGestureRecognizer(pinch)
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError("只從程式建立") }

    func stop() {
        isPaused = true
        shown = nil
        releaseDrawables()
    }

    func apply(_ new: MuseumCanvas) {
        shown = new
        if isPaused == new.isMoving {
            enableSetNeedsDisplay = !new.isMoving
            isPaused = !new.isMoving
        }
        refresh()
    }

    private func refresh() {
        if isPaused { setNeedsDisplay() }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        refresh()
    }

    override func draw(_ rect: CGRect) {
        guard let shown, window != nil, bounds.width > 0,
              UIApplication.shared.applicationState != .background,
              let pass = currentRenderPassDescriptor, let drawable = currentDrawable
        else { return }
        renderer.draw(
            shown.camera, size: bounds.size, isNight: shown.isNight,
            time: shown.isMoving ? Float(CACurrentMediaTime() - start) : nil, pass: pass, to: drawable
        )
    }

    @objc private func panned(_ pan: UIPanGestureRecognizer) {
        preferredFramesPerSecond = pan.state == .changed ? Pace.held : Pace.calm
        guard pan.state == .changed, let shown else { return }
        let moved = pan.translation(in: self)
        pan.setTranslation(.zero, in: self)
        shown.camera.pan(moved.x, moved.y, halls: Self.mostHalls)
    }

    @objc private func pinched(_ pinch: UIPinchGestureRecognizer) {
        guard pinch.state == .changed, let shown else { return }
        let zoom = shown.camera.zoom * Float(pinch.scale)
        pinch.scale = 1
        shown.camera.zoom = min(Self.mostZoom, max(shown.fit * 0.62, zoom))
    }
}
