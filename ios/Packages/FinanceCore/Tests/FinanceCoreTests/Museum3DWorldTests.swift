@testable import FinanceCore
import Foundation
import XCTest

/// 館怎麼拼、魚和人怎麼動。
final class Museum3DWorldTests: XCTestCase {
    private func tank(
        _ kind: MuseumKind, _ level: Int = 0, _ fish: [String], ship: Bool = false, decor: [String] = []
    ) -> MuseumTank {
        var tank = MuseumTank(kind: kind, hall: 0, fish: fish)
        tank.level = level
        tank.hasShip = ship
        tank.decor = decor
        return tank
    }

    /// 五館全開，每一種魚都有。
    private func full() -> MuseumState {
        var state = MuseumState()
        state.halls = 5
        let ids = (MuseumFish.all + MuseumFish.little).map(\.id)
        state.sites = (0..<30).map { site in
            tank(
                MuseumKind.allCases[site % 4], site % 3, (0..<4).map { ids[(site * 4 + $0) % ids.count] },
                ship: site % 5 == 0
            )
        }
        return state
    }

    private func corner(_ item: Museum3DItem) -> SIMD4<Float> { item.place.w }

    func testFirstDay() throws {
        let world = Museum3DWorld(try Museum3DTests.model())
        world.show(MuseumState(), guest: .school, grows: false)
        XCTAssertEqual(world.spots.count, 6)
        XCTAssertEqual(world.spots.map(\.hasTank), [true, false, false, false, false, false])
        let frame = world.frame(halls: 0...4)
        XCTAssertEqual(frame.items.filter { $0.wave != SIMD4(0, 0, 0, 0) }.count, 2, "兩條小魚")
        XCTAssertEqual(frame.bones.count, 6 * frame.items.filter { $0.bones >= 0 }.count)
        XCTAssertTrue(frame.items.allSatisfy { world.model.meshes.indices.contains($0.part.mesh) })
    }

    /// 停住的時候，同樣的進度每次都一模一樣。
    func testStillIsAlwaysTheSame() throws {
        let model = try Museum3DTests.model()
        let frames = (0..<2).map { _ in
            let world = Museum3DWorld(model)
            world.show(full(), guest: .photo, grows: false)
            return world.frame(halls: 0...4)
        }
        XCTAssertEqual(frames[0].items.map(\.place), frames[1].items.map(\.place))
        XCTAssertEqual(frames[0].items.map(\.wave), frames[1].items.map(\.wave))
        XCTAssertEqual(frames[0].bones, frames[1].bones)
    }

    /// 游一分鐘，頭尾都沒有穿出玻璃，也真的有動。
    func testFishStayBehindTheGlass() throws {
        let model = try Museum3DTests.model()
        let state = full()
        for (site, tank) in state.sites.enumerated() {
            guard let tank else { continue }
            let made = Museum3DTank(tank, site: site, model: model)
            XCTAssertEqual(made.swimmers.map(\.id), tank.fish)
            let before = made.swimmers.map(\.at)
            for _ in 0..<1800 {
                made.step(1 / 30)
                for fish in made.swimmers {
                    let c = abs(cos(fish.angle)), s = abs(sin(fish.angle))
                    let long = c * fish.ext.x + s * fish.ext.y, wide = s * fish.ext.x + c * fish.ext.y
                    // 比缸還寬的大魚會停在正中間。
                    XCTAssertLessThanOrEqual(abs(fish.at.x), max(0, made.size.x / 2 - long) + 0.001, fish.id)
                    XCTAssertLessThanOrEqual(abs(fish.at.z), max(0, made.size.z / 2 - wide) + 0.001, fish.id)
                    XCTAssertLessThan(fish.at.y, made.size.y, fish.id)
                    XCTAssertGreaterThan(fish.at.y, 0, fish.id)
                    XCTAssertTrue(fish.angle.isFinite)
                }
            }
            XCTAssertNotEqual(before, made.swimmers.map(\.at))
        }
    }

    /// 多一條魚，本來的魚留在原地；沒變的缸還是同一缸。
    func testOnlyChangedTanksAreRebuilt() throws {
        let model = try Museum3DTests.model()
        let made = Museum3DTank(tank(.food, 0, ["D01", "D02"]), site: 0, model: model)
        let places = made.swimmers.map(\.at)
        made.stock(["D02", "V01", "D01"])
        XCTAssertEqual(made.swimmers.map(\.id), ["D02", "V01", "D01"])
        XCTAssertEqual([made.swimmers[2].at, made.swimmers[0].at], places)
        made.stock(["D02", "還沒有的魚", "D01"])
        XCTAssertEqual(made.seen(["D02", "還沒有的魚", "D01"]).map(\.index), [0, 2])
    }

    /// 放了造景，缸裡多出那幾樣，而且都在玻璃裡、水面下。
    func testDecorStandsInTheTank() throws {
        let model = try Museum3DTests.model()
        for site in [0, 2, 3, 4] {
            for level in 0..<3 {
                let empty = Museum3DTank(tank(.fun, level, []), site: site, model: model)
                for first in Museum3DTests.decor.indices {
                    let ids = (0...level).map { Museum3DTests.decor[(first + $0) % Museum3DTests.decor.count] }
                    let made = Museum3DTank(tank(.fun, level, [], decor: ids), site: site, model: model)
                    let added = Array(made.parts.dropFirst(empty.parts.count))
                    let row = site < 3 ? "back" : "front"
                    let wanted = ids.enumerated().flatMap { spot, id in
                        model.groups["decor/\(id)/\(level)/\(row)/\(spot)"] ?? []
                    }
                    XCTAssertEqual(added.map(\.part.mesh), wanted.map(\.mesh))
                    XCTAssertGreaterThanOrEqual(added.count, ids.count)
                    for item in added {
                        let at = corner(item)
                        XCTAssertLessThan(abs(at.x), made.size.x / 2 - 0.2, "\(ids)")
                        XCTAssertLessThan(abs(at.z), made.size.z / 2 - 0.2, "\(ids)")
                        XCTAssertGreaterThan(at.y, 0, "\(ids)")
                        XCTAssertFalse(item.isFlipped)
                    }
                }
            }
        }
    }

    /// 造景變了要重組，沒變就是同一缸。沉船加兩個造景也放得下。
    func testDecorChangesTheShape() throws {
        let plain = tank(.food, 2, ["D01"], ship: true)
        let one = tank(.food, 2, ["D01"], ship: true, decor: ["G08"])
        let two = tank(.food, 2, ["D01"], ship: true, decor: ["G08", "G06"])
        let shapes = [plain, one, two].map { Museum3DTank.shape(of: $0, site: 0) }
        XCTAssertNotEqual(shapes[0], shapes[1])
        XCTAssertNotEqual(shapes[1], shapes[2])
        XCTAssertEqual(shapes[2], Museum3DTank.shape(of: two, site: 0))
        let model = try Museum3DTests.model()
        let counts = [plain, one, two].map { Museum3DTank($0, site: 0, model: model).parts.count }
        XCTAssertLessThan(counts[0], counts[1])
        XCTAssertLessThan(counts[1], counts[2])
    }

    /// 剛修好的缸在原地從灰的亮回來，全程不動、不壓扁、不拉長。
    func testNewTankIsMended() throws {
        let world = Museum3DWorld(try Museum3DTests.model())
        var state = MuseumState()
        world.show(state, guest: .school, grows: true)
        state.sites[1] = tank(.ride, 0, [])
        world.show(state, guest: .school, grows: true)
        func frame() throws -> Museum3DItem {
            let x = world.spots[1].x
            let items = world.frame(halls: 0...0).items
            return try XCTUnwrap(items.first { $0.inTank && $0.part.role == .trim && $0.part.kind == .lit && corner($0).x == x })
        }
        XCTAssertEqual(try frame().worn, 1, "一開始跟壞掉的缸一樣灰")
        var worn: Float = 1
        for _ in 0..<40 {
            let now = try frame()
            XCTAssertEqual(now.place.y.y, 1)
            XCTAssertEqual(now.place.w.y, 0.02, accuracy: 1e-4)
            XCTAssertLessThanOrEqual(now.worn, worn)
            worn = now.worn
            world.step(1 / 30, halls: 0...0)
        }
        XCTAssertEqual(try frame().worn, 0, "一秒多就亮回來了")
    }

    /// 還沒修的缸位擺空的缸：有框、有玻璃，沒有水、沒有魚，整個是灰的，而且點得到。
    func testEmptySitesShowWrecks() throws {
        let world = Museum3DWorld(try Museum3DTests.model())
        var state = MuseumState()
        world.show(state, guest: .school, grows: false)
        let first = world.frame(halls: 0...0).items
        let wrecks = first.filter { $0.worn == 1 }
        XCTAssertEqual(wrecks.filter { $0.part.kind == .lit && $0.part.role == .trim }.count, 5, "五個壞掉的缸各一個框")
        XCTAssertEqual(wrecks.filter { $0.part.kind == .bed }.count, 5)
        XCTAssertEqual(wrecks.filter { $0.part.role == .glass }.count, 10, "靠鏡頭的兩片玻璃有裂痕")
        XCTAssertTrue(wrecks.allSatisfy { !$0.inTank && $0.wave == SIMD4(0, 0, 0, 0) })
        XCTAssertEqual(first.filter { $0.part.kind == .water }.count, 1, "只有修好的那一缸有水")
        XCTAssertFalse(first.contains { $0.part.mesh == world.model.groups["plot"]?.first?.mesh }, "地上的藍圖不用了")
        for spot in world.spots {
            XCTAssertEqual(spot.h, Museum3DPlan.sizes[0].y, "壞掉的缸跟最小的缸一樣高，才點得到")
        }
        // 修好就不是空的缸了；停住時直接是修好的樣子。
        state.sites[1] = tank(.ride, 0, [])
        world.show(state, guest: .school, grows: false)
        let second = world.frame(halls: 0...0).items
        XCTAssertEqual(second.filter { $0.worn > 0 && $0.part.kind == .bed }.count, 4)
        XCTAssertEqual(second.filter { $0.part.kind == .water }.count, 2)
    }

    /// 搬走的缸還沒提起來的時候，原來的缸位先不擺空的缸，不然兩個框疊在一起。
    func testWreckWaitsForTheTankToLeave() throws {
        let world = Museum3DWorld(try Museum3DTests.model())
        var state = MuseumState()
        world.show(state, guest: .school, grows: true)
        XCTAssertTrue(MuseumRules.move(from: 0, to: 4, state: &state))
        world.show(state, guest: .school, grows: true)
        func wrecks() -> Int {
            world.frame(halls: 0...0).items.filter { $0.worn == 1 && $0.part.kind == .bed }.count
        }
        XCTAssertEqual(wrecks(), 4, "剛提起來，原來的位置還空著")
        for _ in 0..<60 { world.step(1 / 30, halls: 0...0) }
        XCTAssertEqual(wrecks(), 5, "搬走以後原來的位置是壞掉的缸")
    }

    /// 裝一樣開館布置，館慢慢亮一階；停住的時候直接到。
    func testGlowFollowsTheSetup() throws {
        let world = Museum3DWorld(try Museum3DTests.model())
        var state = MuseumState()
        world.show(state, guest: .school, grows: true)
        XCTAssertEqual(world.glow, Museum3DGlow(paid: 0, count: 6), "第一次不演，直接是現在的樣子")
        state.paid = 1
        world.show(state, guest: .school, grows: true)
        XCTAssertEqual(world.glow, Museum3DGlow(paid: 0, count: 6), "還沒開始亮")
        var share = world.glow.share
        for _ in 0..<30 {
            world.step(1 / 30, halls: 0...0)
            XCTAssertGreaterThanOrEqual(world.glow.share, share)
            share = world.glow.share
        }
        XCTAssertEqual(world.glow, Museum3DGlow(paid: 1, count: 6))
        state.paid = 6
        world.show(state, guest: .school, grows: false)
        XCTAssertEqual(world.glow, .bright)
    }

    func testGuestsWalkInTheLane() throws {
        let world = Museum3DWorld(try Museum3DTests.model())
        for guest in MuseumGuest.allCases {
            world.show(full(), guest: guest, grows: false)
            let before = world.frame(halls: 0...0).items.filter { $0.bones >= 0 }.map { corner($0) }
            for _ in 0..<900 { world.step(1 / 30, halls: 0...0) }
            let after = world.frame(halls: 0...0).items.filter { $0.bones >= 0 }.map { corner($0) }
            XCTAssertEqual(before.count, after.count)
            XCTAssertGreaterThan(before.count, 3)
            XCTAssertNotEqual(before, after)
            for at in after.dropLast() {
                XCTAssertLessThan(abs(at.z), 2.2)
                XCTAssertLessThan(abs(at.x), 9)
            }
        }
        XCTAssertEqual(Museum3DCrowd.size(0), 0)
        XCTAssertEqual(Museum3DCrowd.size(500), 13)
    }

    /// 從鏡頭那邊往每個缸位中間看過去，點到的就是那一個。
    func testTapFindsTheSite() {
        var state = full()
        state.sites[3] = nil
        let spots = Museum3DPlan.spots(state)
        let way = SIMD3<Float>(-1, -1.12, -1)
        for (site, spot) in spots.enumerated() {
            let aim = SIMD3<Float>(spot.x, spot.h, spot.z)
            XCTAssertEqual(Museum3DPlan.hit(from: aim - way * 40, toward: way, spots: spots), site)
        }
        XCTAssertNil(Museum3DPlan.hit(from: SIMD3(0, 0, 0) - way * 40, toward: way, spots: spots), "走道中間")
        XCTAssertNil(Museum3DPlan.hit(from: SIMD3(60, 0, 60) - way * 40, toward: way, spots: spots))
    }

    // MARK: 後場：過濾設備和空地

    /// 這一格畫了哪幾組。每一組的模型都是自己的，看模型就認得出來。
    private func drawn(_ names: [String], in frame: Museum3DWorld.Frame, model: Museum3DModel) -> [String] {
        let used = Set(frame.items.map(\.part.mesh))
        return names.filter { name in
            guard let parts = model.groups[name], !parts.isEmpty else { return false }
            return parts.allSatisfy { used.contains($0.mesh) }
        }
    }

    private static let filters = (0...3).map { "filter/\($0)" }
    private static let lotNames = ["lot/shut", "lot/empty"]
        + MuseumLotKind.allCases.flatMap { kind in (1...3).map { "lot/\(kind.rawValue)/\($0)" } }

    /// 修好三個缸，空地才能用。
    private func charging() -> MuseumState {
        var state = MuseumState()
        for site in 1...2 { state.sites[site] = tank(.ride, 0, []) }
        return state
    }

    /// 後場的零件都在檔案裡，而且館自己不再帶著過濾設備。
    func testBackstagePartsAreThere() throws {
        let model = try Museum3DTests.model()
        for name in Self.filters + Self.lotNames {
            let parts = try XCTUnwrap(model.groups[name], name)
            XCTAssertFalse(parts.isEmpty, name)
            XCTAssertLessThan(parts.reduce(0) { $0 + model.meshes[$1.mesh].n / 3 }, 5_000, name)
            XCTAssertTrue(parts.allSatisfy { $0.kind == .lit && !$0.isClear }, name)
        }
        let meshes = (Self.filters + Self.lotNames).flatMap { model.groups[$0]?.map(\.mesh) ?? [] }
        XCTAssertEqual(Set(meshes).count, meshes.count, "每一組的模型不共用，才認得出畫了哪一組")
        for hall in 0..<5 {
            let tris = (model.groups["hall/\(hall)"] ?? []).reduce(0) { $0 + model.meshes[$1.mesh].n / 3 }
            XCTAssertLessThan(tris, 12_000, "過濾設備拆出去了，館變輕")
        }
    }

    /// 過濾設備從 0 級疊到現在這一級。
    func testFilterFollowsTheLevel() throws {
        let model = try Museum3DTests.model()
        let world = Museum3DWorld(model)
        var state = MuseumState()
        for level in 0...3 {
            state.filterLevel = level
            world.show(state, guest: .school, grows: false)
            let seen = drawn(Self.filters, in: world.frame(halls: 0...0), model: model)
            XCTAssertEqual(seen, Array(Self.filters.prefix(level + 1)), "\(level) 級")
        }
        XCTAssertEqual(Museum3DPlan.backstage(hall: 0, state: state).filter { $0.hasPrefix("filter/") }.count, 4)
    }

    /// 空地四種樣子：還不能蓋、能蓋沒蓋、蓋了（店從 1 級疊上去）。一塊空地只畫一種。
    func testLotFollowsTheState() throws {
        let model = try Museum3DTests.model()
        let world = Museum3DWorld(model)
        func seen(_ state: MuseumState) -> [String] {
            world.show(state, guest: .school, grows: false)
            return drawn(Self.lotNames, in: world.frame(halls: 0...4), model: model)
        }
        XCTAssertFalse(MuseumRules.lotsAreOpen(MuseumState()))
        XCTAssertEqual(seen(MuseumState()), ["lot/shut"], "還不能蓋：收著幾箱東西")
        XCTAssertTrue(world.lots.isEmpty, "還不能蓋就點不到")

        var state = charging()
        XCTAssertTrue(MuseumRules.lotsAreOpen(state))
        XCTAssertEqual(seen(state), ["lot/empty"])
        XCTAssertEqual(world.lots.map(\.kind), [nil])

        for kind in MuseumLotKind.allCases {
            for level in 1...3 {
                state.lots[0] = MuseumLot(kind: kind, level: level)
                XCTAssertEqual(seen(state), (1...level).map { "lot/\(kind.rawValue)/\($0)" }, "\(kind) \(level) 級")
                XCTAssertEqual(world.lots.map(\.kind), [kind])
            }
        }
    }

    /// 五館各看各的空地，還沒開的工地什麼都不擺。
    func testEachHallHasItsOwnLot() throws {
        let model = try Museum3DTests.model()
        let world = Museum3DWorld(model)
        var state = full()
        state.filterLevel = 2
        state.lots = [MuseumLot(kind: .gift), nil, MuseumLot(kind: .snack, level: 3), MuseumLot(kind: .lounge, level: 2), nil]
        world.show(state, guest: .school, grows: false)
        let wanted = [["lot/gift/1"], ["lot/empty"], ["lot/snack/1", "lot/snack/2", "lot/snack/3"],
                      ["lot/lounge/1", "lot/lounge/2"], ["lot/empty"]]
        for hall in 0..<5 {
            let frame = world.frame(halls: hall...hall)
            XCTAssertEqual(drawn(Self.lotNames, in: frame, model: model), wanted[hall], "第 \(hall) 館")
            XCTAssertEqual(drawn(Self.filters, in: frame, model: model), ["filter/0", "filter/1", "filter/2"])
            // 都擺在自己那一館。
            let mine = Set((wanted[hall] + Self.filters).flatMap { model.groups[$0]?.map(\.mesh) ?? [] })
            for item in frame.items where mine.contains(item.part.mesh) {
                XCTAssertEqual(corner(item).z, Museum3DPlan.z(ofHall: hall), accuracy: 1e-4)
            }
        }
        XCTAssertEqual(world.lots.map(\.hall), [0, 1, 2, 3, 4])

        var early = charging()
        early.lots = [MuseumLot(kind: .gift)]
        world.show(early, guest: .school, grows: false)
        let site = world.frame(halls: 1...1)
        XCTAssertTrue(drawn(Self.lotNames + Self.filters, in: site, model: model).isEmpty, "工地沒有後場")
    }

    /// 從鏡頭那邊往空地中間看，點到的是那一館的空地；往缸位看還是缸位。
    func testTapFindsTheLot() {
        var state = full()
        state.lots[2] = MuseumLot(kind: .snack)
        let spots = Museum3DPlan.spots(state), lots = Museum3DPlan.lots(state)
        XCTAssertEqual(lots.count, 5)
        let way = SIMD3<Float>(-1, -1.12, -1)
        for lot in lots {
            XCTAssertEqual(lot.h, lot.kind == nil ? Museum3DPlan.lotFence : Museum3DPlan.lotRoof)
            let aim = SIMD3<Float>(lot.x, lot.h, lot.z)
            XCTAssertEqual(Museum3DPlan.hitLot(from: aim - way * 40, toward: way, lots: lots), lot.hall)
            XCTAssertEqual(Museum3DPlan.tap(from: aim - way * 40, toward: way, spots: spots, lots: lots), .lot(lot.hall))
            XCTAssertNil(Museum3DPlan.hit(from: aim - way * 40, toward: way, spots: spots), "空地不算缸位")
            // 預設鏡頭保證看得到的那一塊：寬 16.4、高 12.5，中心在館的 x -0.65、高 0.9、z -0.1（MuseumCamera.home）。
            // 地上的點要 x - z ≤ 11.05（右邊）、x + z ≤ 11.88（下面，「今天」卡的上緣），整塊空地都要在裡面。
            let near = lot.z - Museum3DPlan.z(ofHall: lot.hall)
            XCTAssertLessThanOrEqual((lot.x + lot.w / 2) - (near - lot.d / 2), 11.05 + 1e-4, "右邊不被切")
            XCTAssertLessThan((lot.x + lot.w / 2) + (near + lot.d / 2), 11.88 - 0.3, "下面不被今天卡蓋住")
            // 不壓到客人走的那一圈（走到 x 6 就回頭），也不壓到缸。
            XCTAssertGreaterThan(lot.x - lot.w / 2, 6.5)
            XCTAssertLessThan(lot.x + lot.w / 2, Museum3DPlan.hallWidth / 2 + Museum3DPlan.staffWidth)
            for spot in spots {
                let apart = abs(spot.x - lot.x) > (spot.w + lot.w) / 2 || abs(spot.z - lot.z) > (spot.d + lot.d) / 2
                XCTAssertTrue(apart, "空地不疊到缸位")
            }
        }
        for (site, spot) in spots.enumerated() {
            let aim = SIMD3<Float>(spot.x, spot.h, spot.z)
            XCTAssertEqual(Museum3DPlan.tap(from: aim - way * 40, toward: way, spots: spots, lots: lots), .site(site))
        }
        XCTAssertNil(Museum3DPlan.tap(from: SIMD3(0, 0, 0) - way * 40, toward: way, spots: spots, lots: lots))
        XCTAssertNil(Museum3DPlan.hitLot(from: SIMD3(9.85, 0, -3) - way * 40, toward: way, lots: lots), "機房那一半")
        XCTAssertTrue(Museum3DPlan.lots(MuseumState()).isEmpty)
    }

    /// 館員只在過濾設備那一半來回，不走進空地；照樣排在人的最後。
    func testStaffKeepsOffTheLot() throws {
        let world = Museum3DWorld(try Museum3DTests.model())
        world.show(full(), guest: .school, grows: false)
        let edge = Museum3DPlan.lotMiddle.y - Museum3DPlan.lotSize.y / 2
        var reach: ClosedRange<Float> = 0...0
        for step in 0..<1500 {
            world.step(1 / 30, halls: 0...0)
            let staff = try XCTUnwrap(world.frame(halls: 0...0).items.last { $0.bones >= 0 })
            let at = corner(staff)
            XCTAssertEqual(at.x, 9.7, accuracy: 1e-4)
            XCTAssertLessThan(at.z, edge - 0.3, "不走進空地")
            XCTAssertGreaterThan(at.z, -Museum3DPlan.hallDepth / 2 + 1)
            reach = step == 0 ? at.z...at.z : min(reach.lowerBound, at.z)...max(reach.upperBound, at.z)
        }
        XCTAssertGreaterThan(reach.upperBound - reach.lowerBound, 2, "真的有來回走")
    }

    func testMatrices() {
        let turned = Museum3DMatrix.turn(y: .pi / 2) * SIMD4<Float>(1, 0, 0, 1)
        XCTAssertEqual(turned.z, -1, accuracy: 1e-5)
        let both = Museum3DMatrix.move(SIMD3(1, 2, 3)).then(.grow(SIMD3(2, 2, 2))) * SIMD4<Float>(1, 1, 1, 1)
        XCTAssertEqual(both, SIMD4(3, 4, 5, 1))
    }
}
