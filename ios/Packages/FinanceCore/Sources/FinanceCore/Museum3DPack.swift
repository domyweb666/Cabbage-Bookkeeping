import Foundation

/// 水族館的立體模型檔（Museum3D.bin），由 design/aquarium/museum-app/tools/export-app.mjs 從草稿匯出。
///
/// 檔案：`MUS1`、說明的長度（UInt32）、說明（JSON，補空白到 16 的倍數）、資料。
/// 說明裡的位置都從資料開頭算。一個點 24 位元組：位置 3 個 Float、法線 4 個 Int8、sRGB 顏色 4 個 UInt8、搖擺幅度 Float。
/// 魚另外有四組位移，一個點 12 個 Float。
public struct Museum3DPack {
    public static let vertexStride = 24
    public static let waveStride = 48

    public struct Mesh: Decodable, Equatable {
        public let v: Int
        public let vn: Int
        public let i: Int
        public let n: Int
        /// 沒有位移是 -1。
        public let morph: Int
    }

    public enum Kind: String, Decodable {
        /// 會被光照到的、磁磚、缸底、直接給顏色的、玻璃反光、缸裡的水、晚上地上的光、海。
        case lit, tile, bed, flat, glare, water, pool, sea
    }

    /// 畫一次。
    public struct Draw: Decodable {
        public let mesh: Int
        public let kind: Kind
        /// 透明的畫的先後，小的先。
        public let order: Int
        /// 4×4，直的一行一行放。
        public let m: [Float]
        public let cast: Bool
        public let get: Bool
        /// 兩面都看得到。
        public let two: Bool
        public let rough: Float
        public let alpha: Float
        public let sway: Bool
        public let a: [Float]
        public let b: [Float]
        public let rep: [Float]
        public let clear: Bool?
        /// 白天、晚上乘上去的顏色（線性）。
        public let day: [Float]
        public let night: [Float]
        /// 魚停住時四組位移各用多少。
        public let wave: [Float]?
    }

    /// 一種時間的燈。每一盞是強度和顏色。
    public struct Look: Decodable {
        public let hemi: [Float]
        public let sun: [Float]
        public let fill: [Float]
        public let sea: [Float]
        public let foam: [Float]
    }

    public struct Looks: Decodable {
        public let day: Look
        public let night: Look
    }

    /// 一個缸位，標籤要貼在哪裡用這個算。
    public struct Site: Decodable {
        public let x: Float
        public let z: Float
        public let w: Float
        public let d: Float
        public let h: Float
        public let tank: Bool
    }

    private struct Head: Decodable {
        let version: Int
        let meshes: [Mesh]
        let draws: [Draw]
        let look: Looks
        let sites: [Site]
    }

    public let meshes: [Mesh]
    public let draws: [Draw]
    public let look: Looks
    public let sites: [Site]
    public let blob: Data

    /// 檔案不對、版本不認得、位置超出去都回 nil。
    public init?(data: Data) {
        let bytes = Data(data)
        guard bytes.count > 8, bytes.prefix(4) == Data("MUS1".utf8) else { return nil }
        let length = bytes[4..<8].reversed().reduce(0) { $0 << 8 | Int($1) }
        guard bytes.count >= 8 + length,
              let head = try? JSONDecoder().decode(Head.self, from: bytes[8..<(8 + length)]),
              head.version == 1
        else { return nil }
        let blob = Data(bytes[(8 + length)...])
        let fits = head.meshes.allSatisfy { mesh in
            mesh.v >= 0 && mesh.i >= 0 && mesh.vn > 0 && mesh.n > 0 && mesh.n % 3 == 0
                && mesh.v + mesh.vn * Self.vertexStride <= blob.count
                && mesh.i + mesh.n * 4 <= blob.count
                && (mesh.morph < 0 || mesh.morph + mesh.vn * Self.waveStride <= blob.count)
        }
        let whole = head.draws.allSatisfy { draw in
            head.meshes.indices.contains(draw.mesh) && draw.m.count == 16
                && draw.a.count == 3 && draw.b.count == 3 && draw.rep.count == 2
                && draw.day.count == 3 && draw.night.count == 3 && (draw.wave?.count ?? 4) == 4
        }
        let lit = [head.look.day, head.look.night].allSatisfy {
            $0.hemi.count == 7 && $0.sun.count == 4 && $0.fill.count == 4 && $0.sea.count == 3 && $0.foam.count == 3
        }
        guard fits, whole, lit else { return nil }
        meshes = head.meshes
        draws = head.draws
        look = head.look
        sites = head.sites
        self.blob = blob
    }
}
