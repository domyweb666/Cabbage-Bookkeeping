import Foundation

/// 水族館的立體模型檔（Museum3D.bin），由 design/aquarium/museum-app/tools/export-app.mjs 從草稿匯出。
/// 裡面是一盒零件和幾組擺法，Museum3DWorld 照館的進度拼起來。
///
/// 檔案：`MUS2`、說明的長度（UInt32）、說明（JSON，補空白到 16 的倍數）、資料。
/// 說明裡的位置都從資料開頭算。一個點 16 位元組：位置 3 個 Int16（乘 fit.w / 32767 再加 fit.xyz）、搖擺幅度 UInt16（除 65536）、
/// 法線 4 個 Int8、sRGB 顏色 3 個 UInt8、最後一格 UInt8：人是第幾塊骨頭，254 是要換色的（顏色放四種顏色各多少），其他是 255。
/// 魚另外有四組位移，一個點 12 個 Int16（除 16384）。編號是 UInt16。
public struct Museum3DPack: Sendable {
    public static let vertexStride = 16
    public static let waveStride = 24
    public static let indexStride = 2

    public let model: Museum3DModel
    public let blob: Data

    /// 檔案不對、不完整、版本不認得、位置超出去都回 nil。
    public init?(data: Data) {
        let bytes = Data(data)
        guard bytes.count > 8, bytes.prefix(4) == Data("MUS2".utf8) else { return nil }
        let length = bytes[4..<8].reversed().reduce(0) { $0 << 8 | Int($1) }
        guard bytes.count >= 8 + length,
              let head = try? JSONDecoder().decode(Museum3DHead.self, from: bytes[8..<(8 + length)])
        else { return nil }
        let blob = Data(bytes[(8 + length)...])
        guard let model = Museum3DModel(head, blob: blob) else { return nil }
        self.model = model
        self.blob = blob
    }
}

/// 說明的部分，讀好、檢查過了。
public struct Museum3DModel: Sendable {
    public struct Mesh: Sendable {
        public let v: Int
        public let vn: Int
        public let i: Int
        public let n: Int
        /// 沒有位移是 -1。
        public let morph: Int
        /// 位置還原用：xyz 中心，w 一半多大。
        public let fit: SIMD4<Float>
        /// 包住它的球，看不到的就不畫。
        public let ball: SIMD4<Float>
    }

    public enum Kind: String, Decodable, CaseIterable, Sendable {
        /// 會被光照到的、磁磚、缸底、直接給顏色的、玻璃反光、缸裡的水、晚上地上的光、海。
        case lit, tile, bed, flat, glare, water, pool, sea
    }

    /// 看魚頁要分開處理的幾樣。
    public enum Role: String, Decodable, Sendable {
        /// 白框、燈、地上的光、玻璃反光：看魚頁有自己的，不畫。
        case trim
        case cliff, top, glass
    }

    /// 畫一次要知道的。
    public struct Part: Sendable {
        public var mesh: Int
        public var kind = Kind.lit
        /// 透明的畫的先後，小的先。
        public var order = 0
        public var place = Museum3DMatrix.identity
        public var casts = true
        /// 兩面都看得到。
        public var isTwoSided = true
        public var isClear = false
        public var sways = false
        public var role: Role?
        /// 第一個顏色，w 粗糙。
        public var a = SIMD4<Float>(0, 0, 0, 0.9)
        /// 第二個顏色，w 接不接影子。
        public var b = SIMD4<Float>(0, 0, 0, 0)
        public var rep = SIMD2<Float>(1, 1)
        /// 白天、晚上乘上去的顏色（線性），w 透明度。
        public var day = SIMD4<Float>(1, 1, 1, 1)
        public var night = SIMD4<Float>(1, 1, 1, 1)
    }

    /// 一種魚的身體。
    public struct Body: Sendable {
        public let mesh: Int
        /// 一半多長、一半多厚、往下多少、往上多少。都乘過 scale。
        public let ext: SIMD4<Float>
        public let scale: Float
        /// 擺動的快慢和大小。
        public let rate: Float
        public let amp: Float
        public let crawls: Bool
        public let flaps: Bool
    }

    /// 記帳小魚：用哪一種體型、高和厚乘多少、四個顏色。
    public struct Little: Sendable {
        public let body: String
        public let tall: Float
        public let wide: Float
        public let back: SIMD4<Float>
        public let belly: SIMD4<Float>
        public let fin: SIMD4<Float>
        public let tip: SIMD4<Float>
    }

    public struct Person: Sendable {
        public let mesh: Int
        /// 肩膀、腰的高和離中間多遠。
        public let arm: SIMD2<Float>
        public let leg: SIMD2<Float>
        /// 手心在手臂的哪裡，手上沒東西是 nil。
        public let hand: SIMD3<Float>?
    }

    /// 缸底的高低，魚照這個繞過石頭。
    public struct Bump: Sendable {
        public let nx: Int
        public let nz: Int
        public let tops: [Float]
    }

    /// 館的燈。每一盞是顏色乘過強度。
    public struct Look: Sendable {
        public let sky: SIMD4<Float>
        public let ground: SIMD4<Float>
        public let sun: SIMD4<Float>
        public let fill: SIMD4<Float>
        public let sea: SIMD4<Float>
        public let foam: SIMD4<Float>
        public let people: SIMD4<Float>
    }

    /// 看魚頁跟缸種走的顏色。
    public struct Water: Sendable {
        public let lit: SIMD4<Float>
        public let floor: SIMD4<Float>
        public let strip: SIMD4<Float>
        /// 這個是 sRGB，其他都是線性。
        public let fog: SIMD4<Float>
    }

    /// 看魚頁的燈和暗的館。
    public struct Show: Sendable {
        public let top: SIMD4<Float>
        public let low: SIMD4<Float>
        public let floor: SIMD4<Float>
        public let stand: SIMD4<Float>
        public let trim: SIMD4<Float>
        public let cliff: [MuseumKind: SIMD4<Float>]
        public let key: SIMD4<Float>
        public let rim: SIMD4<Float>
        public let front: SIMD4<Float>
        public let sky: SIMD4<Float>
        public let ground: SIMD4<Float>
    }

    /// 看魚頁的框、檯子、光條。
    public struct Stage: Sendable {
        public let stand: Int
        public let trim: Int
        public let strip: Int
    }

    public let meshes: [Mesh]
    public let groups: [String: [Part]]
    public let bumps: [String: Bump]
    public let fish: [String: Body]
    public let bodies: [String: Body]
    public let little: [String: Little]
    public let people: [String: [Person]]
    public let stages: [Stage]
    /// 看魚頁遠處的圖（PNG）在資料的哪一段。
    public let dayRoom: Range<Int>
    public let nightRoom: Range<Int>
    public let day: Look
    public let night: Look
    public let water: [MuseumKind: Water]
    public let dayShow: Show
    public let nightShow: Show
}
