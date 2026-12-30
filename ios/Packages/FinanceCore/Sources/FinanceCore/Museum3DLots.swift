import Foundation

/// 一間館的空地（世界座標）。位置和大小照草稿 lots.js 的 LOT，點擊和標籤都照這個。
public struct Museum3DLot: Equatable, Sendable {
    /// 第幾館。
    public let hall: Int
    public let x: Float
    public let z: Float
    public let w: Float
    public let d: Float
    /// 圍欄或房子多高。
    public let h: Float
    /// 蓋了什麼，還沒蓋是 nil。
    public let kind: MuseumLotKind?
}

/// 點到什麼。
public enum Museum3DTap: Equatable, Sendable {
    /// 第幾個缸位（全部館一起算）。
    case site(Int)
    /// 第幾館的空地。
    case lot(Int)
    /// 全館各一座的設施：售票亭、導覽板、飼料間、繁殖室、表演池、過濾設備（位置在 Museum3DFacility.swift）。
    case facility(MuseumFacility)
}

extension Museum3DPlan {
    /// 空地在館裡的中心（x、z）和長寬：跨在前場和後場中間那道矮牆的缺口上，預設鏡頭一打開就看得到。
    /// 鏡頭保證看得到的那一塊（寬 16.4、高 12.5，中心 x -0.65、z -0.1）在地上是 x - z ≤ 11.05、x + z ≤ 11.88，
    /// 整塊空地要在裡面。過濾設備和館員在後場離鏡頭遠的那一半。
    static let lotMiddle = SIMD2<Float>(8.025, 0.2)
    static let lotSize = SIMD2<Float>(2.85, 3.6)
    /// 圍欄多高、蓋好的多高（含招牌、遮棚）。
    static let lotFence: Float = 0.53
    static let lotRoof: Float = 1.35
    /// 過濾設備最多疊到 filter/3。
    static let filterTop = 3

    /// 每間開了的館一塊。空地還不能用的時候一塊都沒有，點不到、也不貼標籤。
    public static func lots(_ state: MuseumState) -> [Museum3DLot] {
        guard MuseumRules.lotsAreOpen(state) else { return [] }
        return (0..<state.halls).map { hall in
            let kind = state.lot(at: hall)?.kind
            return Museum3DLot(
                hall: hall, x: lotMiddle.x, z: z(ofHall: hall) + lotMiddle.y, w: lotSize.x, d: lotSize.y,
                h: kind == nil ? lotFence : lotRoof, kind: kind
            )
        }
    }

    /// 這間館的後場要畫哪幾組：過濾設備從 0 級疊到現在這一級，再加空地上的東西。
    /// 店也是從 1 級疊上去，每一級多幾樣。
    static func backstage(hall: Int, state: MuseumState) -> [String] {
        var names = (0...min(filterTop, max(0, state.filterLevel))).map { "filter/\($0)" }
        guard MuseumRules.lotsAreOpen(state) else { return names + ["lot/shut"] }
        guard let lot = state.lot(at: hall) else { return names + ["lot/empty"] }
        let top = min(MuseumParams.standard.lotTopLevel, max(1, lot.level))
        names += (1...top).map { "lot/\(lot.kind.rawValue)/\($0)" }
        return names
    }

    /// 從 start 往 way 看過去，最先碰到哪塊空地，回傳是第幾館。都沒有是 nil。
    public static func hitLot(from start: SIMD3<Float>, toward way: SIMD3<Float>, lots: [Museum3DLot]) -> Int? {
        nearest(lots.map { enter(from: start, toward: way, low: $0.low, high: $0.high) }).map { lots[$0.index].hall }
    }

    /// 缸位、空地、設施一起看，哪個先碰到算哪個。一樣遠的話缸位優先，再來是空地。
    public static func tap(
        from start: SIMD3<Float>, toward way: SIMD3<Float>, spots: [Museum3DSpot], lots: [Museum3DLot],
        facilities: [Museum3DFacilitySpot] = []
    ) -> Museum3DTap? {
        let site = nearest(spots.map { enter(from: start, toward: way, low: $0.low, high: $0.high) })
        let lot = nearest(lots.map { enter(from: start, toward: way, low: $0.low, high: $0.high) })
        let facility = nearest(facilities.map { enter(from: start, toward: way, low: $0.low, high: $0.high) })
        let other = min(site?.far ?? .infinity, lot?.far ?? .infinity)
        if let facility, facility.far < other { return .facility(facilities[facility.index].facility) }
        if let lot, lot.far < site?.far ?? .infinity { return .lot(lots[lot.index].hall) }
        return site.map { .site($0.index) }
    }

    /// 最近的那一個是第幾個、多遠。一樣遠的算前面那個。
    static func nearest(_ each: [Float?]) -> (index: Int, far: Float)? {
        var best: (index: Int, far: Float)?
        for (index, far) in each.enumerated() {
            guard let far, far < best?.far ?? .infinity else { continue }
            best = (index, far)
        }
        return best
    }

    /// 這條線走多遠會碰到這個盒子。碰不到是 nil。
    static func enter(
        from start: SIMD3<Float>, toward way: SIMD3<Float>, low: SIMD3<Float>, high: SIMD3<Float>
    ) -> Float? {
        var enter: Float = 0
        var leave = Float.infinity
        for axis in 0..<3 {
            if abs(way[axis]) < 1e-6 {
                if start[axis] < low[axis] || start[axis] > high[axis] { leave = -1 }
                continue
            }
            let one = (low[axis] - start[axis]) / way[axis]
            let two = (high[axis] - start[axis]) / way[axis]
            enter = max(enter, min(one, two))
            leave = min(leave, max(one, two))
        }
        return enter <= leave ? enter : nil
    }
}

extension Museum3DLot {
    var low: SIMD3<Float> { SIMD3(x - w / 2, 0, z - d / 2) }
    var high: SIMD3<Float> { SIMD3(x + w / 2, h, z + d / 2) }
}

extension Museum3DSpot {
    var low: SIMD3<Float> { SIMD3(x - w / 2, 0, z - d / 2) }
    var high: SIMD3<Float> { SIMD3(x + w / 2, h, z + d / 2) }
}
