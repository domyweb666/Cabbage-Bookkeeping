import CoreGraphics
import FinanceCore

/// 每個缸位的位置和大小（世界座標），標籤照這個貼。還沒修的是壞掉的小缸，跟最小的缸一樣大、一樣點得到。
struct MuseumSpot {
    let x: Float
    let z: Float
    let w: Float
    let d: Float
    let h: Float
    let hasTank: Bool
}

enum MuseumScene {
    /// 照缸位的編號排，跟 state.sites 一樣多。只是算數字，開不了立體畫面也有。
    static func spots(_ state: MuseumState) -> [MuseumSpot] {
        Museum3DPlan.spots(state).map {
            MuseumSpot(x: $0.x, z: $0.z, w: $0.w, d: $0.d, h: $0.h, hasTank: $0.hasTank)
        }
    }

    /// 這台裝置開不開得了立體畫面。
    static var isAvailable: Bool { MuseumRenderer.shared != nil }

    /// 點到哪個缸位。空地是 nil。
    static func site(at point: CGPoint, camera: MuseumCamera, size: CGSize, spots: [Museum3DSpot]) -> Int? {
        Museum3DPlan.hit(from: camera.start(of: point, in: size), toward: -MuseumCamera.toward, spots: spots)
    }
}
