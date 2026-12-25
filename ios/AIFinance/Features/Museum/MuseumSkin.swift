import FinanceCore
import Foundation
import simd

/// 魚缸主題給畫的人用的那組數字：水色、缸框、燈、缸底、背板、造景和魚自己發多少光。
/// 沒換主題時整個是 nil，畫法一個數字都不動，畫面跟沒有主題的時候一樣。
/// 顏色都是線性的（霧除外），燈是顏色乘過強度。數字照 design/tank-themes-1225 的 theme.js。
struct MuseumSkin {
    /// 水：上面的顏色、下面的顏色。
    let water: SIMD3<Float>
    let deep: SIMD3<Float>
    /// 看魚頁越後面越像這個顏色。這個是 sRGB。
    let fog: SIMD3<Float>
    /// 水面、光束、背後那圈光。
    let lit: SIMD3<Float>
    /// 看魚頁地板上的水光，館裡晚上落在地上的光。
    let floor: SIMD3<Float>
    /// 檯子上那條光、館裡缸上的燈。
    let strip: SIMD4<Float>
    let stand: SIMD4<Float>
    let trim: SIMD4<Float>
    /// 看魚頁的四盞燈。
    let key: SIMD3<Float>
    let front: SIMD3<Float>
    let rim: SIMD3<Float>
    let sky: SIMD3<Float>
    let ground: SIMD3<Float>
    /// 缸底：底色、大圓點的顏色、小亮點發多少光。
    let bed: SIMD3<Float>
    let bedDot: SIMD3<Float>
    let bedGlow: Float
    /// 背板：下面、上面、圓點發的光。
    let wallLow: SIMD3<Float>
    let wallHigh: SIMD3<Float>
    let wallGlow: SIMD3<Float>
    /// 造景：乘上去的顏色、照原色發多少光。
    let decor: SIMD3<Float>
    let decorGlow: SIMD3<Float>
    /// 魚：照換過的顏色發多少光。
    let fishGlow: Float

    /// 晚上看魚頁的燈弱一點，跟草稿 style.js 的 SHOW.dark.k 一樣。
    private static let nightShare: Float = 0.86

    /// 夜光：整缸暗成深藍紫，水草、缸底的小點、背板的圓點自己發光，缸框黑、燈條紫，魚換夜光配色。
    static let glow = MuseumSkin(
        water: tone(0x3450c8), deep: tone(0x070b33),
        fog: SIMD3(6, 10, 44) / 255,
        lit: tone(0x6f8cff),
        // 草稿：水色和「水色混一半 9ff5ee」三七分。
        floor: tone(0x3450c8) * 0.85 + tone(0x9ff5ee) * 0.15,
        strip: SIMD4(tone(0x9d7bff), 1),
        stand: SIMD4(tone(0x090920), 1), trim: SIMD4(tone(0x0b0b22), 1),
        key: tone(0x9a86ff) * 2.4, front: tone(0x8ea0ff) * 1.0, rim: tone(0x58f0ff) * 2.2,
        sky: tone(0x6c7cff) * 0.35, ground: tone(0x1a1040) * 0.35,
        bed: tone(0x1a2152), bedDot: tone(0x232b66), bedGlow: 1.6,
        wallLow: tone(0x10143f), wallHigh: tone(0x1c2466), wallGlow: tone(0x4fe8ff),
        decor: tone(0x8f96d8), decorGlow: tone(0x7fffe6) * 1.25,
        // 樣張是 0.42，河豚偏暗；調到 0.55，魚身也不再染紫。
        fishGlow: 0.55
    )

    /// 0x3450c8 這種寫法的顏色換成線性。
    private static func tone(_ hex: UInt32) -> SIMD3<Float> {
        func part(_ shift: UInt32) -> Float {
            let v = Float((hex >> shift) & 0xff) / 255
            return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        return SIMD3(part(16), part(8), part(0))
    }

    /// 看魚頁的燈和水的顏色換成主題的。位置、角度、霧的遠近不動。
    func light(_ show: inout MuseumShow, isNight: Bool) {
        let share: Float = isNight ? Self.nightShare : 1
        show.key = SIMD4(key * share, show.key.w)
        show.frontColor = SIMD4(front * share, show.frontColor.w)
        show.rimColor = SIMD4(rim * share, show.rimColor.w)
        show.sky = SIMD4(sky * share, show.sky.w)
        show.ground = SIMD4(ground * share, show.ground.w)
        show.fog = SIMD4(fog, show.fog.w)
        show.lit = SIMD4(lit, show.lit.w)
        show.glow = SIMD4(floor, show.glow.w)
    }
}

extension MuseumRenderer {
    /// 照主題改一樣東西。沒有主題、或不是缸裡的東西，原樣還回去。館和看魚頁都走這裡。
    func dressed(_ made: MuseumItem, _ item: Museum3DItem, _ skin: MuseumSkin?) -> MuseumItem {
        guard let skin, item.inTank else { return made }
        var made = made
        let part = item.part
        switch part.kind {
        case .water:
            made.a = SIMD4(skin.water, made.a.w)
            made.b = SIMD4(skin.deep, made.b.w)
        case .bed:
            made.a = SIMD4(skin.bed, made.a.w)
            made.b = SIMD4(skin.bedDot, made.b.w)
            made.glow = SIMD4(skin.bedGlow, skin.bedGlow, skin.bedGlow, 0)
        case .pool:
            made.a = SIMD4(skin.floor, made.a.w)
        case .flat:
            // 水面那一片跟著水色；館裡缸上的燈變成主題的光條。玻璃不動。
            if part.role == .top { made.color = SIMD4(skin.water, made.color.w) }
            if part.role == .trim { made.color = SIMD4(skin.strip.x, skin.strip.y, skin.strip.z, made.color.w) }
        case .lit:
            dressSolid(&made, item, skin)
        default:
            break
        }
        return made
    }

    /// 吃光的那幾樣：館裡的缸框、背板、魚、造景。
    private func dressSolid(_ made: inout MuseumItem, _ item: Museum3DItem, _ skin: MuseumSkin) {
        if item.part.role == .trim {
            made.color = SIMD4(skin.trim.x, skin.trim.y, skin.trim.z, made.color.w)
        } else if item.part.role == .cliff {
            made.a = SIMD4(skin.wallLow, made.a.w)
            made.b = SIMD4(skin.wallHigh, made.b.w)
            made.glow = SIMD4(skin.wallGlow, 2)
        } else if model.meshes[item.part.mesh].morph >= 0 {
            made.glow = SIMD4(skin.fishGlow, skin.fishGlow, skin.fishGlow, 1)
        } else {
            let tinted = SIMD3(made.color.x, made.color.y, made.color.z) * skin.decor
            made.color = SIMD4(tinted, made.color.w)
            made.glow = SIMD4(skin.decorGlow, 0)
        }
    }
}
