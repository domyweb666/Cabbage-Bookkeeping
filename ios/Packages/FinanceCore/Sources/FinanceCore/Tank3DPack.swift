import Foundation

// 主畫面 3D 魚缸的模型檔 Tank3D.bin。產生的程式是 design/aquarium/home-3d/export_app.py，
// 格式寫在 docs/3D魚缸-程式介面-2026-12-23.md。只用標準庫的 SIMD3，Linux 也編得過。

/// 送進畫面的一個頂點。三個 SIMD3<Float> 各佔 16 位元組，一個頂點 48。
public struct Tank3DVertex: Equatable, Sendable {
    public var position: SIMD3<Float>
    public var normal: SIMD3<Float>
    public var color: SIMD3<Float>

    public init(position: SIMD3<Float>, normal: SIMD3<Float>, color: SIMD3<Float>) {
        self.position = position
        self.normal = normal
        self.color = color
    }
}

/// 三角形的繞序一致：從外面看是逆時針。
public struct Tank3DMesh: Sendable {
    public let vertices: [Tank3DVertex]
    public let indices: [UInt32]
}

public struct Tank3DPack: Sendable {
    public struct Model: Sendable {
        /// 第幾個面到第幾個面。
        public let faces: Range<Int>
        /// 一格幾個世界單位。
        public let size: Float
        /// 模型的原點在哪一格。
        public let mid: SIMD3<Float>
        /// 0…1 的 sRGB，跟網頁樣品一樣沒有轉成線性。
        public let palette: [SIMD3<Float>]
    }

    public struct Weed: Sendable {
        /// 模型名字，例如 weed-0。
        public let model: String
        /// 根的位置，缸底正中間是原點。
        public let position: SIMD3<Float>
    }

    public let models: [String: Model]
    /// 場景代號（不含 scene-）→ 水草。
    public let weeds: [String: [Weed]]

    /// 所有的面，一個 6 位元組。全程用位元組讀，不會碰到沒對齊的問題。
    private let faceBytes: [UInt8]
    private static let faceSize = 6

    /// 壞檔回 nil，不當掉。每個面都在這裡查過，mesh 就不用再防。
    public init?(data: Data) {
        let bytes = [UInt8](data)
        guard bytes.count >= 8, Array(bytes[0..<4]) == Array("BTK1".utf8) else { return nil }
        let length = Int(bytes[4]) | Int(bytes[5]) << 8 | Int(bytes[6]) << 16 | Int(bytes[7]) << 24
        guard length >= 0, length <= bytes.count - 8 else { return nil }
        let json = Data(bytes[8..<(8 + length)])
        guard let head = try? JSONDecoder().decode(Head.self, from: json) else { return nil }

        let body = Array(bytes[(8 + length)...])
        guard body.count % Self.faceSize == 0 else { return nil }
        var models: [String: Model] = [:]
        for (name, raw) in head.models {
            guard let model = Self.model(raw, body: body) else { return nil }
            models[name] = model
        }
        var weeds: [String: [Weed]] = [:]
        for (scene, rows) in head.weeds ?? [:] {
            var list: [Weed] = []
            for row in rows {
                guard let weed = Self.weed(row), models[weed.model] != nil else { return nil }
                list.append(weed)
            }
            weeds[scene] = list
        }
        self.models = models
        self.weeds = weeds
        faceBytes = body
    }

    /// 展開成頂點：每面 4 個頂點、6 個索引。顏色已乘上角落壓暗（1 − 0.13 × ao）和每格一點點深淺。
    public func mesh(_ name: String) -> Tank3DMesh? {
        guard let model = models[name] else { return nil }
        // 魚身上的花紋細，深淺差少一點（照 tank.js）
        let spread: Float = name.hasPrefix("fish-") ? 0.03 : 0.05
        var vertices: [Tank3DVertex] = []
        var indices: [UInt32] = []
        vertices.reserveCapacity(model.faces.count * 4)
        indices.reserveCapacity(model.faces.count * 6)
        for face in model.faces {
            let at = face * Self.faceSize
            let x = faceBytes[at], y = faceBytes[at + 1], z = faceBytes[at + 2]
            let direction = Int(faceBytes[at + 3])
            let packed = Int(faceBytes[at + 4])
            let tint = model.palette[Int(faceBytes[at + 5])]
            let axis = direction / 2
            let side: Float = direction % 2 == 0 ? 1 : -1
            var normal = SIMD3<Float>(repeating: 0)
            normal[axis] = side
            var middle = SIMD3<Float>(Float(x), Float(y), Float(z)) - model.mid
            middle[axis] += side * 0.5
            let shade: Float = 1 + (Self.noise(x, y, z) * 2 - 1) * spread

            let base = UInt32(vertices.count)
            for corner in 0..<4 {
                var position = middle
                position[(axis + 1) % 3] += Self.cornerU[corner]
                position[(axis + 2) % 3] += Self.cornerW[corner]
                let dark: Float = 1 - 0.13 * Float(Self.shadow(packed, corner))
                vertices.append(Tank3DVertex(
                    position: position * model.size, normal: normal, color: tint * (dark * shade)
                ))
            }
            for step in Self.triangles(packed, flipped: side < 0) {
                indices.append(base + step)
            }
        }
        return Tank3DMesh(vertices: vertices, indices: indices)
    }

    // MARK: - 一個面

    /// 四個角 (−,−)(+,−)(+,+)(−,+)，沿 u、w 兩軸各半格。
    private static let cornerU: [Float] = [-0.5, 0.5, 0.5, -0.5]
    private static let cornerW: [Float] = [-0.5, -0.5, 0.5, 0.5]

    private static func shadow(_ packed: Int, _ corner: Int) -> Int {
        (packed >> (corner * 2)) & 3
    }

    /// u × w 剛好是正的那一面，所以朝正向時角的順序就是逆時針，朝負向要倒過來。
    /// 對角線挑暗的那一邊切，壓暗的漸層才不會折到。
    private static func triangles(_ packed: Int, flipped: Bool) -> [UInt32] {
        let split = shadow(packed, 0) + shadow(packed, 2) > shadow(packed, 1) + shadow(packed, 3)
        switch (split, flipped) {
        case (false, false): return [0, 1, 2, 0, 2, 3]
        case (false, true): return [3, 2, 0, 2, 1, 0]
        case (true, false): return [1, 2, 3, 1, 3, 0]
        case (true, true): return [0, 3, 1, 3, 2, 1]
        }
    }

    /// 0…1，同一格永遠一樣。
    private static func noise(_ x: UInt8, _ y: UInt8, _ z: UInt8) -> Float {
        var hash: UInt32 = UInt32(x) &* 73_856_093
        hash ^= UInt32(y) &* 19_349_663
        hash ^= UInt32(z) &* 83_492_791
        hash ^= hash >> 13
        hash = hash &* 1_540_483_477
        hash ^= hash >> 15
        return Float(hash & 0xFFFF) / 65_535
    }

    // MARK: - 檔頭

    private struct Head: Decodable {
        let models: [String: RawModel]
        let weeds: [String: [[Double]]]?
    }

    private struct RawModel: Decodable {
        let first: Int
        let count: Int
        let size: Float
        let mid: [Float]
        let pal: [String]
    }

    private static func model(_ raw: RawModel, body: [UInt8]) -> Model? {
        let total = body.count / faceSize
        guard raw.first >= 0, raw.count >= 0, raw.first <= total, raw.count <= total - raw.first,
              raw.size.isFinite, raw.size > 0, raw.mid.count == 3, raw.mid.allSatisfy(\.isFinite)
        else { return nil }
        let palette = raw.pal.compactMap(color)
        guard palette.count == raw.pal.count else { return nil }
        let faces = raw.first..<(raw.first + raw.count)
        for face in faces {
            let at = face * faceSize
            guard body[at + 3] < 6, Int(body[at + 5]) < palette.count else { return nil }
        }
        let mid = SIMD3<Float>(raw.mid[0], raw.mid[1], raw.mid[2])
        return Model(faces: faces, size: raw.size, mid: mid, palette: palette)
    }

    /// [水草編號, x, y, z]
    private static func weed(_ row: [Double]) -> Weed? {
        guard row.count == 4, row.allSatisfy(\.isFinite), let number = Int(exactly: row[0]) else { return nil }
        return Weed(model: "weed-\(number)", position: SIMD3<Float>(Float(row[1]), Float(row[2]), Float(row[3])))
    }

    /// rrggbb
    private static func color(_ hex: String) -> SIMD3<Float>? {
        guard hex.utf8.count == 6, let value = UInt32(hex, radix: 16) else { return nil }
        let red = Float((value >> 16) & 0xFF), green = Float((value >> 8) & 0xFF), blue = Float(value & 0xFF)
        return SIMD3<Float>(red, green, blue) / 255
    }
}
