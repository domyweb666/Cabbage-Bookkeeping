import Foundation

/// 一個館裡的客人和館員。照草稿 world.js 的 crowd、walk 和 creatures.js 的 walk。
struct Museum3DCrowd {
    private struct Walker {
        let person: Museum3DModel.Person
        let number: Int
        let pace: Float
        /// 左右錯開一點，不要排成一條線。
        let aside: Float
        let shift: Float
        /// 走到哪裡了。
        var way: Float
        var face: Float
        var rest: Float = 0
        var looksAt: Float?
        var lean: Float = 0
        var phase: Float
        var going: Float = 0
    }

    // 客人沿ㄈ字走道走。
    private static let lane: Float = 1.45
    private static let left: Float = -8.6
    private static let right: Float = 6
    private static let long = right - left
    private static let loop = long * 2 + lane * 2
    static let bones = 6

    let hall: Int
    private var kind: MuseumGuest
    private var guests: [Walker] = []
    private var staff: Walker?
    private var time: Float = 0

    init(hall: Int, kind: MuseumGuest) {
        self.hall = hall
        self.kind = kind
    }

    var count: Int { guests.count }

    /// 這館的人氣加起來決定來幾個。
    static func size(_ popularity: Int) -> Int {
        popularity > 0 ? min(13, 3 + Int((Float(popularity) / 7).rounded())) : 0
    }

    mutating func gather(_ kind: MuseumGuest, count: Int, model: Museum3DModel) {
        if kind != self.kind { guests = [] }
        self.kind = kind
        guests = Array(guests.prefix(count))
        if let looks = model.people[kind.rawValue] {
            while guests.count < count { guests.append(Self.guest(guests.count, kind, looks)) }
        }
        if staff == nil, let looks = model.people["staff"] {
            let number = hall % looks.count
            staff = Walker(
                person: looks[number], number: number, pace: 0, aside: 0, shift: Float(hall), way: 0, face: 0,
                phase: Float(number) * 1.7
            )
        }
    }

    private static func guest(_ k: Int, _ kind: MuseumGuest, _ looks: [Museum3DModel.Person]) -> Walker {
        let isPair = kind == .date
        let group = isPair ? k / 2 : k
        let behind: Float = isPair ? Float(k % 2) * 0.55 : 0
        let step: Float = Float(group) * loop * 0.381 + behind
        let way = step.truncatingRemainder(dividingBy: loop)
        let number = k % looks.count
        let pace: Float = isPair ? 0.72 : 0.62 + Float(k * 7 % 5) * 0.07
        let aside: Float = isPair ? 0 : Float(k % 3 - 1) * 0.26
        return Walker(
            person: looks[number], number: number, pace: pace, aside: aside, shift: Float(k) * 1.3, way: way,
            face: path(way).face,
            phase: Float(number) * 1.7
        )
    }

    private static func path(_ t: Float) -> (x: Float, z: Float, face: Float) {
        if t < long { return (left + t, -lane, 0) }
        if t < long + lane * 2 { return (right, t - long - lane, -Float.pi / 2) }
        return (right - (t - long - lane * 2), lane, .pi)
    }

    /// 過 dt 秒。hasFish 是這館六個缸位有沒有魚，star 是招牌在這館的第幾個。
    mutating func step(_ dt: Float, hasFish: [Bool], star: Int?) {
        time += dt
        for index in guests.indices {
            var one = guests[index]
            walk(&one, dt, hasFish: hasFish, star: star)
            guests[index] = one
        }
        if var one = staff {
            stride(&one, dt, going: abs(cos(time * 0.16 + one.shift)) > 0.25, pace: 8.5)
            staff = one
        }
    }

    private func walk(_ one: inout Walker, _ dt: Float, hasFish: [Bool], star: Int?) {
        if one.rest > 0 {
            one.rest -= dt
        } else {
            one.looksAt = nil
            let was = one.way
            one.way += one.pace * dt
            for column in hasFish.indices where hasFish[column] {
                // 經過有魚的缸會停下來看。招牌看久一點。
                let x = Museum3DPlan.spot(column, tank: nil).x
                let isBack = Museum3DPlan.isBack(column)
                let along: Float = isBack ? x - Self.left : Self.long + Self.lane * 2 + Self.right - x
                let stop: Float = along + sin(one.shift * 5) * 1.1
                if was < stop, one.way >= stop {
                    one.rest = (star == column ? 6 : 2.4) + one.shift.truncatingRemainder(dividingBy: 2)
                    one.looksAt = isBack ? Float.pi / 2 : -Float.pi / 2
                }
            }
            if one.way > Self.loop { one.way = 0 }
        }
        let spot = Self.path(one.way)
        one.face += museum3DTurn(from: one.face, to: one.looksAt ?? spot.face) * min(1, dt * 7)
        let side: Float = one.looksAt == nil ? 0 : (spot.z < 0 ? -0.3 : 0.3)
        one.lean += (side - one.lean) * min(1, dt * 3)
        stride(&one, dt, going: one.looksAt == nil, pace: kind == .school ? 11 : 8.5)
    }

    private func stride(_ one: inout Walker, _ dt: Float, going: Bool, pace: Float) {
        one.going += ((going ? 1 : 0) - one.going) * min(1, dt * 9)
        one.phase += dt * pace * one.going
    }

    // MARK: 給人畫

    /// 骨頭接在 bones 後面。
    func items(bones: inout [Museum3DMatrix]) -> [Museum3DItem] {
        let base = Museum3DPlan.z(ofHall: hall)
        var made: [Museum3DItem] = []
        for one in guests {
            let spot = Self.path(one.way)
            let at = SIMD3<Float>(spot.x, 0.02, base + spot.z + one.aside + one.lean)
            made.append(item(one, at: Museum3DMatrix.move(at).then(.turn(y: one.face)), isStaff: false, bones: &bones))
        }
        if let one = staff {
            let swing = time * 0.16 + one.shift
            let going = cos(swing)
            let face: Float = abs(going) > 0.25 ? (going > 0 ? -Float.pi / 2 : Float.pi / 2) : Float.pi
            let x = Museum3DPlan.hallWidth / 2 + Museum3DPlan.staffWidth * 0.5 - 0.1
            let at = SIMD3<Float>(x, 0.02, base + sin(swing) * 4.2)
            made.append(item(one, at: Museum3DMatrix.move(at).then(.turn(y: face)), isStaff: true, bones: &bones))
        }
        return made
    }

    /// 骨頭的順序：身體、兩手、兩腳、手上的東西。
    private func item(
        _ one: Walker, at place: Museum3DMatrix, isStaff: Bool, bones: inout [Museum3DMatrix]
    ) -> Museum3DItem {
        let person = one.person
        let step = sin(one.phase) * one.going
        let number = Float(one.number)
        let breath = sin(time * 2.2 + number) * (1 - one.going)
        let bob = abs(cos(one.phase)) * one.going * 0.025
        let rig = Museum3DMatrix.move(SIMD3(0, bob, 0)).then(.turn(x: step * 0.035))
        // 攝影的人停下來會雙手扶相機；拿東西的手抬起來一點。
        let pose: Float = !isStaff && kind == .photo ? 1.2 * (1 - one.going) : 0
        let holds = person.hand != nil
        let raised: Float = isStaff ? 0.12 : 1
        let first: Float = holds ? raised - step * 0.12 : pose - step * 0.55
        func arm(_ side: Float, _ turn: Float) -> Museum3DMatrix {
            rig.then(.move(SIMD3(0, person.arm.x, person.arm.y * side)))
                .then(.turn(y: pose * 0.2 * side)).then(.turn(z: turn))
        }
        func leg(_ side: Float) -> Museum3DMatrix {
            rig.then(.move(SIMD3(0, person.leg.x, person.leg.y * side))).then(.turn(z: step * 0.62 * side))
        }
        let hand = arm(1, first)
        var item = Museum3DItem(Museum3DModel.Part(mesh: person.mesh), at: place)
        item.bones = bones.count
        bones.append(rig.then(.grow(SIMD3(1, 1 + breath * 0.008, 1))))
        bones.append(hand)
        bones.append(arm(-1, pose + step * 0.55))
        bones.append(leg(1))
        bones.append(leg(-1))
        if let palm = person.hand {
            let forth: Float = sin(time * 1.6 + number) * 0.05
            let level: Float = sin(time * 1.3 + number) * 0.06 - first
            bones.append(hand.then(.move(palm)).then(.turn(x: forth)).then(.turn(z: level)))
        } else {
            bones.append(rig)
        }
        return item
    }
}
