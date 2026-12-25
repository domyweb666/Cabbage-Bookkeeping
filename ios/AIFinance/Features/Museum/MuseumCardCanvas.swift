import FinanceCore
import Metal
import SwiftUI

/// 主畫面卡片用的一張靜止圖。看得出來的東西變了才重畫，畫好之前和開不了立體畫面時是一片海水色。
struct MuseumCardCanvas: View {
    let state: MuseumState
    let hall: Int
    let isNight: Bool

    @Environment(\.displayScale) private var scale
    @Environment(\.scenePhase) private var phase
    @State private var image: CGImage?

    init(state: MuseumState, hall: Int, isNight: Bool) {
        self.state = state
        self.hall = hall
        self.isNight = isNight
    }

    /// 在背景不能畫，回來要再試一次。
    private struct Ask: Equatable {
        let look: MuseumCardLook
        let isAway: Bool
    }

    var body: some View {
        // 在這裡讀，主題換了這張圖才會重畫。
        let theme = TankThemeChoice.shared.active
        return GeometryReader { box in
            let look = MuseumCardLook(state, hall: hall, isNight: isNight, theme: theme, size: box.size, scale: scale)
            ZStack {
                Theme.hallSea
                if let image {
                    Image(decorative: image, scale: scale).resizable()
                }
            }
            .task(id: Ask(look: look, isAway: phase == .background)) {
                guard phase != .background, let made = await MuseumCardPainter.shared.image(look, state: state),
                      !Task.isCancelled
                else { return }
                image = made
            }
        }
        .accessibilityHidden(true)
    }
}

/// 圖上看得出來的東西。跟上次一樣就不用重畫。
struct MuseumCardLook: Equatable {
    struct Tank: Equatable {
        let kind: MuseumKind
        let level: Int
        let fish: [String]
        let hasShip: Bool
        let decor: [String]
    }

    let tanks: [Tank?]
    let star: Int
    let halls: Int
    let guest: MuseumGuest
    let hall: Int
    let isNight: Bool
    let theme: TankTheme
    let size: CGSize
    let scale: CGFloat

    init(_ state: MuseumState, hall: Int, isNight: Bool, theme: TankTheme, size: CGSize, scale: CGFloat) {
        tanks = state.sites.map { tank in
            tank.map {
                Tank(kind: $0.kind, level: $0.level, fish: $0.fish, hasShip: $0.hasShip, decor: $0.decor)
            }
        }
        star = state.star
        halls = state.halls
        guest = MuseumToday.guest(state)
        self.hall = hall
        self.isNight = isNight
        self.theme = theme
        self.size = size
        self.scale = scale
    }
}

/// 不靠畫面上的畫布，畫成一張圖。
@MainActor
final class MuseumCardPainter {
    static let shared = MuseumCardPainter()

    private var world: Museum3DWorld?
    /// 上一張。卡片捲出去再回來不用重畫。
    private var last: (look: MuseumCardLook, image: CGImage)?

    private init() {}

    func image(_ look: MuseumCardLook, state: MuseumState) async -> CGImage? {
        if let last, last.look == look { return last.image }
        let wide = Int((look.size.width * look.scale).rounded())
        let tall = Int((look.size.height * look.scale).rounded())
        guard wide > 0, tall > 0, let renderer = MuseumRenderer.shared else { return nil }
        // 一列的長度要是 256 的倍數。
        let row = (wide * 4 + 255) / 256 * 256
        guard let color = Self.texture(renderer, wide, tall, MuseumPixels.color, samples: MuseumPixels.samples),
              let depth = Self.texture(renderer, wide, tall, MuseumPixels.depth, samples: MuseumPixels.samples),
              let flat = Self.texture(renderer, wide, tall, MuseumPixels.color, samples: 1),
              let bytes = renderer.device.makeBuffer(length: row * tall, options: .storageModeShared),
              let buffer = renderer.queue.makeCommandBuffer()
        else { return nil }

        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = color
        pass.colorAttachments[0].resolveTexture = flat
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .multisampleResolve
        pass.depthAttachment.texture = depth
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.storeAction = .dontCare
        pass.depthAttachment.clearDepth = 1

        let world = self.world ?? Museum3DWorld(renderer.model)
        self.world = world
        world.show(state, guest: look.guest, grows: false)
        let camera = MuseumCamera.card(hall: look.hall, size: look.size)
        let halls = MuseumRenderer.halls(camera, size: look.size, count: MuseumToday.halls(state))
        renderer.drawHall(
            world.frame(halls: halls), camera: camera, size: look.size, isNight: look.isNight, time: world.clock,
            skin: look.theme.skin, pass: pass, buffer: buffer
        )

        guard let copy = buffer.makeBlitCommandEncoder() else { return nil }
        copy.copy(
            from: flat, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0),
            sourceSize: MTLSize(width: wide, height: tall, depth: 1), to: bytes, destinationOffset: 0,
            destinationBytesPerRow: row, destinationBytesPerImage: row * tall
        )
        copy.endEncoding()

        let isDone = await withCheckedContinuation { (done: CheckedContinuation<Bool, Never>) in
            buffer.addCompletedHandler { done.resume(returning: $0.status == .completed) }
            buffer.commit()
        }
        guard isDone, let image = Self.picture(bytes, wide, tall, row: row) else { return nil }
        last = (look, image)
        return image
    }

    private static func texture(
        _ renderer: MuseumRenderer, _ wide: Int, _ tall: Int, _ format: MTLPixelFormat, samples: Int
    ) -> MTLTexture? {
        let plan = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: format, width: wide, height: tall, mipmapped: false
        )
        if samples > 1 {
            plan.textureType = .type2DMultisample
            plan.sampleCount = samples
        }
        plan.usage = .renderTarget
        plan.storageMode = .private
        return renderer.device.makeTexture(descriptor: plan)
    }

    private static func picture(_ bytes: MTLBuffer, _ wide: Int, _ tall: Int, row: Int) -> CGImage? {
        let data = Data(bytes: bytes.contents(), count: row * tall)
        guard let provider = CGDataProvider(data: data as CFData), let space = CGColorSpace(name: CGColorSpace.sRGB)
        else { return nil }
        // 資料是 BGRA，整張不透明。
        let layout = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue
        return CGImage(
            width: wide, height: tall, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: row, space: space,
            bitmapInfo: CGBitmapInfo(rawValue: layout), provider: provider, decode: nil, shouldInterpolate: true,
            intent: .defaultIntent
        )
    }
}
