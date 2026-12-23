@testable import FinanceCore
import XCTest

// 主畫面 3D 魚缸不碰畫面的部分：模型檔、轉盤、彈簧、水位。
// 格式和規則在 docs/3D魚缸-程式介面-2026-12-23.md。

// MARK: - 假的模型檔

private let oneCube: [[UInt8]] = (0..<6).map { [2, 3, 4, $0, 0, 0] }

/// 最後一面換掉。
private func cube(last: [UInt8]) -> [[UInt8]] {
    var faces = oneCube
    faces[5] = last
    return faces
}

private func modelJSON(first: Int = 0, count: Int = 6, size: String = "0.5", mid: String = "[2,3,4]") -> String {
    "{\"first\":\(first),\"count\":\(count),\"size\":\(size),\"mid\":\(mid),\"pal\":[\"ff8000\"]}"
}

private func packData(_ json: String, faces: [[UInt8]], magic: String = "BTK1") -> Data {
    let text = Array(json.utf8)
    let length = UInt32(text.count)
    var bytes = Array(magic.utf8)
    for shift in [0, 8, 16, 24] as [UInt32] {
        bytes.append(UInt8((length >> shift) & 0xFF))
    }
    bytes += text
    for face in faces { bytes += face }
    return Data(bytes)
}

private func cubeData(_ model: String = modelJSON(), faces: [[UInt8]] = oneCube, weeds: String? = nil) -> Data {
    let tail = weeds.map { ",\"weeds\":\($0)" } ?? ""
    return packData("{\"models\":{\"weed-0\":\(model)}\(tail)}", faces: faces)
}

private func cross(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> SIMD3<Float> {
    SIMD3<Float>(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
}

private func dot(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> Float {
    (a * b).sum()
}

/// 每個三角形從外面看都要是逆時針。
private func assertFacesOutward(_ mesh: Tank3DMesh, file: StaticString = #filePath, line: UInt = #line) {
    var wrong = 0
    for start in stride(from: 0, to: mesh.indices.count, by: 3) {
        let a = mesh.vertices[Int(mesh.indices[start])]
        let b = mesh.vertices[Int(mesh.indices[start + 1])]
        let c = mesh.vertices[Int(mesh.indices[start + 2])]
        if dot(cross(b.position - a.position, c.position - a.position), a.normal) <= 0 { wrong += 1 }
    }
    XCTAssertEqual(wrong, 0, "有三角形繞反了", file: file, line: line)
}

// MARK: - 模型檔

final class Tank3DPackTests: XCTestCase {
    func testReadsModelsAndWeeds() throws {
        let pack = try XCTUnwrap(Tank3DPack(data: cubeData(weeds: "{\"food\":[[0,1.5,0.75,-2]]}")))
        let model = try XCTUnwrap(pack.models["weed-0"])
        XCTAssertEqual(model.faces, 0..<6)
        XCTAssertEqual(model.size, 0.5)
        XCTAssertEqual(model.mid, SIMD3<Float>(2, 3, 4))
        XCTAssertEqual(model.palette.count, 1)
        XCTAssertEqual(model.palette[0].y, 128.0 / 255, accuracy: 0.0001)
        let weed = try XCTUnwrap(pack.weeds["food"]?.first)
        XCTAssertEqual(weed.model, "weed-0")
        XCTAssertEqual(weed.position, SIMD3<Float>(1.5, 0.75, -2))
    }

    /// 切下來的 Data 開頭不是 0，也要讀得到。
    func testReadsASliceOfData() {
        let padded = Data([9, 9, 9]) + cubeData()
        XCTAssertNotNil(Tank3DPack(data: padded.dropFirst(3)))
    }

    func testCubeMesh() throws {
        let mesh = try XCTUnwrap(Tank3DPack(data: cubeData())?.mesh("weed-0"))
        XCTAssertEqual(mesh.vertices.count, 24)
        XCTAssertEqual(mesh.indices.count, 36)
        XCTAssertTrue(mesh.indices.allSatisfy { $0 < 24 })
        // mid 剛好是那一格，所以是原點上邊長 0.5 的方塊
        for vertex in mesh.vertices {
            for axis in 0..<3 {
                XCTAssertEqual(abs(vertex.position[axis]), 0.25, accuracy: 0.0001)
            }
            XCTAssertEqual(dot(vertex.position, vertex.normal), 0.25, accuracy: 0.0001)
        }
        assertFacesOutward(mesh)
        XCTAssertEqual(MemoryLayout<Tank3DVertex>.stride, 48)
    }

    /// 四個角的壓暗照順序放，對角線換邊切也不能繞反。
    func testCornerShade() throws {
        // 第 0、2 角壓到 3，對角線會換一邊
        let packed: UInt8 = 3 | 3 << 4
        let faces: [[UInt8]] = (0..<6).map { [2, 3, 4, $0, packed, 0] }
        let mesh = try XCTUnwrap(Tank3DPack(data: cubeData(faces: faces))?.mesh("weed-0"))
        assertFacesOutward(mesh)
        for face in 0..<6 {
            let red = (0..<4).map { mesh.vertices[face * 4 + $0].color.x }
            XCTAssertEqual(red[0] / red[1], 0.61, accuracy: 0.001)
            XCTAssertEqual(red[2], red[0], accuracy: 0.0001)
            XCTAssertEqual(red[3], red[1], accuracy: 0.0001)
            XCTAssertEqual(red[1], 1, accuracy: 0.0501, "一格的深淺最多差 5%")
        }
        XCTAssertEqual(Array(mesh.indices[0..<6]), [1, 2, 3, 1, 3, 0])
    }

    func testUnknownNameHasNoMesh() throws {
        XCTAssertNil(try XCTUnwrap(Tank3DPack(data: cubeData())).mesh("fish-1"))
    }

    func testBadFilesAreRefused() {
        let good = cubeData()
        XCTAssertNotNil(Tank3DPack(data: good))
        XCTAssertNil(Tank3DPack(data: Data()))
        XCTAssertNil(Tank3DPack(data: good.prefix(6)), "連長度都沒有")
        XCTAssertNil(Tank3DPack(data: good.prefix(30)), "JSON 斷在中間")
        XCTAssertNil(Tank3DPack(data: good.dropLast()), "最後一面不完整")
        XCTAssertNil(Tank3DPack(data: good.dropLast(6)), "少一面")
        XCTAssertNil(Tank3DPack(data: packData("{\"models\":{}}", faces: [], magic: "BTK2")))
        XCTAssertNil(Tank3DPack(data: packData("[]", faces: [])))
        XCTAssertNil(Tank3DPack(data: Data(Array("BTK1".utf8) + [255, 255, 255, 255, 0, 0])), "長度亂寫")
    }

    func testBadModelsAreRefused() {
        let huge = Int.max
        XCTAssertNil(Tank3DPack(data: cubeData(modelJSON(first: 1))), "超出檔案")
        XCTAssertNil(Tank3DPack(data: cubeData(modelJSON(first: -1))))
        XCTAssertNil(Tank3DPack(data: cubeData(modelJSON(count: -1))))
        XCTAssertNil(Tank3DPack(data: cubeData(modelJSON(first: 1, count: huge))), "加起來會溢位")
        XCTAssertNil(Tank3DPack(data: cubeData(modelJSON(size: "0"))))
        XCTAssertNil(Tank3DPack(data: cubeData(modelJSON(mid: "[1,2]"))))
        XCTAssertNil(Tank3DPack(data: cubeData(faces: cube(last: [0, 0, 0, 6, 0, 0]))), "沒有第七個方向")
        XCTAssertNil(Tank3DPack(data: cubeData(faces: cube(last: [0, 0, 0, 5, 0, 1]))), "沒有這個顏色")
        XCTAssertNil(Tank3DPack(data: cubeData(weeds: "{\"food\":[[3,0,0,0]]}")), "沒有這種水草")
        XCTAssertNil(Tank3DPack(data: cubeData(weeds: "{\"food\":[[0,0,0]]}")))
    }
}

// MARK: - 真的那一份

final class Tank3DFileTests: XCTestCase {
    private static let scenes = [
        "food", "move", "shop", "home", "play", "body", "learn", "people", "money", "month",
    ]

    private func realPack() throws -> Tank3DPack {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { root.deleteLastPathComponent() }
        let url = root.appendingPathComponent("AIFinance/Resources/Tank3D.bin")
        guard let data = try? Data(contentsOf: url) else { throw XCTSkip("找不到 \(url.path)") }
        XCTAssertLessThan(data.count, 2_000_000)
        return try XCTUnwrap(Tank3DPack(data: data), "Tank3D.bin 讀不起來")
    }

    func testEveryExpenseCategoryHasAFish() throws {
        let pack = try realPack()
        XCTAssertNotNil(pack.models["fish-0"])
        let numbers = Categories.of(.expense).compactMap(\.number)
        XCTAssertFalse(numbers.isEmpty)
        for number in numbers {
            XCTAssertNotNil(pack.models["fish-\(number)"], "分類 \(number) 沒有魚")
        }
    }

    func testEverySceneIsInsideTheTank() throws {
        let pack = try realPack()
        for scene in Self.scenes {
            let mesh = try XCTUnwrap(pack.mesh("scene-\(scene)"), scene)
            var low = SIMD3<Float>(repeating: 99), high = SIMD3<Float>(repeating: -99)
            for vertex in mesh.vertices {
                low = pointwiseMin(low, vertex.position)
                high = pointwiseMax(high, vertex.position)
            }
            XCTAssertGreaterThan(low.x, -5.5, scene)
            XCTAssertLessThan(high.x, 5.5, scene)
            XCTAssertGreaterThan(low.z, -3.9, scene)
            XCTAssertLessThan(high.z, 3.9, scene)
            XCTAssertEqual(low.y, 0, accuracy: 0.001, scene)
            XCTAssertLessThan(high.y, 8, scene)
            XCTAssertFalse((pack.weeds[scene] ?? []).isEmpty, "\(scene) 沒有水草")
        }
    }

    func testRealMeshesFaceOutward() throws {
        let pack = try realPack()
        for name in ["scene-money", "weed-0", "fish-1"] {
            let mesh = try XCTUnwrap(pack.mesh(name), name)
            XCTAssertFalse(mesh.indices.isEmpty)
            assertFacesOutward(mesh)
        }
    }
}

// MARK: - 轉盤

final class TankRingTests: XCTestCase {
    private func settled(_ ring: TankRing) -> TankRing {
        var ring = ring
        for _ in 0..<180 { ring.step(1.0 / 60) }
        XCTAssertTrue(ring.isSettled)
        return ring
    }

    func testStartsAtTheFirst() {
        let ring = TankRing(count: 4)
        XCTAssertEqual(ring.target, 0)
        XCTAssertEqual(ring.position, 0)
        XCTAssertTrue(ring.isSettled)
        XCTAssertEqual(ring.angle(of: 0), 0)
        XCTAssertEqual(ring.angle(of: 1), Double.pi / 2, accuracy: 0.0001)
        XCTAssertEqual(ring.angle(of: 3), -Double.pi / 2, accuracy: 0.0001)
        XCTAssertEqual(abs(ring.angle(of: 2)), Double.pi, accuracy: 0.0001)
    }

    func testDragPastHalfMovesOn() {
        var ring = TankRing(count: 4)
        ring.drag(by: 0.3)
        ring.drag(by: 0.3)
        XCTAssertEqual(ring.position, 0.6, accuracy: 0.0001)
        XCTAssertFalse(ring.isSettled)
        ring.step(1)
        XCTAssertEqual(ring.position, 0.6, accuracy: 0.0001, "手還按著就不會自己動")
        ring.release(velocity: 0)
        XCTAssertEqual(ring.target, 1)
        XCTAssertEqual(settled(ring).position, 1)
    }

    func testSmallDragComesBackButAFlickMovesOn() {
        var slow = TankRing(count: 4)
        slow.drag(by: 0.2)
        var fast = slow
        slow.release(velocity: 0)
        XCTAssertEqual(slow.target, 0)
        XCTAssertEqual(settled(slow).position, 0)
        fast.release(velocity: 5)
        XCTAssertEqual(fast.target, 1)
    }

    func testMovesAtMostOneTankAtATime() {
        var ring = TankRing(count: 6)
        ring.drag(by: 2.7)
        ring.release(velocity: 80)
        XCTAssertEqual(ring.target, 1)
        ring = settled(ring)
        ring.drag(by: -0.4)
        ring.release(velocity: -80)
        XCTAssertEqual(ring.target, 0)
    }

    func testFourTanksGoAround() {
        var ring = TankRing(count: 4)
        ring.drag(by: -0.7)
        ring.release(velocity: 0)
        XCTAssertEqual(ring.target, 3)
        ring = settled(ring)
        XCTAssertEqual(ring.position, 3, "停好就折回來")
        XCTAssertEqual(ring.angle(of: 0), Double.pi / 2, accuracy: 0.0001, "第一缸接在最後一缸右邊")
        ring.drag(by: 1)
        ring.release(velocity: 0)
        XCTAssertEqual(ring.target, 0)
        XCTAssertEqual(ring.position, 0)
        XCTAssertTrue(ring.isSettled)
    }

    func testThreeTanksStopAtBothEnds() {
        var ring = TankRing(count: 3)
        ring.drag(by: -5)
        XCTAssertLessThan(ring.position, 0)
        XCTAssertGreaterThan(ring.position, -0.5, "拖過頭有阻力")
        ring.release(velocity: -20)
        XCTAssertEqual(ring.target, 0)
        XCTAssertEqual(settled(ring).position, 0)

        ring.go(to: 2)
        ring = settled(ring)
        XCTAssertEqual(ring.angle(of: 0), -Double.pi, accuracy: 0.0001)
        ring.drag(by: 5)
        XCTAssertGreaterThan(ring.position, 2)
        XCTAssertLessThan(ring.position, 2.5)
        ring.release(velocity: 20)
        XCTAssertEqual(ring.target, 2)
        XCTAssertEqual(settled(ring).position, 2)
    }

    /// 彈回到一半又抓住，畫面不能跳。
    func testGrabbingMidwayDoesNotJump() {
        var ring = TankRing(count: 1)
        ring.drag(by: 1)
        ring.release(velocity: 0)
        ring.step(1.0 / 60)
        let before = ring.position
        XCTAssertGreaterThan(before, 0)
        ring.drag(by: 0)
        XCTAssertEqual(ring.position, before, accuracy: 0.0001)
    }

    func testGoTakesTheShortWay() {
        var ring = TankRing(count: 5)
        ring.go(to: 4)
        XCTAssertEqual(ring.target, 4)
        ring.step(0.1)
        XCTAssertLessThan(ring.position, 0, "往前一缸比往後四缸近")
        ring = settled(ring)
        XCTAssertEqual(ring.position, 4)
        ring.go(to: 1)
        ring.step(0.1)
        XCTAssertGreaterThan(ring.position, 4)
        XCTAssertEqual(settled(ring).position, 1)

        // 不繞圈的只能照順序走
        var short = TankRing(count: 3)
        short.go(to: 2)
        short.step(0.1)
        XCTAssertGreaterThan(short.position, 0)
        XCTAssertEqual(settled(short).position, 2)

        short.go(to: 9)
        XCTAssertEqual(short.target, 2, "沒有這一缸就不理")
    }

    func testLongStepStillSettles() {
        for dt in [0.25, 3, 1000] as [Double] {
            var ring = TankRing(count: 4)
            ring.go(to: 1)
            for _ in 0..<12 { ring.step(dt) }
            XCTAssertTrue(ring.isSettled, "dt \(dt)")
            XCTAssertEqual(ring.position, 1, "dt \(dt)")
        }
    }

    func testStrangeNumbersAreIgnored() {
        var ring = TankRing(count: 4)
        ring.step(.nan)
        ring.step(-1)
        ring.drag(by: .infinity)
        XCTAssertTrue(ring.isSettled)
        ring.drag(by: 0.2)
        ring.release(velocity: .nan)
        XCTAssertEqual(ring.target, 0)

        var empty = TankRing(count: 0)
        empty.drag(by: 1)
        empty.release(velocity: 1)
        empty.go(to: 0)
        empty.step(1)
        XCTAssertEqual(empty.target, 0)
        XCTAssertEqual(empty.angle(of: 0), 0)
    }

    /// 隔很遠的缸要待在後面，不能轉回前面疊在一起。
    func testFarTanksStayBehind() {
        let ring = TankRing(count: 10)
        for index in 2...8 {
            XCTAssertEqual(abs(ring.angle(of: index)), Double.pi, accuracy: 0.0001, "第 \(index) 缸")
        }
    }

    func testChangingCountKeepsTheSameTank() {
        var ring = TankRing(count: 5)
        ring.go(to: 3)
        ring = settled(ring)
        ring.count = 6
        XCTAssertEqual(ring.target, 3)
        XCTAssertEqual(ring.position, 3)
        ring.count = 2
        XCTAssertEqual(ring.target, 1)
        XCTAssertTrue(ring.isSettled)
        ring.count = -1
        XCTAssertEqual(ring.count, 0)
        XCTAssertEqual(ring.target, 0)
    }
}

// MARK: - 彈簧和水位

final class TankSpringTests: XCTestCase {
    func testWaterReachesItsLevel() {
        var water = TankSpring(value: 0.89, stiffness: 14, damping: 3.4)
        XCTAssertTrue(water.isSettled)
        water.target = 0.4
        XCTAssertFalse(water.isSettled)
        water.step(1.0 / 60)
        XCTAssertLessThan(water.value, 0.89)
        XCTAssertGreaterThan(water.value, 0.4)
        for _ in 0..<600 { water.step(1.0 / 60) }
        XCTAssertTrue(water.isSettled)
        XCTAssertEqual(water.value, 0.4)
    }

    func testSloshSwingsBothWaysThenStops() {
        var slosh = TankSpring(value: 0, stiffness: 42, damping: 2.2)
        slosh.velocity = 4
        XCTAssertFalse(slosh.isSettled)
        var high = 0.0, low = 0.0
        for _ in 0..<900 {
            slosh.step(1.0 / 60)
            high = max(high, slosh.value)
            low = min(low, slosh.value)
        }
        XCTAssertGreaterThan(high, 0.2)
        XCTAssertLessThan(low, -0.1)
        XCTAssertTrue(slosh.isSettled)
        XCTAssertEqual(slosh.value, 0)
    }

    /// 掉格時一大步，要跟很多小步走到差不多的地方，也不能炸開。
    func testOneLongStepMatchesManyShortOnes() {
        var long = TankSpring(value: 0, stiffness: 70, damping: 13)
        long.target = 1
        var short = long
        long.step(0.25)
        for _ in 0..<15 { short.step(1.0 / 60) }
        XCTAssertEqual(long.value, short.value, accuracy: 0.001)
        long.step(1000)
        XCTAssertTrue(long.isSettled)
    }

    func testWaterLevel() {
        XCTAssertEqual(TankWater.level(percent: 0), 0.29, accuracy: 0.0001)
        XCTAssertEqual(TankWater.level(percent: 50), 0.59, accuracy: 0.0001)
        XCTAssertEqual(TankWater.level(percent: 100), 0.89, accuracy: 0.0001)
        XCTAssertEqual(TankWater.level(percent: -30), 0.29, accuracy: 0.0001)
        XCTAssertEqual(TankWater.level(percent: 400), 0.89, accuracy: 0.0001)
    }
}
