import Foundation

/// 一個館裡的客人和館員。照草稿 world.js 的 crowd、walk 和 creatures.js 的 walk。
struct Museum3DCrowd {
    private struct Walker {
        let person: Museum3DModel.Person
        let number: Int
        /// 這一批的第幾個、哪一種客人。館員用不到。
        let order: Int
        let kind: MuseumGuest
        let pace: Float
        /// 左右錯開一點，不要排成一條線。
        let aside: Float
        let shift: Float
        /// 走到哪裡了。小於 0 是還在門外排隊。
        var way: Float
        var face: Float
        var rest: Float = 0
        var looksAt: Float?
        var lean: Float = 0
        var phase: Float
        var going: Float = 0
        /// 多大，在門口出現和離開時才不是 1。整個人一起變，不壓扁。
        var grow: Float = 1
        /// 要離開的往哪邊走：1 照原來的方向，-1 掉頭。
        var out: Float = 1
        /// 有缸在注水：再幾秒停下來、還要看幾秒、缸在哪裡（x、z，從這館的中間算）。
        var notices: Float = 0
        var watches: Float = 0
        var watchAt = SIMD2<Float>(0, 0)
        /// 幾秒內不再停下來看注水，一直蓋缸也不會站著不走。
        var tired: Float = 0
    }

    // 客人沿ㄈ字走道走。
    private static let lane: Float = 1.45
    private static let left: Float = -8.6
    private static let right: Float = 6
    private static let long = right - left
    /// 出口：靠自己這排走到底。
    private static let gate = long * 2 + lane * 2
    /// 走一圈，最後一段在門外轉身走回入口。
    private static let loop = gate + lane * 2
    // 新來的一個跟一個進門，隔多遠；一對的靠近一點。
    private static let gap: Float = 1.1
    private static let pairGap: Float = 0.55
    // 要離開的走快幾倍，在門口幾秒出現、幾秒不見。
    private static let hurry: Float = 1.8
    private static let fading: Float = 0.3
    // 看注水：多近才看、離門口多遠才停（不擋住剛進門的）。
    private static let sight: Float = 3.9
    private static let doorway: Float = 1.2
    // 第幾秒轉頭、看到第幾秒，後面的人各晚一點；看完至少走幾秒才會再停。
    private static let noticing: Float = 0.32
    private static let noticeGap: Float = 0.07
    private static let watching: Float = 3.2
    private static let watchGap: Float = 0.25
    private static let moving: Float = 5
    static let bones = 6

    let hall: Int
    private var kind: MuseumGuest
    private var guests: [Walker] = []
    /// 正要走出去的。
    private var leavers: [Walker] = []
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

    /// 換成這種客人、這麼多個。moves：多的從門口走進來，少的走到門口才離開。不演就直接站在走道上。
    mutating func gather(_ kind: MuseumGuest, count: Int, model: Museum3DModel, moves: Bool) {
        let stays = kind == self.kind ? min(count, guests.count) : 0
        if moves { leavers += guests.dropFirst(stays).filter { $0.grow > 0 }.map { Self.leaving($0) } }
        guests = Array(guests.prefix(stays))
        self.kind = kind
        if let looks = model.people[kind.rawValue] {
            while guests.count < count {
                let order = guests.count
                if !moves {
                    guests.append(Self.guest(order, kind, looks))
                } else if let index = leavers.firstIndex(where: { $0.kind == kind && $0.order == order }) {
                    // 還沒走出去就又要他了。
                    guests.append(leavers.remove(at: index))
                } else {
                    guests.append(coming(Self.guest(order, kind, looks)))
                }
            }
        }
        if staff == nil, let looks = model.people["staff"] {
            let number = hall % looks.count
            staff = Walker(
                person: looks[number], number: number, order: 0, kind: kind, pace: 0, aside: 0,
                shift: Float(hall), way: 0, face: 0, phase: Float(number) * 1.7
            )
        }
    }

    /// 排在門外最後面。
    private func coming(_ guest: Walker) -> Walker {
        var one = guest
        let last = guests.map(\.way).min() ?? 1
        let isSecond = one.kind == .date && one.order % 2 == 1
        // 剛進門的那一個也要隔開。
        one.way = min(0, last - (isSecond ? Self.pairGap : Self.gap))
        one.face = Self.path(one.way).face
        one.grow = 0
        return one
    }

    /// 走近的那一邊出去。
    private static func leaving(_ guest: Walker) -> Walker {
        var one = guest
        one.rest = 0
        one.looksAt = nil
        one.notices = 0
        one.watches = 0
        one.out = one.way < gate - one.way ? -1 : 1
        return one
    }

    /// 直接到結果：要走的不見，還在門外的站到走道上。
    mutating func settle() {
        leavers = []
        for index in guests.indices {
            if guests[index].way < 0 {
                guests[index].way = Self.start(guests[index].order, guests[index].kind)
                guests[index].face = Self.path(guests[index].way).face
            }
            guests[index].grow = 1
            if guests[index].watches > 0 { guests[index].looksAt = nil }
            guests[index].notices = 0
            guests[index].watches = 0
            guests[index].tired = 0
        }
    }

    /// 第 column 個缸位在注水：同一條走道上靠近的停下來轉頭看，看完繼續走。
    /// 門外排隊的、要離開的、剛看過的不管。
    mutating func watch(_ column: Int) {
        let tank = Museum3DPlan.spot(column, tank: nil)
        for index in guests.indices {
            var one = guests[index]
            guard one.tired <= 0, one.way >= Self.doorway, one.way < Self.gate else { continue }
            let spot = Self.path(one.way)
            let dx: Float = tank.x - spot.x, dz: Float = tank.z - spot.z
            guard spot.z * tank.z > 0, dx * dx + dz * dz < Self.sight * Self.sight else { continue }
            // 一對的一起看、一起走。
            let late = Float((one.kind == .date ? one.order / 2 : one.order) % 5)
            one.notices = Self.noticing + late * Self.noticeGap
            one.watches = Self.watching + late * Self.watchGap - one.notices
            one.watchAt = SIMD2(tank.x, tank.z)
            one.tired = one.notices + one.watches + Self.moving
            guests[index] = one
        }
    }

    /// 現在停在走道上看注水的有幾個。
    var watchers: Int { guests.filter { $0.watches > 0 && $0.notices <= 0 }.count }

    /// 第一次看到的時候，第 k 個站在走道的哪裡。門外不站人。
    private static func start(_ k: Int, _ kind: MuseumGuest) -> Float {
        let isPair = kind == .date
        let behind: Float = isPair ? Float(k % 2) * 0.55 : 0
        let step: Float = Float(isPair ? k / 2 : k) * gate * 0.381 + behind
        return step.truncatingRemainder(dividingBy: gate)
    }

    private static func guest(_ k: Int, _ kind: MuseumGuest, _ looks: [Museum3DModel.Person]) -> Walker {
        let isPair = kind == .date
        let way = start(k, kind)
        let number = k % looks.count
        let pace: Float = isPair ? 0.72 : 0.62 + Float(k * 7 % 5) * 0.07
        let aside: Float = isPair ? 0 : Float(k % 3 - 1) * 0.26
        return Walker(
            person: looks[number], number: number, order: k, kind: kind, pace: pace, aside: aside,
            shift: Float(k) * 1.3, way: way, face: path(way).face, phase: Float(number) * 1.7
        )
    }

    /// 門外排隊的在入口再過去的直線上，超過一圈的接著下一圈。
    private static func path(_ way: Float) -> (x: Float, z: Float, face: Float) {
        let t = way < loop ? way : way - loop
        if t < long { return (left + t, -lane, 0) }
        if t < long + lane * 2 { return (right, t - long - lane, -Float.pi / 2) }
        if t < gate { return (right - (t - long - lane * 2), lane, .pi) }
        return (left, lane - (t - gate), Float.pi / 2)
    }

    /// 過 dt 秒。hasFish 是這館六個缸位有沒有魚，star 是招牌在這館的第幾個。
    mutating func step(_ dt: Float, hasFish: [Bool], star: Int?) {
        time += dt
        for index in guests.indices {
            var one = guests[index]
            walk(&one, dt, hasFish: hasFish, star: star)
            guests[index] = one
        }
        for index in leavers.indices {
            var one = leavers[index]
            walkOut(&one, dt)
            leavers[index] = one
        }
        leavers.removeAll { $0.grow <= 0 }
        if var one = staff {
            stride(&one, dt, going: abs(cos(time * 0.16 + one.shift)) > 0.25, pace: 8.5)
            staff = one
        }
    }

    private func walk(_ one: inout Walker, _ dt: Float, hasFish: [Bool], star: Int?) {
        one.tired = max(0, one.tired - dt)
        if one.watches > 0, one.notices > 0 { one.notices -= dt }
        if one.watches > 0, one.notices <= 0 {
            one.watches -= dt
            one.rest = 0
            let here = Self.path(one.way)
            let dz: Float = one.watchAt.y - (here.z + one.aside + one.lean)
            one.looksAt = atan2(-dz, one.watchAt.x - here.x)
        } else if one.rest > 0 {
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
            if one.way >= Self.loop { one.way -= Self.loop }
        }
        if one.way >= 0 { one.grow = min(1, one.grow + dt / Self.fading) }
        let spot = Self.path(one.way)
        one.face += museum3DTurn(from: one.face, to: one.looksAt ?? spot.face) * min(1, dt * 7)
        let side: Float = one.looksAt == nil ? 0 : (spot.z < 0 ? -0.3 : 0.3)
        one.lean += (side - one.lean) * min(1, dt * 3)
        stride(&one, dt, going: one.looksAt == nil, pace: Self.steps(one.kind))
    }

    /// 一步踩多快。
    private static func steps(_ kind: MuseumGuest) -> Float { kind == .school ? 11 : 8.5 }

    /// 走到門口，出了門就不見。
    private func walkOut(_ one: inout Walker, _ dt: Float) {
        one.way += one.out * one.pace * Self.hurry * dt
        let isOut = one.out > 0 ? one.way >= Self.gate : one.way <= 0
        if isOut { one.grow = max(0, one.grow - dt / Self.fading) }
        let ahead = Self.path(one.way).face + (one.out > 0 ? 0 : Float.pi)
        one.face += museum3DTurn(from: one.face, to: ahead) * min(1, dt * 7)
        one.lean += (0 - one.lean) * min(1, dt * 3)
        stride(&one, dt, going: true, pace: Self.steps(one.kind) * Self.hurry)
    }

    private func stride(_ one: inout Walker, _ dt: Float, going: Bool, pace: Float) {
        one.going += ((going ? 1 : 0) - one.going) * min(1, dt * 9)
        one.phase += dt * pace * one.going
    }

    // MARK: 給人畫

    /// 館員在後場來回走：只走過濾設備那一半（z 從 -4.6 到 -0.6），不進空地。
    static let staffMiddle: Float = -2.6
    static let staffReach: Float = 2

    /// 骨頭接在 bones 後面。
    func items(bones: inout [Museum3DMatrix]) -> [Museum3DItem] {
        let base = Museum3DPlan.z(ofHall: hall)
        var made: [Museum3DItem] = []
        for one in guests + leavers where one.grow > 0 {
            let spot = Self.path(one.way)
            let at = SIMD3<Float>(spot.x, 0.02, base + spot.z + one.aside + one.lean)
            var place = Museum3DMatrix.move(at).then(.turn(y: one.face))
            if one.grow < 1 { place = place.then(.grow(SIMD3(one.grow, one.grow, one.grow))) }
            made.append(item(one, at: place, isStaff: false, bones: &bones))
        }
        if let one = staff {
            let swing = time * 0.16 + one.shift
            let going = cos(swing)
            let face: Float = abs(going) > 0.25 ? (going > 0 ? -Float.pi / 2 : Float.pi / 2) : Float.pi
            let x = Museum3DPlan.hallWidth / 2 + Museum3DPlan.staffWidth * 0.5 - 0.1
            let at = SIMD3<Float>(x, 0.02, base + Self.staffMiddle + sin(swing) * Self.staffReach)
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
        let pose: Float = !isStaff && one.kind == .photo ? 1.2 * (1 - one.going) : 0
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
