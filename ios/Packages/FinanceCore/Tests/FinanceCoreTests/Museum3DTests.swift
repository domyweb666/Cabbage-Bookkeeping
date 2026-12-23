@testable import FinanceCore
import Foundation
import XCTest

/// 立體模型檔讀不讀得到、有沒有指到外面去。
final class Museum3DTests: XCTestCase {
    private func file() throws -> Data {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { root.deleteLastPathComponent() }
        return try Data(contentsOf: root.appendingPathComponent("AIFinance/Resources/Museum3D.bin"))
    }

    func testPackIsWhole() throws {
        let pack = try XCTUnwrap(Museum3DPack(data: file()))
        XCTAssertFalse(pack.draws.isEmpty)
        XCTAssertEqual(pack.sites.count, 12)
        XCTAssertTrue(pack.draws.contains { $0.wave != nil }, "要有魚")
        for kind in [Museum3DPack.Kind.sea, .water, .bed, .tile, .glare, .pool, .flat] {
            XCTAssertTrue(pack.draws.contains { $0.kind == kind }, "少了 \(kind)")
        }
        for mesh in pack.meshes {
            let top = pack.blob[mesh.i..<(mesh.i + mesh.n * 4)].withUnsafeBytes { raw in
                (0..<mesh.n).map { raw.loadUnaligned(fromByteOffset: $0 * 4, as: UInt32.self) }.max() ?? 0
            }
            XCTAssertLessThan(Int(top), mesh.vn)
        }
    }

    /// 館要輕，手機才跑得順。
    func testPackIsLight() throws {
        let pack = try XCTUnwrap(Museum3DPack(data: file()))
        XCTAssertLessThan(pack.draws.reduce(0) { $0 + pack.meshes[$1.mesh].n / 3 }, 250_000)
    }

    func testBrokenFileIsRefused() throws {
        let data = try file()
        XCTAssertNil(Museum3DPack(data: Data()))
        XCTAssertNil(Museum3DPack(data: data.prefix(data.count / 2)))
        XCTAssertNil(Museum3DPack(data: Data("TNK1".utf8) + data.dropFirst(4)))
    }
}
