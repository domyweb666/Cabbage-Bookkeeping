@testable import FinanceCore
import Foundation
import XCTest

/// 立體模型檔讀不讀得到、零件齊不齊、有沒有指到外面去。
final class Museum3DTests: XCTestCase {
    static func file() throws -> Data {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { root.deleteLastPathComponent() }
        return try Data(contentsOf: root.appendingPathComponent("AIFinance/Resources/Museum3D.bin"))
    }

    static func model() throws -> Museum3DModel { try XCTUnwrap(Museum3DPack(data: file())).model }

    static let decor = ["G01", "G02", "G03", "G04", "G05", "G06", "G08"]

    func testEveryPartIsThere() throws {
        let model = try Self.model()
        for kind in MuseumKind.allCases {
            for level in 0..<3 {
                for row in ["back", "front"] {
                    let key = "tank/\(kind.rawValue)/\(level)/\(row)"
                    let parts = try XCTUnwrap(model.groups[key], key)
                    XCTAssertEqual(parts.filter { $0.role == .glass }.count, 4, key)
                    XCTAssertEqual(parts.filter { $0.kind == .water }.count, 1, key)
                    XCTAssertEqual(parts.contains { $0.role == .cliff }, row == "back", key)
                    XCTAssertTrue(parts.contains { $0.role == .trim && $0.kind == .lit }, key)
                    XCTAssertNotNil(model.bumps[key], key)
                    XCTAssertNotNil(model.groups["ship/\(level)/\(row)"])
                    XCTAssertNotNil(model.bumps["ship/\(level)/\(row)"])
                }
            }
        }
        let backstage = ["filter/0", "filter/3", "lot/shut", "lot/empty", "lot/gift/1", "lot/snack/3", "lot/lounge/2"]
        let whole = ["hall/0", "hall/1", "hall/2", "hall/3", "hall/4", "hall/site", "plot", "sign", "boat", "sea", "shore"]
        for name in whole + backstage {
            XCTAssertFalse(try XCTUnwrap(model.groups[name], name).isEmpty, name)
        }
        for guest in MuseumGuest.allCases { XCTAssertEqual(model.people[guest.rawValue]?.count, 12) }
        XCTAssertEqual(model.people["staff"]?.count, 5)
        XCTAssertEqual(model.stages.count, 3)
        let used = Set(model.groups.values.joined().map(\.kind))
        XCTAssertEqual(used, Set(Museum3DModel.Kind.allCases))
    }

    /// 沉船以外的造景：每種、每級、前後排、三個位置都有模型和高低，也都夠輕。
    func testEveryDecorIsThere() throws {
        let model = try Self.model()
        for id in Self.decor {
            for level in 0..<3 {
                for row in ["back", "front"] {
                    let size = Museum3DPlan.sizes[level]
                    for spot in 0..<Museum3DTank.decorSpots {
                        let key = "decor/\(id)/\(level)/\(row)/\(spot)"
                        let parts = try XCTUnwrap(model.groups[key], key)
                        XCTAssertFalse(parts.isEmpty, key)
                        XCTAssertLessThan(parts.reduce(0) { $0 + model.meshes[$1.mesh].n / 3 }, 2_500, key)
                        let bump = try XCTUnwrap(model.bumps[key], key)
                        XCTAssertEqual(bump.nx, model.bumps["ship/\(level)/\(row)"]?.nx, key)
                        XCTAssertEqual(bump.nz, model.bumps["ship/\(level)/\(row)"]?.nz, key)
                        XCTAssertGreaterThan(try XCTUnwrap(bump.tops.max()), 0.16, key)
                        XCTAssertLessThan(try XCTUnwrap(bump.tops.max()), size.y - 0.07, key)
                    }
                }
            }
        }
        // 三個位置用同一份模型，只差擺在哪裡。
        for id in Self.decor {
            let used = model.groups.filter { $0.key.hasPrefix("decor/\(id)/") }.map { $0.value.map(\.mesh) }
            XCTAssertEqual(Set(used).count, 1, id)
        }
        for id in ["G01", "G06"] {
            XCTAssertTrue(try XCTUnwrap(model.groups["decor/\(id)/0/back/0"]).contains(where: \.sways), id)
        }
        let tower = try XCTUnwrap(model.groups["decor/G08/0/back/0"])
        XCTAssertTrue(tower.contains { $0.kind == .flat && !$0.isClear }, "燈自己會亮")
    }

    func testEveryFishHasABody() throws {
        let model = try Self.model()
        for fish in MuseumFish.all { XCTAssertNotNil(model.fish[fish.id], fish.id) }
        XCTAssertEqual(MuseumFish.little.count, 67)
        for fish in MuseumFish.little {
            let look = try XCTUnwrap(model.little[fish.id], fish.id)
            XCTAssertNotNil(model.bodies[look.body], fish.id)
        }
    }

    /// 沒貼圖的平面（沙地、玻璃、海）四個點都要是白的。貼圖座標也放在顏色那一格，拿錯會畫成紅綠漸層。
    func testPlainPlanesAreWhite() throws {
        let pack = try XCTUnwrap(Museum3DPack(data: Self.file()))
        let bytes = [UInt8](pack.blob)
        var checked = 0
        for (name, parts) in pack.model.groups {
            for part in parts where [.lit, .flat, .sea].contains(part.kind) {
                let mesh = pack.model.meshes[part.mesh]
                guard mesh.vn == 4 else { continue }
                checked += 1
                for vertex in 0..<4 {
                    let start = mesh.v + vertex * 16 + 12
                    XCTAssertEqual(Array(bytes[start..<(start + 3)]), [255, 255, 255], name)
                }
            }
        }
        XCTAssertGreaterThan(checked, 100)
    }

    /// 三角形的編號沒有超出自己那份點。
    func testIndicesStayInside() throws {
        let pack = try XCTUnwrap(Museum3DPack(data: Self.file()))
        for mesh in pack.model.meshes {
            let top = pack.blob.withUnsafeBytes { raw in
                (0..<mesh.n).reduce(UInt16(0)) {
                    max($0, raw.loadUnaligned(fromByteOffset: mesh.i + $1 * 2, as: UInt16.self))
                }
            }
            XCTAssertLessThan(Int(top), mesh.vn)
        }
        for room in [pack.model.dayRoom, pack.model.nightRoom] {
            XCTAssertEqual(Array(pack.blob[room].prefix(4)), [0x89, 0x50, 0x4e, 0x47], "要是 PNG")
        }
    }

    func testFileIsLight() throws {
        XCTAssertLessThan(try Self.file().count, 12 * 1024 * 1024)
        let model = try Self.model()
        for (name, parts) in model.groups {
            XCTAssertLessThan(parts.reduce(0) { $0 + model.meshes[$1.mesh].n / 3 }, 20_000, name)
        }
    }

    func testBrokenFileIsRefused() throws {
        let data = try Self.file()
        XCTAssertNil(Museum3DPack(data: Data()))
        XCTAssertNil(Museum3DPack(data: data.prefix(data.count / 2)))
        XCTAssertNil(Museum3DPack(data: data.dropLast()), "少一個位元組也不收")
        XCTAssertNil(Museum3DPack(data: Data("MUS1".utf8) + data.dropFirst(4)))
    }
}
