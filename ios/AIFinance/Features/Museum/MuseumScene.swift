import CoreGraphics
import FinanceCore

/// 每個缸位的位置和大小（世界座標），標籤照這個貼。還沒修的是空的小缸，跟最小的缸一樣大、一樣點得到。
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

    /// 點到哪個缸位。走道、空地都是 nil。
    static func site(at point: CGPoint, camera: MuseumCamera, size: CGSize, spots: [Museum3DSpot]) -> Int? {
        Museum3DPlan.hit(from: camera.start(of: point, in: size), toward: -MuseumCamera.toward, spots: spots)
    }

    /// 點到缸位、空地（含蓋好的店）還是設施（售票亭、飼料間那幾樣）。都沒點到是 nil。
    static func tap(
        at point: CGPoint, camera: MuseumCamera, size: CGSize, spots: [Museum3DSpot], lots: [Museum3DLot],
        facilities: [Museum3DFacilitySpot] = []
    ) -> Museum3DTap? {
        Museum3DPlan.tap(
            from: camera.start(of: point, in: size), toward: -MuseumCamera.toward, spots: spots, lots: lots,
            facilities: facilities
        )
    }

    /// 空地的標籤貼在哪裡（世界座標）：屋頂的高度、離鏡頭遠的那個角（畫面上是建築的右上）。
    /// 貼在腳邊會蓋住店面下半；貼在正上方會跟後排最右邊那一缸的標籤擠在一起；再往鏡頭靠會被「今天」卡蓋住。
    /// 開不了立體畫面也算得出來。
    static func lotPoint(hall: Int, state: MuseumState) -> SIMD3<Float>? {
        guard let lot = Museum3DPlan.lots(state).first(where: { $0.hall == hall }) else { return nil }
        return SIMD3(lot.x + lot.w * 0.25, lot.h, lot.z - lot.d * 0.56)
    }

    /// 設施的標籤貼在哪裡：原則跟缸的標籤一樣貼在腳邊、靠鏡頭那一邊，再各自挪開，不要跟缸的標籤疊在一起。
    static func facilityPoint(_ spot: Museum3DFacilitySpot) -> SIMD3<Float> {
        let foot = SIMD3<Float>(spot.x, 0.05, spot.z + spot.d / 2)
        switch spot.facility {
        // 往畫面左邊挪一點，讓開右邊那一缸的標籤。
        case .booth, .nursery: return foot + SIMD3(-0.28, 0, 0.28)
        // 板子兩邊都是缸的標籤，貼在它左邊的走道上，板子才看得到。
        case .board: return foot + SIMD3(-2.7, 0, 0)
        // 腳邊會被「今天」卡切到，往上提；左邊是最前面那一缸的標籤，往右讓一點。
        case .pantry: return foot + SIMD3(spot.w * 0.1, 1.05, 0)
        case .pool, .filter: return foot
        }
    }
}
