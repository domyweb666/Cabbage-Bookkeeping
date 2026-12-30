import Foundation

// 全館各一座的設施在立體畫面上的位置：售票亭、導覽板、飼料間在第一館，繁殖室、表演池在第五館，過濾設備每館後場都有。
// 位置和大小照草稿 lots.js 最下面那一段（BOOTH、BOARD、BOARD2、PANTRY、NURSERY、DECK），改了那邊這裡要跟著改。
// 模型的名字是 booth/0…3、board/1…3、pantry/0…3、nursery/0…3、pool/0…3，每個是那一級多出來的，從最低一級疊上去。

/// 立體畫面上點得到的一樣設施（世界座標）。同一樣設施可以有不只一塊（導覽板有大門邊的小板子和館中間的大板子）。
public struct Museum3DFacilitySpot: Equatable, Sendable {
    public let facility: MuseumFacility
    /// 在第幾館。
    public let hall: Int
    public let x: Float
    public let z: Float
    public let w: Float
    public let d: Float
    public let h: Float
}

extension Museum3DPlan {
    /// 售票亭、導覽板、飼料間在第幾館；繁殖室、表演池在第幾館。
    static let frontHall = 0
    static let showHall = 4

    /// 售票亭：大門裡面、兩條走道中間，窗口朝館裡。每一級多高：櫃台、遮棚、棚子上的門票牌。
    static let boothMiddle = SIMD2<Float>(-7.19, 0.3)
    static let boothSize = SIMD2<Float>(0.87, 0.98)
    static let boothHeights: [Float] = [0.85, 1.8, 2.3, 2.3]
    /// 導覽板：大門邊本來那塊小的，和升級以後館中間多立的那塊大的。
    static let boardMiddle = SIMD2<Float>(-6.1, 0)
    static let boardSize = SIMD2<Float>(0.95, 0.95)
    static let boardHeight: Float = 1
    static let bigBoardMiddle = SIMD2<Float>(-1.1, -0.1)
    static let bigBoardSize = SIMD2<Float>(1.1, 1.1)
    static let bigBoardHeight: Float = 2.1
    /// 飼料間：後場，緊貼在空地靠鏡頭那一邊的外面，矮矮一排。
    static let pantryMiddle = SIMD2<Float>(8.725, 2.54)
    static let pantrySize = SIMD2<Float>(1.6, 0.73)
    static let pantryHeights: [Float] = [0.4, 0.8, 0.8, 0.8]
    /// 繁殖室：走道中間的一張長櫃，上面一排小缸。
    static let nurseryMiddle = SIMD2<Float>(4.65, 0)
    static let nurserySize = SIMD2<Float>(1.64, 0.6)
    static let nurseryHeights: [Float] = [0.4, 1, 1, 1.5]
    /// 表演池：左邊牆外搭在海上的圓木台，方的盒子包住整個圓。
    static let poolMiddle = SIMD2<Float>(-10.5, -0.9)
    static let poolSize = SIMD2<Float>(3.5, 3.5)
    static let poolHeights: [Float] = [0.5, 0.7, 1.1, 1.1]
    /// 過濾設備：0 級只有角落一台，再上去兩排擺開。
    static let filterMiddles = [SIMD2<Float>(8.72, -4.47), SIMD2<Float>(9.8, -3.7)]
    static let filterSizes = [SIMD2<Float>(1.6, 1.6), SIMD2<Float>(3.5, 3.1)]
    static let filterHeight: Float = 1.4
    /// 模型最多疊到第幾級。
    static let facilityTop = 3

    /// 這樣設施要不要畫：能蓋了，或是已經有等級。售票亭一開始就在。
    static func showsFacility(_ facility: MuseumFacility, state: MuseumState) -> Bool {
        state.level(of: facility) > 0 || MuseumRules.facilityIsOpen(facility, state: state)
    }

    /// 現在點得到的設施。館還沒開的、還不能蓋的都沒有。
    public static func facilities(_ state: MuseumState) -> [Museum3DFacilitySpot] {
        var all: [Museum3DFacilitySpot] = []
        func add(
            _ facility: MuseumFacility, hall: Int, middle: SIMD2<Float>, size: SIMD2<Float>, height: Float
        ) {
            guard hall < state.halls else { return }
            all.append(Museum3DFacilitySpot(
                facility: facility, hall: hall, x: middle.x, z: z(ofHall: hall) + middle.y,
                w: size.x, d: size.y, h: height
            ))
        }
        func level(_ facility: MuseumFacility) -> Int { min(facilityTop, max(0, state.level(of: facility))) }
        if showsFacility(.booth, state: state) {
            add(.booth, hall: frontHall, middle: boothMiddle, size: boothSize, height: boothHeights[level(.booth)])
        }
        if showsFacility(.board, state: state) {
            add(.board, hall: frontHall, middle: boardMiddle, size: boardSize, height: boardHeight)
            if level(.board) > 0 {
                add(.board, hall: frontHall, middle: bigBoardMiddle, size: bigBoardSize, height: bigBoardHeight)
            }
        }
        if showsFacility(.pantry, state: state) {
            add(.pantry, hall: frontHall, middle: pantryMiddle, size: pantrySize, height: pantryHeights[level(.pantry)])
        }
        if showsFacility(.nursery, state: state) {
            add(
                .nursery, hall: showHall, middle: nurseryMiddle, size: nurserySize,
                height: nurseryHeights[level(.nursery)]
            )
        }
        if showsFacility(.pool, state: state) {
            add(.pool, hall: showHall, middle: poolMiddle, size: poolSize, height: poolHeights[level(.pool)])
        }
        let wide = level(.filter) > 0 ? 1 : 0
        for hall in 0..<state.halls {
            add(.filter, hall: hall, middle: filterMiddles[wide], size: filterSizes[wide], height: filterHeight)
        }
        return all
    }

    /// 這間館要多畫哪幾組設施的模型。過濾設備在 backstage 那邊，這裡不管。
    static func facilityParts(hall: Int, state: MuseumState) -> [String] {
        func stack(_ facility: MuseumFacility, from first: Int) -> [String] {
            guard showsFacility(facility, state: state) else { return [] }
            let top = min(facilityTop, max(0, state.level(of: facility)))
            guard first <= top else { return [] }
            return (first...top).map { "\(facility.rawValue)/\($0)" }
        }
        switch hall {
        case frontHall: return stack(.booth, from: 0) + stack(.board, from: 1) + stack(.pantry, from: 0)
        case showHall: return stack(.nursery, from: 0) + stack(.pool, from: 0)
        default: return []
        }
    }

    /// 從 start 往 way 看過去，最先碰到哪一樣設施。都沒有是 nil。
    public static func hitFacility(
        from start: SIMD3<Float>, toward way: SIMD3<Float>, facilities: [Museum3DFacilitySpot]
    ) -> MuseumFacility? {
        nearest(facilities.map { enter(from: start, toward: way, low: $0.low, high: $0.high) })
            .map { facilities[$0.index].facility }
    }
}

extension Museum3DFacilitySpot {
    var low: SIMD3<Float> { SIMD3(x - w / 2, 0, z - d / 2) }
    var high: SIMD3<Float> { SIMD3(x + w / 2, h, z + d / 2) }
}
