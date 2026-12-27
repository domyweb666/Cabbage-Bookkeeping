@testable import FinanceCore
import Foundation
import XCTest

/// 館變了的過場：東西不會跳位置，走完就是直接擺好的樣子。
final class Museum3DMotionTests: XCTestCase {
    /// 最大的一格，最容易看出有沒有跳。
    private let dt: Float = 0.05
    /// 魚一格最多動多少：往前游，加上轉身時貼著玻璃讓開的。
    private static let most: Float = 0.25

    private func tank(_ fish: [String], level: Int = 0, ship: Bool = false, decor: [String] = []) -> MuseumTank {
        var tank = MuseumTank(kind: .food, hall: 0, fish: fish)
        tank.level = level
        tank.hasShip = ship
        tank.decor = decor
        return tank
    }

    private func far(_ one: SIMD3<Float>, _ two: SIMD3<Float>) -> Float {
        let gap = one - two
        return (gap * gap).sum().squareRoot()
    }

    private func at(_ item: Museum3DItem) -> SIMD3<Float> { SIMD3(item.place.w.x, item.place.w.y, item.place.w.z) }

    /// 已經開著、有一缸的館。
    private func opened(_ tank: MuseumTank) throws -> (world: Museum3DWorld, state: MuseumState) {
        let world = Museum3DWorld(try Museum3DTests.model())
        var state = MuseumState()
        state.sites[0] = tank
        world.show(state, guest: .school, grows: true)
        return (world, state)
    }

    /// 跟直接擺好的一樣，沒有留下演到一半的。
    private func assertDone(_ made: Museum3DTank, _ tank: MuseumTank, site: Int, line: UInt = #line) {
        let fresh = Museum3DTank(tank, site: site, model: made.model)
        XCTAssertEqual(made.parts.map(\.place), fresh.parts.map(\.place), line: line)
        XCTAssertEqual(made.parts.map(\.part.mesh), fresh.parts.map(\.part.mesh), line: line)
        XCTAssertEqual(made.swimmers.map(\.id), tank.fish, line: line)
        XCTAssertTrue(made.leavers.isEmpty && made.ripples.isEmpty && made.lifts.isEmpty, line: line)
        XCTAssertTrue(made.swimmers.allSatisfy { !$0.isFalling && $0.grow == 1 }, line: line)
        XCTAssertEqual(made.offset, SIMD3(0, 0, 0), line: line)
        XCTAssertEqual(made.room, made.size, line: line)
        XCTAssertEqual(made.level, made.waterline, line: line)
        XCTAssertFalse(made.isPouring || made.isCut, line: line)
        XCTAssertTrue(made.parts.allSatisfy { $0.cut == nil }, line: line)
    }

    // MARK: 魚

    /// 新的魚從水面上落下來，一路沒有跳，最後自己游（爬的到底）。
    func testNewFishDropIn() throws {
        let model = try Museum3DTests.model()
        for id in ["D01", "V01", "S03", "F01", "D05"] {
            let made = Museum3DTank(tank(["D02"], level: 2), site: 0, model: model)
            let old = made.swimmers[0].at
            made.stock(["D02", id], moves: true)
            XCTAssertEqual(made.swimmers[0].at, old, id)
            XCTAssertGreaterThan(made.swimmers[1].at.y, made.waterline, id)
            XCTAssertEqual(made.seen(["D02", id]).map(\.index), [0, 1], id)
            for _ in 0..<200 {
                let before = made.swimmers.map(\.at)
                made.step(dt)
                for (one, two) in zip(before, made.swimmers.map(\.at)) { XCTAssertLessThan(far(one, two), 0.35, id) }
            }
            let fish = made.swimmers[1]
            XCTAssertFalse(fish.isFalling, id)
            XCTAssertEqual(fish.grow, 1, id)
            if fish.body.crawls {
                XCTAssertEqual(fish.at.y, Museum3DTank.ground, accuracy: 1e-4, id)
            } else {
                XCTAssertLessThanOrEqual(fish.at.y, made.ceiling(fish) + 0.001, id)
            }
        }
    }

    /// 拿走的往上游出去才不見，不算在 swimmers 裡。
    func testTakenFishSwimOut() throws {
        let made = Museum3DTank(tank(["D01", "F01", "D02"]), site: 0, model: try Museum3DTests.model())
        let old = made.swimmers.map(\.at)
        made.stock(["D02"], moves: true)
        XCTAssertEqual(made.swimmers.map(\.id), ["D02"])
        XCTAssertEqual(made.leavers.map(\.at), Array(old.prefix(2)))
        XCTAssertEqual(made.fishItems(at: .identity).count, 3)
        for _ in 0..<80 {
            let before = made.leavers
            made.step(dt)
            for fish in before {
                if let now = made.leavers.first(where: { $0.id == fish.id }) {
                    XCTAssertLessThan(far(fish.at, now.at), Self.most)
                } else {
                    XCTAssertGreaterThan(fish.at.y, made.waterline)
                    XCTAssertLessThan(fish.grow, 0.25)
                }
            }
        }
        XCTAssertTrue(made.leavers.isEmpty)
    }

    /// 還沒走掉又放回來，從現在的地方接下去。
    func testFishComesBackHalfway() throws {
        let made = Museum3DTank(tank(["D01", "D02"]), site: 0, model: try Museum3DTests.model())
        for wait in [6, 25] {
            made.stock(["D02"], moves: true)
            for _ in 0..<wait { made.step(dt) }
            guard let leaver = made.leavers.first else { continue }
            made.stock(["D01", "D02"], moves: true)
            XCTAssertTrue(made.leavers.isEmpty)
            XCTAssertEqual(made.swimmers[0].at, leaver.at)
            for _ in 0..<100 {
                let before = made.swimmers[0].at
                made.step(dt)
                XCTAssertLessThan(far(before, made.swimmers[0].at), Self.most)
            }
            XCTAssertEqual(made.swimmers[0].grow, 1)
        }
    }

    /// 沒說要演的（看魚頁停住時）直接是結果。
    func testStockWithoutMoves() throws {
        let made = Museum3DTank(tank(["D01"]), site: 0, model: try Museum3DTests.model())
        made.stock(["D02"])
        assertDone(made, tank(["D02"]), site: 0)
        XCTAssertLessThan(made.swimmers[0].at.y, made.waterline)
    }

    /// 點到的那條轉過來，一下子就回去自己游。編號照存檔，認不得的魚也算一個。
    func testGreet() throws {
        let made = Museum3DTank(tank(["還沒有的魚", "D01", "D02"]), site: 0, model: try Museum3DTests.model())
        let point = SIMD3<Float>(0, 0.8, 6)
        made.greet(0, toward: point)
        made.greet(9, toward: point)
        XCTAssertTrue(made.swimmers.allSatisfy { $0.greets == 0 })
        made.greet(1, toward: point)
        XCTAssertGreaterThan(made.swimmers[0].greets, 0)
        XCTAssertEqual(made.swimmers[1].greets, 0)
        for _ in 0..<28 {
            let before = made.swimmers[0]
            made.step(dt)
            XCTAssertLessThan(far(before.at, made.swimmers[0].at), Self.most)
            XCTAssertLessThan(abs(made.swimmers[0].angle - before.angle), 0.2)
        }
        let fish = made.swimmers[0]
        let want = atan2(fish.at.z - point.z, point.x - fish.at.x)
        XCTAssertEqual(museum3DTurn(from: fish.angle, to: want), 0, accuracy: 0.3)
        for _ in 0..<4 { made.step(dt) }
        XCTAssertEqual(made.swimmers[0].greets, 0)
    }

    // MARK: 缸

    /// 加造景：同一缸，魚不動，只有新的那件從水面下來。
    func testNewDecorDropsIn() throws {
        var (world, state) = try opened(tank(["D01", "D02"], level: 2, decor: ["G08"]))
        let made = try XCTUnwrap(world.tanks[0])
        let fish = made.swimmers.map(\.at), parts = made.parts
        state.sites[0]?.decor.append("G06")
        world.show(state, guest: .school, grows: true)
        XCTAssertTrue(world.tanks[0] === made)
        XCTAssertEqual(made.swimmers.map(\.at), fish)
        XCTAssertEqual(made.parts.prefix(parts.count).map(\.place), parts.map(\.place))
        XCTAssertEqual(made.fill, 1, "只加造景不會重新注水")
        var height = Float.infinity
        for _ in 0..<30 {
            let prop = try XCTUnwrap(made.props.last)
            let now = prop.anchor.y + prop.pose.shift.y
            XCTAssertLessThanOrEqual(now, height)
            XCTAssertTrue(height == .infinity || height - now < 0.2)
            height = now
            world.step(dt, halls: 0...0)
        }
        let wanted = try XCTUnwrap(state.sites[0])
        assertDone(made, wanted, site: 0)
    }

    /// 拿掉前面的造景：那件收上去，後面的遞補過來，途中沒有跳。
    func testTakenDecorLiftsOut() throws {
        var (world, state) = try opened(tank(["D01"], level: 2, ship: true, decor: ["G08", "G06"]))
        let made = try XCTUnwrap(world.tanks[0])
        let places = made.props.map { $0.anchor + $0.pose.shift }
        state.sites[0]?.decor = ["G06"]
        world.show(state, guest: .school, grows: true)
        XCTAssertEqual(made.lifts.map(\.id), ["G08"])
        XCTAssertEqual(made.props.map(\.id), ["ship", "G06"])
        XCTAssertLessThan(far(made.props[1].anchor + made.props[1].pose.shift, places[2]), 1e-4)
        for _ in 0..<4 { world.step(dt, halls: 0...0) }
        // 收到一半又放回來。
        let lifted = try XCTUnwrap(made.lifts.first)
        state.sites[0]?.decor = ["G08", "G06"]
        world.show(state, guest: .school, grows: true)
        XCTAssertTrue(made.lifts.isEmpty)
        XCTAssertLessThan(far(made.props[1].anchor + made.props[1].pose.shift, lifted.anchor + lifted.pose.shift), 1e-4)
        XCTAssertEqual(made.props[1].pose.grow, lifted.pose.grow, accuracy: 1e-4)
        for _ in 0..<20 { world.step(dt, halls: 0...0) }
        let wanted = try XCTUnwrap(state.sites[0])
        assertDone(made, wanted, site: 0)
    }

    /// 升級：從舊尺寸變大，不從地面長，魚留著而且一直在玻璃裡。
    func testUpgradeKeepsTheFish() throws {
        var (world, state) = try opened(tank(["D01", "D02", "F01"], ship: true))
        let made = try XCTUnwrap(world.tanks[0])
        let fish = made.swimmers.map(\.at), old = made.size
        state.sites[0]?.level = 1
        world.show(state, guest: .school, grows: true)
        XCTAssertTrue(world.tanks[0] === made)
        XCTAssertEqual(made.swimmers.map(\.at), fish)
        XCTAssertLessThan(far(made.room, old), 1e-3)
        XCTAssertEqual(made.offset, SIMD3(0, 0, 0))
        XCTAssertEqual(made.level, old.y - 0.07, accuracy: 1e-3, "水從原來的高度開始退")
        XCTAssertEqual(world.spots[0].w, made.size.x, "點擊馬上用新的大小")
        // 變大以後還要補水，比原來的 0.48 秒久。
        for _ in 0..<40 {
            let before = made.swimmers.map(\.at), room = made.room
            world.step(dt, halls: 0...0)
            XCTAssertGreaterThanOrEqual(made.room.x, room.x)
            for (one, two) in zip(before, made.swimmers) {
                XCTAssertLessThan(far(one, two.at), Self.most)
                XCTAssertLessThan(abs(two.at.x), made.room.x / 2)
                XCTAssertLessThan(two.at.y, made.room.y)
            }
        }
        let wanted = try XCTUnwrap(state.sites[0])
        assertDone(made, wanted, site: 0)
    }

    /// 兩缸對調：各自從原來的地方過去，魚跟著走，前後排也一樣。
    func testSwappedTanksTravel() throws {
        var (world, state) = try opened(tank(["D01", "D02"]))
        state.sites[4] = tank(["V01"], level: 1)
        world.show(state, guest: .school, grows: false)
        let first = try XCTUnwrap(world.tanks[0]), second = try XCTUnwrap(world.tanks[4])
        let spots = world.spots, fish = first.swimmers.map(\.at)
        XCTAssertTrue(MuseumRules.move(from: 0, to: 4, state: &state))
        world.show(state, guest: .school, grows: true)
        XCTAssertTrue(world.tanks[4] === first)
        XCTAssertTrue(world.tanks[0] === second)
        XCTAssertEqual(first.swimmers.map(\.at), fish)
        XCTAssertEqual(first.fill, 1)
        func place(_ site: Int) -> SIMD3<Float> {
            let offset = world.tanks[site]?.offset ?? SIMD3(0, 0, 0)
            return SIMD3(world.spots[site].x, 0, world.spots[site].z) + offset
        }
        XCTAssertLessThan(far(place(4), SIMD3(spots[0].x, 0, spots[0].z)), 1e-3)
        XCTAssertLessThan(far(place(0), SIMD3(spots[4].x, 0, spots[4].z)), 1e-3)
        for index in 0..<40 {
            let before = [place(0), place(4)]
            // 走到一半又換回去再換過來，也要接得順。
            if index == 12 || index == 18 {
                XCTAssertTrue(MuseumRules.move(from: 0, to: 4, state: &state))
                world.show(state, guest: .school, grows: true)
                XCTAssertLessThan(far(before[0], place(4)), 1e-3)
                XCTAssertLessThan(far(before[1], place(0)), 1e-3)
                continue
            }
            world.step(dt, halls: 0...0)
            XCTAssertLessThan(far(before[0], place(0)), 1.2)
            XCTAssertLessThan(far(before[1], place(4)), 1.2)
        }
        for _ in 0..<40 { world.step(dt, halls: 0...0) }
        let wanted = try XCTUnwrap(state.sites[4])
        assertDone(first, wanted, site: 4)
    }

    /// 認得出誰是誰。
    func testSources() {
        let one = tank(["D01"]), two = tank(["D02"])
        var grown = one
        grown.level = 1
        let other = MuseumTank(kind: .ride, hall: 0, fish: ["D01"])
        func from(_ new: [MuseumTank?], _ old: [MuseumTank?]) -> [Int?] { Museum3DWorld.sources(of: new, from: old) }
        XCTAssertEqual(from([one, two], [one, two]), [0, 1])
        XCTAssertEqual(from([two, one], [one, two]), [1, 0])
        XCTAssertEqual(from([nil, one], [one, nil]), [nil, 0])
        XCTAssertEqual(from([grown, two], [one, nil]), [0, nil])
        XCTAssertEqual(from([other], [one]), [nil], "不同種就是別的缸")
        XCTAssertEqual(from([one], [grown]), [nil], "缸不會變小")
    }

    /// 停住的時候什麼都不演；演到一半停住，直接到結果。
    func testSettleIsTheResult() throws {
        for grows in [false, true] {
            var (world, state) = try opened(tank(["D01", "D02", "F01"], ship: true))
            state.sites[0] = tank(["D02", "V01", "D05"], level: 1, decor: ["G08", "G06"])
            state.sites[1] = tank(["D03"])
            world.show(state, guest: .date, grows: grows)
            if grows {
                for _ in 0..<5 { world.step(dt, halls: 0...0) }
                world.settle()
            }
            for site in 0...1 {
                let made = try XCTUnwrap(world.tanks[site]), wanted = try XCTUnwrap(state.sites[site])
                assertDone(made, wanted, site: site)
                for fish in made.swimmers { XCTAssertLessThan(fish.at.y, made.waterline, fish.id) }
            }
            let total = MuseumIncome.popularities(state).reduce(0, +)
            let people = world.frame(halls: 0...0).items.filter { $0.bones >= 0 }
            XCTAssertEqual(people.count, Museum3DCrowd.size(total) + 1, "加一個館員")
            XCTAssertTrue(people.allSatisfy { abs($0.place.most - 1) < 1e-4 })
        }
    }

    // MARK: 注水

    private func assertUnderWater(_ made: Museum3DTank, _ note: String = "", line: UInt = #line) {
        for fish in made.swimmers where fish.wait <= 0 && !fish.isFalling {
            XCTAssertLessThan(fish.at.y + fish.ext.w, made.level, "\(fish.id) \(note)", line: line)
        }
    }

    /// 三個方向放大的倍數一樣，沒有壓扁。
    private func assertEven(_ now: Museum3DItem, _ still: Museum3DItem, line: UInt = #line) {
        func long(_ v: SIMD4<Float>) -> Float { (v.x * v.x + v.y * v.y + v.z * v.z).squareRoot() }
        let x = long(now.place.x) / long(still.place.x)
        XCTAssertEqual(long(now.place.y) / long(still.place.y), x, accuracy: 1e-3, line: line)
        XCTAssertEqual(long(now.place.z) / long(still.place.z), x, accuracy: 1e-3, line: line)
    }

    private func isScenery(_ item: Museum3DItem) -> Bool { item.part.kind == .lit && item.part.role != .trim }

    /// 修缸：壞掉的缸在原地亮回來，水一路加到滿，造景跟著露出來，魚在滿了以後才進來。
    func testNewTankFillsUp() throws {
        var (world, state) = try opened(tank(["D01"]))
        let wanted = tank(["D01", "D02", "F01"], decor: ["G08"])
        state.sites[1] = wanted
        world.show(state, guest: .school, grows: true)
        let made = try XCTUnwrap(world.tanks[1])
        let still = Museum3DTank(wanted, site: 1, model: made.model)
        XCTAssertEqual(made.fill, 0)
        XCTAssertEqual(made.offset, SIMD3(0, 0, 0), "在原地修，不從上面放下來")
        XCTAssertEqual(made.worn, 1)
        XCTAssertTrue(made.fishItems(at: .identity).isEmpty)
        XCTAssertFalse(made.parts.contains { $0.part.kind == .water })
        XCTAssertEqual(
            made.lookItems().dropLast(made.fishItems(at: .identity).count).map(\.place),
            still.lookItems().dropLast(3).map(\.place), "看魚頁永遠是滿的"
        )
        // 爬的要慢慢沉到底，所以走久一點。
        for _ in 0..<160 {
            let level = made.level, worn = made.worn, cut = made.cut
            world.step(dt, halls: 0...0)
            XCTAssertGreaterThanOrEqual(made.level, level)
            XCTAssertLessThan(made.level - level, 0.2)
            XCTAssertLessThanOrEqual(made.worn, worn)
            XCTAssertLessThanOrEqual(made.level, made.waterline)
            if let cut, let now = made.cut { XCTAssertGreaterThanOrEqual(now, cut) }
            let isIn = made.swimmers.contains { $0.wait <= 0 && $0.at.y <= made.level }
            if isIn { XCTAssertGreaterThan(made.fill, 0.95, "水快滿了魚才進來") }
            assertUnderWater(made)
            let scenery = made.parts.filter(isScenery), rest = still.parts.filter(isScenery)
            XCTAssertEqual(scenery.map(\.place), rest.map(\.place), "造景不縮放，只是還沒露出來")
            for item in world.frame(halls: 0...0).items {
                let sum: Float = (item.place.x + item.place.y + item.place.z + item.place.w).sum()
                XCTAssertTrue(sum.isFinite)
            }
        }
        XCTAssertEqual(made.worn, 0)
        XCTAssertTrue(made.parts.allSatisfy { $0.worn == 0 })
        assertDone(made, wanted, site: 1)
    }

    /// 魚一條一條跳，整條一起變大。
    func testFishJumpInOneByOne() throws {
        let made = Museum3DTank(tank(["D01", "D02", "D08"]), site: 0, model: try Museum3DTests.model())
        made.build()
        var seen = 0
        for _ in 0..<60 {
            made.step(dt)
            let now = made.swimmers.filter { $0.wait <= 0 }.count
            XCTAssertTrue(now >= seen && now - seen <= 1)
            seen = now
            for (item, fish) in zip(made.fishItems(at: .identity), made.swimmers) where fish.grow > 0 {
                assertEven(item, Museum3DItem(item.part, at: .identity))
            }
        }
        XCTAssertEqual(seen, 3)
    }

    /// 升級：水先退一點再補滿，魚都在水裡；一半又升級也接得順。
    func testUpgradePoursAgain() throws {
        for ids: [String] in [["D01", "D02", "F01"], ["V03", "D05"], ["D08", "V01"], []] {
            var (world, state) = try opened(tank(ids))
            let made = try XCTUnwrap(world.tanks[0])
            state.sites[0]?.level = 1
            world.show(state, guest: .school, grows: true)
            var least: Float = 1
            for index in 0..<80 {
                if index == 13 {
                    let level = made.level
                    state.sites[0]?.level = 2
                    state.sites[0]?.fish.append("D03")
                    world.show(state, guest: .school, grows: true)
                    XCTAssertEqual(made.level, level, accuracy: 0.03)
                    XCTAssertEqual(made.swimmers.last?.id, "D03")
                }
                let level = made.level
                world.step(dt, halls: 0...0)
                least = min(least, made.fill)
                XCTAssertTrue(made.level.isFinite)
                XCTAssertLessThan(abs(made.level - level), 0.25)
                assertUnderWater(made, "\(index)")
                let fresh = Museum3DTank(tank([], level: made.shape.level), site: 0, model: made.model)
                let pairs = zip(made.parts.filter(isScenery), fresh.parts.filter(isScenery))
                for (one, two) in pairs { assertEven(one, two) }
            }
            // 有大魚的時候可能退不了那麼多，空缸一定退到底。
            if ids.isEmpty { XCTAssertLessThan(least, 0.55, "水有先退") }
            let wanted = try XCTUnwrap(state.sites[0])
            assertDone(made, wanted, site: 0)
        }
    }

    /// 注水到一半又擺造景、放魚、拿走魚、搬缸，都接得順，最後是一樣的結果。
    func testChangesWhilePouring() throws {
        for wait in [2, 8, 18, 26] {
            var (world, state) = try opened(tank(["D01"]))
            state.sites[1] = tank(["D01", "D02"])
            world.show(state, guest: .school, grows: true)
            let made = try XCTUnwrap(world.tanks[1])
            for _ in 0..<wait { world.step(dt, halls: 0...0) }
            let level = made.level
            state.sites[1]?.fish = ["D02", "D03"]
            state.sites[1]?.decor = ["G08"]
            world.show(state, guest: .school, grows: true)
            XCTAssertEqual(made.level, level)
            let spot = world.spots[1], at = SIMD3<Float>(spot.x, 0, spot.z) + made.offset
            XCTAssertTrue(MuseumRules.move(from: 1, to: 4, state: &state))
            world.show(state, guest: .school, grows: true)
            XCTAssertTrue(world.tanks[4] === made)
            let now = SIMD3<Float>(world.spots[4].x, 0, world.spots[4].z) + made.offset
            XCTAssertLessThan(far(at, now), 1e-3)
            for _ in 0..<90 {
                world.step(dt, halls: 0...0)
                assertUnderWater(made, "\(wait)")
            }
            let wanted = try XCTUnwrap(state.sites[4])
            assertDone(made, wanted, site: 4)
        }
    }

    // MARK: 客人

    /// 注水時靠近的停下來看，看完都會繼續走；一直蓋也不會永遠站著。
    func testGuestsWatchThenWalkOn() throws {
        var crowd = Museum3DCrowd(hall: 0, kind: .school)
        crowd.gather(.school, count: 13, model: try Museum3DTests.model(), moves: false)
        let empty = [Bool](repeating: false, count: 6)
        crowd.watch(1)
        var most = 0
        var before = people(crowd)
        for _ in 0..<100 {
            crowd.step(dt, hasFish: empty, star: nil)
            most = max(most, crowd.watchers)
            let now = people(crowd)
            for (one, two) in zip(before, now) { XCTAssertLessThan(far(at(one), at(two)), 0.3) }
            before = now
        }
        XCTAssertGreaterThan(most, 0)
        XCTAssertLessThan(most, 13, "遠的照走")
        XCTAssertEqual(crowd.watchers, 0)

        // 每一格都又蓋一缸：每個人二十秒內都有往前走。
        let start = people(crowd)
        var gone = [Bool](repeating: false, count: 13)
        for _ in 0..<400 {
            crowd.watch(1)
            crowd.watch(4)
            crowd.step(dt, hasFish: empty, star: nil)
            for (index, item) in people(crowd).prefix(13).enumerated() where far(at(item), at(start[index])) > 1.5 {
                gone[index] = true
            }
        }
        XCTAssertTrue(gone.allSatisfy { $0 })
    }

    /// 停住時沒有人還卡在看注水。
    func testSettleStopsWatching() throws {
        var crowd = Museum3DCrowd(hall: 0, kind: .date)
        crowd.gather(.date, count: 12, model: try Museum3DTests.model(), moves: false)
        crowd.watch(1)
        for _ in 0..<20 { crowd.step(dt, hasFish: [Bool](repeating: false, count: 6), star: nil) }
        crowd.settle()
        XCTAssertEqual(crowd.watchers, 0)
    }

    private func people(_ crowd: Museum3DCrowd) -> [Museum3DItem] {
        var bones: [Museum3DMatrix] = []
        let made = crowd.items(bones: &bones)
        XCTAssertEqual(bones.count, made.count * Museum3DCrowd.bones)
        return made
    }

    /// 一直走好幾圈，每一格都接著上一格。
    func testGuestsLoopWithoutJumping() throws {
        var crowd = Museum3DCrowd(hall: 0, kind: .school)
        crowd.gather(.school, count: 6, model: try Museum3DTests.model(), moves: false)
        let empty = [Bool](repeating: false, count: 6)
        var before = people(crowd)
        for _ in 0..<2400 {
            crowd.step(dt, hasFish: empty, star: nil)
            let now = people(crowd)
            XCTAssertEqual(now.count, before.count)
            for (one, two) in zip(before, now) { XCTAssertLessThan(far(at(one), at(two)), 0.3) }
            before = now
        }
    }

    /// 變多、變少、換一種客人：只在門口出現和不見，其他人都接著走。
    func testGuestsComeAndGoAtTheDoor() throws {
        let model = try Museum3DTests.model()
        var crowd = Museum3DCrowd(hall: 0, kind: .school)
        crowd.gather(.school, count: 5, model: model, moves: false)
        let hasFish = [true, false, true, false, true, false]
        let plan: [(guest: MuseumGuest, count: Int)] = [
            (guest: .school, count: 9), (guest: .school, count: 3), (guest: .school, count: 6),
            (guest: .date, count: 6), (guest: .photo, count: 4), (guest: .photo, count: 0),
        ]
        for step in plan {
            // 有的等走完，有的走到一半就換。
            for wait in [30, 700] {
                let still = people(crowd)
                crowd.gather(step.guest, count: step.count, model: model, moves: true)
                XCTAssertEqual(crowd.count, step.count)
                var before = people(crowd)
                XCTAssertEqual(before.count, still.count, "當下沒有人出現或不見")
                for _ in 0..<wait {
                    crowd.step(dt, hasFish: hasFish, star: 0)
                    let now = people(crowd)
                    for item in now where !before.contains(where: { isNext($0, item) }) {
                        XCTAssertLessThan(at(item).x, -8.3, "只能從門口出現")
                        XCTAssertLessThan(item.place.most, 0.25)
                    }
                    for item in before where !now.contains(where: { isNext(item, $0) }) {
                        XCTAssertLessThan(at(item).x, -8.3, "只能在門口不見")
                        XCTAssertLessThan(item.place.most, 0.25)
                    }
                    before = now
                }
            }
            XCTAssertEqual(people(crowd).count, step.count + 1, "加一個館員")
        }
    }

    private func isNext(_ one: Museum3DItem, _ two: Museum3DItem) -> Bool {
        one.part.mesh == two.part.mesh && far(at(one), at(two)) < 0.3
    }
}
