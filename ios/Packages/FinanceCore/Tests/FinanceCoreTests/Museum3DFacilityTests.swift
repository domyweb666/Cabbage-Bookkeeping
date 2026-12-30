import XCTest
@testable import FinanceCore

/// 全館各一座的設施在立體畫面上：模型在不在、跟著等級疊、點不點得到、有沒有擋到缸和走道。
final class Museum3DFacilityTests: XCTestCase {
    private static let names = (0...3).map { "booth/\($0)" } + (1...3).map { "board/\($0)" }
        + ["pantry", "nursery", "pool"].flatMap { kind in (0...3).map { "\(kind)/\($0)" } }
    private let way = SIMD3<Float>(-1, -1.12, -1)

    /// 五館全開、每個缸位都是最大的缸，設施照給的等級。
    private func state(_ levels: [MuseumFacility: Int] = [:]) -> MuseumState {
        var state = MuseumState()
        state.halls = 5
        state.sites = (0..<30).map { site in
            var tank = MuseumTank(kind: MuseumKind.allCases[site % 4], hall: site / 6, fish: [])
            tank.level = 2
            return tank
        }
        state.lots = Array(repeating: nil, count: 5)
        state.boothLevel = levels[.booth] ?? 0
        state.filterLevel = levels[.filter] ?? 0
        state.pantryLevel = levels[.pantry] ?? 0
        state.boardLevel = levels[.board] ?? 0
        state.nurseryLevel = levels[.nursery] ?? 0
        state.poolLevel = levels[.pool] ?? 0
        return state
    }

    private func drawn(in frame: Museum3DWorld.Frame, model: Museum3DModel) -> [String] {
        let used = Set(frame.items.map(\.part.mesh))
        return Self.names.filter { name in (model.groups[name] ?? []).allSatisfy { used.contains($0.mesh) } }
    }

    func testPartsAreThereAndLight() throws {
        let model = try Museum3DTests.model()
        for name in Self.names {
            let parts = try XCTUnwrap(model.groups[name], name)
            XCTAssertFalse(parts.isEmpty, name)
            XCTAssertLessThan(parts.reduce(0) { $0 + model.meshes[$1.mesh].n / 3 }, 2_000, name)
            XCTAssertTrue(parts.allSatisfy { $0.kind == .lit && !$0.isClear }, name)
        }
        let meshes = Self.names.flatMap { model.groups[$0]?.map(\.mesh) ?? [] }
        XCTAssertEqual(Set(meshes).count, meshes.count, "每一組的模型不共用，才認得出畫了哪一組")
    }

    /// 剛開始只有售票亭的小櫃台；能蓋了先畫一塊待建的地，升級再一級一級疊上去。
    func testPartsFollowTheLevels() throws {
        let model = try Museum3DTests.model()
        let world = Museum3DWorld(model)
        world.show(MuseumState(), guest: .school, grows: false)
        XCTAssertEqual(drawn(in: world.frame(halls: 0...4), model: model), ["booth/0"])
        XCTAssertEqual(world.facilities.map(\.facility), [.booth, .filter])

        world.show(state(), guest: .school, grows: false)
        XCTAssertEqual(
            drawn(in: world.frame(halls: 0...4), model: model), ["booth/0", "pantry/0", "nursery/0", "pool/0"]
        )
        XCTAssertEqual(drawn(in: world.frame(halls: 1...3), model: model), [], "中間三館沒有")
        XCTAssertEqual(drawn(in: world.frame(halls: 0...0), model: model), ["booth/0", "pantry/0"])

        let high = state([.booth: 2, .board: 3, .pantry: 1, .nursery: 3, .pool: 2])
        XCTAssertEqual(
            Museum3DPlan.facilityParts(hall: 0, state: high),
            ["booth/0", "booth/1", "booth/2", "board/1", "board/2", "board/3", "pantry/0", "pantry/1"]
        )
        XCTAssertEqual(
            Museum3DPlan.facilityParts(hall: 4, state: high),
            ["nursery/0", "nursery/1", "nursery/2", "nursery/3", "pool/0", "pool/1", "pool/2"]
        )
        world.show(high, guest: .school, grows: false)
        XCTAssertEqual(
            drawn(in: world.frame(halls: 0...4), model: model),
            Museum3DPlan.facilityParts(hall: 0, state: high) + Museum3DPlan.facilityParts(hall: 4, state: high)
        )

        var four = state([.pool: 0])
        four.halls = 4
        four.sites = Array(four.sites.prefix(24))
        XCTAssertEqual(Museum3DPlan.facilityParts(hall: 4, state: four), [], "還沒開到第五館")
        XCTAssertFalse(Museum3DPlan.facilities(four).contains { $0.facility == .pool || $0.facility == .nursery })
        XCTAssertTrue(Museum3DPlan.facilities(four).contains { $0.facility == .board }, "開到第三館就點得到導覽板")
    }

    /// 往每一樣設施看過去，點到的就是它；缸位和空地照舊。
    func testTapFindsEachFacility() {
        var all = state([.booth: 3, .filter: 3, .pantry: 3, .board: 3, .nursery: 3, .pool: 3])
        all.lots[0] = MuseumLot(kind: .gift, level: 3)
        let spots = Museum3DPlan.spots(all), lots = Museum3DPlan.lots(all), found = Museum3DPlan.facilities(all)
        XCTAssertEqual(Set(found.map(\.facility)), Set(MuseumFacility.allCases))
        XCTAssertEqual(found.filter { $0.facility == .board }.count, 2, "大門邊的小板子和館中間的大板子")
        XCTAssertEqual(found.filter { $0.facility == .filter }.map(\.hall), [0, 1, 2, 3, 4])
        for spot in found {
            let aim = SIMD3<Float>(spot.x, spot.h, spot.z)
            XCTAssertEqual(
                Museum3DPlan.tap(from: aim - way * 40, toward: way, spots: spots, lots: lots, facilities: found),
                .facility(spot.facility), "\(spot.facility)"
            )
            XCTAssertEqual(Museum3DPlan.hitFacility(from: aim - way * 40, toward: way, facilities: found), spot.facility)
        }
        for (site, spot) in spots.enumerated() {
            let aim = SIMD3<Float>(spot.x, spot.h, spot.z)
            XCTAssertEqual(
                Museum3DPlan.tap(from: aim - way * 40, toward: way, spots: spots, lots: lots, facilities: found),
                .site(site)
            )
        }
        for lot in lots {
            let aim = SIMD3<Float>(lot.x, lot.h, lot.z)
            XCTAssertEqual(
                Museum3DPlan.tap(from: aim - way * 40, toward: way, spots: spots, lots: lots, facilities: found),
                .lot(lot.hall)
            )
        }
        XCTAssertNil(Museum3DPlan.tap(
            from: SIMD3(0.3, 0, 0) - way * 40, toward: way, spots: spots, lots: lots, facilities: found
        ), "館中間的地板上沒東西")
    }

    /// 不疊在缸位、空地上，不壓到客人和館員走的地方；除了過濾設備，都在預設鏡頭保證看得到的那一塊裡面。
    func testFacilitiesKeepClear() {
        var all = state([.booth: 3, .filter: 3, .pantry: 3, .board: 3, .nursery: 3, .pool: 3])
        all.lots[0] = MuseumLot(kind: .gift, level: 3)
        let spots = Museum3DPlan.spots(all), lots = Museum3DPlan.lots(all)
        for one in Museum3DPlan.facilities(all) {
            let name = "\(one.facility) 第 \(one.hall) 館"
            let near = one.z - Museum3DPlan.z(ofHall: one.hall)
            let left = one.x - one.w / 2, right = one.x + one.w / 2, back = near - one.d / 2, front = near + one.d / 2
            for spot in spots {
                let apart = abs(spot.x - one.x) >= (spot.w + one.w) / 2 || abs(spot.z - one.z) >= (spot.d + one.d) / 2
                XCTAssertTrue(apart, name + "疊到缸位")
            }
            for lot in lots {
                let apart = abs(lot.x - one.x) >= (lot.w + one.w) / 2 || abs(lot.z - one.z) >= (lot.d + one.d) / 2
                XCTAssertTrue(apart, name + "疊到空地")
            }
            // 客人走 z ±1.45（左右各偏 0.26、看缸時再往外 0.3），x -8.6 到 6.0；人大約半徑 0.2。
            if right > -8.4, left < 6.3 {
                XCTAssertLessThan(max(abs(back), abs(front)), 1.45 - 0.26 - 0.2, name + "壓到走道")
                XCTAssertTrue(right < 5.7 || left > 6.3 || one.facility == .board, name + "壓到轉彎那一段")
            }
            // 館員在 x 9.7、z -4.6 到 -2.0 來回，那一帶只有過濾設備。
            if one.facility != .filter { XCTAssertTrue(right < 9.4 || back > -1.7, name + "壓到館員") }
            guard one.facility != .filter else { continue }
            // 地上的點要 x - z ≤ 11.05（右邊）、x - z ≥ -12.15（左邊）、x + z ≤ 11.88（下面，「今天」卡的上緣）。
            XCTAssertLessThanOrEqual(right - back, 11.05, name + "右邊被切")
            // 表演池的木台是圓的，盒子的角落是海，照圓算。
            let reach = one.facility == .pool ? one.w / 2 * Float(2).squareRoot() : (one.w + one.d) / 2
            XCTAssertGreaterThanOrEqual(one.x - near - reach, -12.15, name + "左邊被切")
            if one.facility == .pantry {
                // 飼料間貼著空地靠鏡頭那一邊，前緣右半會被「今天」卡蓋到一點；靠裡面那一邊（架子、桶子站的地方）要看得到。
                XCTAssertLessThan(right + back, 11.88, name)
                XCTAssertLessThan(one.x + front, 11.88, name)
            } else {
                XCTAssertLessThan(right + front, 11.88, name + "下面被今天卡蓋住")
            }
        }
    }
}
