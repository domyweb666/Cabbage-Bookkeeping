import Foundation

// Museum3D.bin 開頭那段說明的原樣，和換成 Museum3DModel 的檢查。欄位跟 export-app.mjs 寫出來的一樣。

struct Museum3DHead: Decodable {
    struct Mesh: Decodable {
        let v, vn, i, n, morph: Int
        let fit, ball: [Float]
    }

    struct Draw: Decodable {
        let mesh: Int
        let kind: Museum3DModel.Kind
        let order: Int
        let m: [Float]
        let cast, get, two, sway, clear: Bool
        let rough, alpha: Float
        let a, b, rep, day, night: [Float]
        let part: Museum3DModel.Role?
    }

    struct Bump: Decodable {
        let at, nx, nz: Int
    }

    struct Body: Decodable {
        let mesh: Int
        let ext: [Float]
        let scale, rate, amp: Float
        let crawl, flap: Bool
    }

    struct Little: Decodable {
        let body: String
        let tall, wide: Float
        let back, belly, fin, tip: [Float]
    }

    struct Person: Decodable {
        let mesh: Int
        let arm, leg: [Float]
        let hand: [Float]?
    }

    struct Stage: Decodable {
        let stand, trim, strip: Int
    }

    struct Room: Decodable {
        let at, size: Int
    }

    struct Look: Decodable {
        let hemi, sun, fill, sea, foam, people: [Float]
    }

    struct Water: Decodable {
        let lit, floor, strip, fog: [Float]
    }

    struct Show: Decodable {
        let top, low, floor, stand, trim, key, rim, front, hemi: [Float]
        let cliff: [String: [Float]]
    }

    struct Pair<Value: Decodable>: Decodable {
        let day, night: Value
    }

    let version, size: Int
    let meshes: [Mesh]
    let groups: [String: [Draw]]
    let bumps: [String: Bump]
    let fish, bodies: [String: Body]
    let little: [String: Little]
    let people: [String: [Person]]
    let stage: [String: Stage]
    let rooms: Pair<Room>
    let look: Pair<Look>
    let kinds: [String: Water]
    let show: Pair<Show>
}

/// 數字的個數不對就丟這個。
private struct Museum3DBroken: Error {}

private func four(_ list: [Float], _ last: Float = 1, from start: Int = 0, times: Float = 1) throws -> SIMD4<Float> {
    guard list.count >= start + 3 else { throw Museum3DBroken() }
    return SIMD4(list[start] * times, list[start + 1] * times, list[start + 2] * times, last)
}

private func all(_ list: [Float]) throws -> SIMD4<Float> {
    guard list.count == 4 else { throw Museum3DBroken() }
    return SIMD4(list[0], list[1], list[2], list[3])
}

private func two(_ list: [Float]) throws -> SIMD2<Float> {
    guard list.count == 2 else { throw Museum3DBroken() }
    return SIMD2(list[0], list[1])
}

/// 燈：第一個是強度，後面是顏色。
private func light(_ list: [Float], from start: Int = 1) throws -> SIMD4<Float> {
    guard let strength = list.first else { throw Museum3DBroken() }
    return try four(list, from: start, times: strength)
}

extension Museum3DModel {
    init?(_ head: Museum3DHead, blob: Data) {
        guard head.version == 2, head.size == blob.count else { return nil }
        do {
            try self.init(checked: head, blob: blob)
        } catch {
            return nil
        }
    }

    private init(checked head: Museum3DHead, blob: Data) throws {
        func inside(_ start: Int, _ length: Int) -> Bool { start >= 0 && length >= 0 && start + length <= blob.count }
        func mesh(_ index: Int) throws -> Int {
            guard head.meshes.indices.contains(index) else { throw Museum3DBroken() }
            return index
        }
        func byKind<Value, Made>(_ list: [String: Value], _ make: (Value) throws -> Made) throws -> [MuseumKind: Made] {
            var made: [MuseumKind: Made] = [:]
            for kind in MuseumKind.allCases {
                guard let value = list[kind.rawValue] else { throw Museum3DBroken() }
                made[kind] = try make(value)
            }
            return made
        }
        func body(_ raw: Museum3DHead.Body) throws -> Body {
            guard head.meshes[try mesh(raw.mesh)].morph >= 0 else { throw Museum3DBroken() }
            return Body(
                mesh: raw.mesh, ext: try all(raw.ext), scale: raw.scale, rate: raw.rate, amp: raw.amp,
                crawls: raw.crawl, flaps: raw.flap
            )
        }
        func room(_ raw: Museum3DHead.Room) throws -> Range<Int> {
            guard inside(raw.at, raw.size) else { throw Museum3DBroken() }
            return raw.at..<(raw.at + raw.size)
        }

        meshes = try head.meshes.map { raw in
            guard raw.vn > 0, raw.n > 0, raw.n % 3 == 0, inside(raw.v, raw.vn * Museum3DPack.vertexStride),
                  inside(raw.i, raw.n * Museum3DPack.indexStride),
                  raw.morph < 0 || inside(raw.morph, raw.vn * Museum3DPack.waveStride)
            else { throw Museum3DBroken() }
            return Mesh(
                v: raw.v, vn: raw.vn, i: raw.i, n: raw.n, morph: raw.morph, fit: try all(raw.fit), ball: try all(raw.ball)
            )
        }
        groups = try head.groups.mapValues { draws in
            try draws.map { try Part($0, mesh: mesh($0.mesh)) }
        }
        bumps = try head.bumps.mapValues { raw in
            guard raw.nx > 0, raw.nz > 0, inside(raw.at, raw.nx * raw.nz) else { throw Museum3DBroken() }
            let start = blob.startIndex + raw.at
            return Bump(nx: raw.nx, nz: raw.nz, tops: blob[start..<(start + raw.nx * raw.nz)].map { Float($0) / 100 })
        }
        fish = try head.fish.mapValues(body)
        let shapes = try head.bodies.mapValues(body)
        bodies = shapes
        little = try head.little.mapValues { raw in
            guard shapes[raw.body] != nil else { throw Museum3DBroken() }
            return Little(
                body: raw.body, tall: raw.tall, wide: raw.wide, back: try four(raw.back), belly: try four(raw.belly),
                fin: try four(raw.fin), tip: try four(raw.tip)
            )
        }
        people = try head.people.mapValues { list in
            guard !list.isEmpty else { throw Museum3DBroken() }
            return try list.map { raw in
                let hand = try raw.hand.map { try four($0) }
                return Person(
                    mesh: try mesh(raw.mesh), arm: try two(raw.arm), leg: try two(raw.leg),
                    hand: hand.map { SIMD3($0.x, $0.y, $0.z) }
                )
            }
        }
        stages = try (0..<3).map { level in
            guard let raw = head.stage["\(level)"] else { throw Museum3DBroken() }
            return Stage(stand: try mesh(raw.stand), trim: try mesh(raw.trim), strip: try mesh(raw.strip))
        }
        dayRoom = try room(head.rooms.day)
        nightRoom = try room(head.rooms.night)
        day = try Look(head.look.day)
        night = try Look(head.look.night)
        water = try byKind(head.kinds) { raw in
            Water(lit: try four(raw.lit), floor: try four(raw.floor), strip: try four(raw.strip), fog: try four(raw.fog))
        }
        dayShow = try Show(head.show.day, cliff: byKind(head.show.day.cliff) { try four($0) })
        nightShow = try Show(head.show.night, cliff: byKind(head.show.night.cliff) { try four($0) })
    }
}

private extension Museum3DModel.Part {
    init(_ raw: Museum3DHead.Draw, mesh: Int) throws {
        guard let place = Museum3DMatrix(raw.m) else { throw Museum3DBroken() }
        self.init(
            mesh: mesh, kind: raw.kind, order: raw.order, place: place, casts: raw.cast, isTwoSided: raw.two,
            isClear: raw.clear, sways: raw.sway, role: raw.part, a: try four(raw.a, raw.rough),
            b: try four(raw.b, raw.get ? 1 : 0), rep: try two(raw.rep), day: try four(raw.day, raw.alpha),
            night: try four(raw.night, raw.alpha)
        )
    }
}

private extension Museum3DModel.Look {
    init(_ raw: Museum3DHead.Look) throws {
        self.init(
            sky: try light(raw.hemi), ground: try light(raw.hemi, from: 4), sun: try light(raw.sun),
            fill: try light(raw.fill), sea: try four(raw.sea), foam: try four(raw.foam), people: try four(raw.people)
        )
    }
}

private extension Museum3DModel.Show {
    init(_ raw: Museum3DHead.Show, cliff: [MuseumKind: SIMD4<Float>]) throws {
        self.init(
            top: try four(raw.top), low: try four(raw.low), floor: try four(raw.floor), stand: try four(raw.stand),
            trim: try four(raw.trim), cliff: cliff, key: try light(raw.key), rim: try light(raw.rim),
            front: try light(raw.front), sky: try light(raw.hemi), ground: try light(raw.hemi, from: 4)
        )
    }
}
