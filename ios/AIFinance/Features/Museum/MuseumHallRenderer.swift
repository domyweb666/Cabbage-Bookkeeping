import CoreGraphics
import FinanceCore
import Metal
import simd

/// 畫館：斜俯視，沒有遠近。
extension MuseumRenderer {
    /// 草稿 world.js 的 sky 燈。
    private static let fillWay = simd_normalize(SIMD3<Float>(-6, 8, 9))
    /// 包住一個館的球：中間離館的中心多遠、多大。
    private static let hallMiddle = SIMD3<Float>(2.1, 0.7, 0)
    private static let hallRadius: Float = 12.5

    /// 看得到的館，從第幾個到第幾個。
    static func halls(_ camera: MuseumCamera, size: CGSize, count: Int) -> ClosedRange<Int> {
        let view = camera.matrix(size: size)
        let seen = (0..<max(1, count)).filter { hall in
            let middle = hallMiddle - SIMD3(0, 0, Float(hall) * MuseumCamera.hallDepth)
            return sees(view, SIMD4(middle, hallRadius))
        }
        guard let first = seen.first, let last = seen.last else {
            let near = min(max(0, count - 1), max(0, Int((-camera.z / MuseumCamera.hallDepth).rounded())))
            return near...near
        }
        return first...last
    }

    /// 球有沒有碰到畫面。鏡頭沒有遠近，一單位在哪裡都一樣大。
    private static func sees(_ view: simd_float4x4, _ ball: SIMD4<Float>) -> Bool {
        let p = view * SIMD4<Float>(ball.x, ball.y, ball.z, 1)
        let wide = simd_length(SIMD3(view.columns.0.x, view.columns.1.x, view.columns.2.x)) * ball.w
        let tall = simd_length(SIMD3(view.columns.0.y, view.columns.1.y, view.columns.2.y)) * ball.w
        return abs(p.x) <= 1 + wide && abs(p.y) <= 1 + tall
    }

    /// 包住這樣東西的球，世界座標。
    private func ball(_ item: Museum3DItem) -> SIMD4<Float> {
        let ball = model.meshes[item.part.mesh].ball
        let p = item.place * SIMD4<Float>(ball.x, ball.y, ball.z, 1)
        return SIMD4(p.x, p.y, p.z, ball.w * item.place.most)
    }

    private static func pipe(_ item: Museum3DItem, _ vertex: String) -> Pipe {
        let names: [Museum3DModel.Kind: String] = [
            .lit: "museumLit", .tile: "museumTile", .bed: "museumBed", .flat: "museumFlat",
            .glare: "museumGlare", .water: "museumWater", .pool: "museumPool", .sea: "museumSea",
        ]
        // 注水中的造景：水面以上先不畫。
        if item.cut != nil, item.part.kind == .lit { return Pipe(vertex: vertex, fragment: "museumCutLit") }
        return Pipe(vertex: vertex, fragment: names[item.part.kind] ?? "museumLit", isClear: item.part.isClear)
    }

    func drawHall(
        _ scene: Museum3DWorld.Frame, camera: MuseumCamera, size: CGSize, isNight: Bool, time: Float,
        glow: Museum3DGlow = .bright, skin: MuseumSkin? = nil, pass: MTLRenderPassDescriptor, buffer: MTLCommandBuffer
    ) {
        let look = isNight ? model.night : model.day
        var frame = MuseumFrame(
            view: camera.matrix(size: size), sunView: camera.sunMatrix, eye: SIMD4(MuseumCamera.toward, time)
        )
        frame.sun = SIMD4(MuseumCamera.sun, 0)
        frame.sunColor = look.sun
        frame.fill = SIMD4(Self.fillWay, 0)
        frame.fillColor = look.fill
        frame.sky = look.sky
        frame.ground = look.ground
        frame.sea = look.sea
        frame.foam = look.foam
        // 六樣還沒裝完，整個館暗一點、灰一點。
        frame.glow = SIMD4(glow.light(isNight: isNight), glow.color, 0, 0)

        let bones = self.bones(scene.bones)
        let balls = scene.items.map { ball($0) }
        let casts = zip(scene.items, balls).filter { Self.sees(frame.sunView, $0.1) }.map { $0.0 }
        castShadows(shadowRuns(casts), frame: frame, bones: bones, buffer: buffer)

        let shown = zip(scene.items, balls).filter { Self.sees(frame.view, $0.1) }
        let make: (Museum3DItem) -> MuseumItem = { item in
            let made = self.fill(item, color: item.bones >= 0 ? look.people : isNight ? item.part.night : item.part.day)
            var done = self.dressed(made, item, skin)
            if item.worn > 0 {
                // 壞掉的、剛修到一半的缸：顏色壓成灰灰的。
                let tint = Museum3DGlow.tint(worn: item.worn, isNight: isNight)
                done.color *= SIMD4(tint, tint, tint, 1)
            }
            return done
        }
        let choose: (Museum3DItem) -> Pipe = { Self.pipe($0, self.vertexName($0, isShadow: false)) }
        // 地上的光只有晚上才有。
        let clears = shown.filter { $0.0.part.isClear && ($0.0.part.kind != .pool || isNight) }.sorted { one, two in
            if one.0.part.order != two.0.part.order { return one.0.part.order < two.0.part.order }
            return Self.depth(one.1) < Self.depth(two.1)
        }

        // 縮很小時海面鋪不滿，外面也要是海的顏色（跟 Theme.hallSea 同一個）。
        pass.colorAttachments[0].clearColor = isNight
            ? MTLClearColor(red: 6.0 / 255, green: 27.0 / 255, blue: 36.0 / 255, alpha: 1)
            : MTLClearColor(red: 28.0 / 255, green: 117.0 / 255, blue: 131.0 / 255, alpha: 1)
        guard let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        begin(encoder, frame: frame, bones: bones)
        useSolid(encoder)
        encode(solidRuns(shown.map { $0.0 }.filter { !$0.part.isClear }, pipe: choose, make: make), encoder)
        useClear(encoder)
        encode(clearRuns(clears.map { $0.0 }, pipe: choose, make: make), encoder)
        encoder.endEncoding()
    }

    /// 越大離鏡頭越近。
    private static func depth(_ ball: SIMD4<Float>) -> Float {
        simd_dot(SIMD3(ball.x, ball.y, ball.z), MuseumCamera.toward)
    }
}
