import Foundation

// 缸變了的過場：造景落下來、收上去、換位置，整缸變大、搬家，魚落水、出水，水面的一圈水紋。
// 結果當下就成立，這裡只管從本來的樣子走到新的樣子。settle 直接到結果。

extension Museum3DTank {
    /// 離家多遠：挪開多少、轉多少、多大。全部是零、一就是擺好了。
    struct Pose: Equatable {
        var shift = SIMD3<Float>(0, 0, 0)
        var turn: Float = 0
        var grow: Float = 1
    }

    /// 後來擺進去的一件：沉船或造景。
    struct Prop {
        /// 沉船是 ship，其他是 Decor.id。同一種一缸只有一個，拿來認是不是同一件。
        let id: String
        /// 模型檔裡的名字，哪一級、哪一排、第幾個位置都在裡面。
        let name: String
        let items: [Museum3DItem]
        let bump: Museum3DModel.Bump?
        /// 底下的中間、朝哪邊、多大。
        let anchor: SIMD3<Float>
        let yaw: Float
        let scale: Float
        var from = Pose()
        var to = Pose()
        var age: Float = 0
        /// 整段幾秒，大小變好幾秒。零是已經擺好。
        var takes: Float = 0
        var sizing: Float = 0

        init(_ id: String, name: String, model: Museum3DModel) {
            self.id = id
            self.name = name
            items = (model.groups[name] ?? []).map { part in
                var item = Museum3DItem(part, at: .identity)
                item.inTank = true
                return item
            }
            bump = model.bumps[name]
            let place = items.first?.place ?? .identity
            anchor = SIMD3(place.w.x, place.w.y, place.w.z)
            yaw = atan2(-place.x.z, place.x.x)
            let long: Float = place.x.x * place.x.x + place.x.y * place.x.y + place.x.z * place.x.z
            scale = max(1e-3, long.squareRoot())
        }

        var isDone: Bool { age >= takes }

        var pose: Pose {
            guard !isDone else { return to }
            let k = museum3DSmooth(age / takes)
            let g = museum3DSmooth(age / max(1e-3, sizing))
            let shift: SIMD3<Float> = from.shift + (to.shift - from.shift) * k
            let turn: Float = from.turn + (to.turn - from.turn) * k
            let grow: Float = from.grow + (to.grow - from.grow) * g
            return Pose(shift: shift, turn: turn, grow: grow)
        }

        /// 現在要畫的。
        var shown: [Museum3DItem] {
            let pose = self.pose
            guard pose != Pose() else { return items }
            let size = SIMD3<Float>(pose.grow, pose.grow, pose.grow)
            let place = Museum3DMatrix.move(anchor + pose.shift).then(.turn(y: pose.turn)).then(.grow(size))
                .then(.move(SIMD3<Float>(0, 0, 0) - anchor))
            return items.map { item in
                var item = item
                item.place = place * item.place
                return item
            }
        }

        /// 接著 old 現在的樣子，走到自己的位置。
        mutating func follow(_ old: Prop) {
            if name == old.name, old.to == Pose() {
                from = old.from
                age = old.age
                takes = old.takes
                sizing = old.sizing
                return
            }
            let now = old.pose
            from = Pose(
                shift: old.anchor + now.shift - anchor, turn: museum3DTurn(from: yaw, to: old.yaw + now.turn),
                grow: now.grow * old.scale / scale
            )
            to = Pose()
            age = 0
            takes = Museum3DTank.growing
            sizing = Museum3DTank.growing
        }

        /// 從水面落下來。height 是水面多高。
        mutating func drop(from height: Float) {
            from = Pose(shift: SIMD3(0, height - anchor.y, 0), turn: 0, grow: 0)
            to = Pose()
            age = 0
            takes = Museum3DTank.dropping
            sizing = Museum3DTank.appearing
        }

        /// 往水面收上去，越來越小。
        mutating func lift(to height: Float) {
            let now = pose
            from = now
            to = Pose(shift: SIMD3(now.shift.x, height - anchor.y, now.shift.z), turn: now.turn, grow: 0)
            age = 0
            takes = Museum3DTank.lifting
            sizing = Museum3DTank.lifting
        }
    }

    /// 水面的一圈水紋，越來越大、越來越淡。
    struct Ripple {
        let x: Float
        let z: Float
        let reach: Float
        var age: Float = 0
    }

    // 造景：落下來、收上去幾秒，剛出現時幾秒變成原來的大小。
    static let dropping: Float = 0.9
    static let lifting: Float = 0.36
    static let appearing: Float = 0.16
    // 搬家：整段幾秒，前後各多少比例用來提起來、放下去。
    static let travelling: Float = 1.6
    private static let lifted: Float = 0.3
    // 魚落水：從水面上多高開始、掉多快、進水後慢到多少、慢下來多快。
    private static let above: Float = 0.3
    private static let gravity: Float = 5
    private static let fastest: Float = 1.3
    private static let plunge: Float = 0.45
    private static let drag: Float = 6
    // 爬的沉到底：快到底時照剩下多高放慢，最慢也有 landing。
    private static let sinking: Float = 0.5
    private static let landing: Float = 0.06
    // 魚離開：往上多快、多快加到那麼快，出水後幾秒變不見。
    private static let leaving: Float = 1.4
    private static let hurrying: Float = 4
    private static let vanishing: Float = 0.25
    // 水紋：幾秒、最大多寬、最淡最濃、比水面高一點點才不會疊在一起閃。
    private static let rippling: Float = 0.6
    private static let widest: Float = 0.5
    private static let faint: Float = 0.6
    private static let skim: Float = 0.012

    /// 水面多高。
    var waterline: Float { size.y - 0.07 }

    // MARK: 換樣子

    /// 換成這個樣子，搬到第 site 個缸位。魚和還在的造景留在原地，只有變的那幾樣會動。
    func change(to tank: MuseumTank, site: Int) {
        let next = Self.shape(of: tank, site: site)
        self.site = site
        if next != shape {
            let was = size, now = swell
            shape = next
            size = Museum3DPlan.sizes[next.level]
            if size != was {
                swollenFrom = now * was / size
                swelled = 0
            }
            layBase()
            layProps(moves: true)
            isStirred = true
        }
        stock(tank.fish, moves: true)
    }

    /// 擺進去的東西每缸都一樣放，不跟著左右翻。
    func layProps(moves: Bool) {
        let key = "\(shape.level)/\(shape.isBack ? "back" : "front")"
        var wanted: [(id: String, name: String)] = shape.hasShip ? [(id: "ship", name: "ship/\(key)")] : []
        for (spot, id) in shape.decor.enumerated() { wanted.append((id: id, name: "decor/\(id)/\(key)/\(spot)")) }
        var left = props
        var made: [Prop] = []
        for one in wanted {
            var prop = Prop(one.id, name: one.name, model: model)
            if let index = left.firstIndex(where: { $0.id == one.id }) {
                prop.follow(left.remove(at: index))
            } else if let index = lifts.firstIndex(where: { $0.id == one.id }) {
                // 還在收上去就又放回來。
                prop.follow(lifts.remove(at: index))
            } else if moves {
                prop.drop(from: waterline)
                splash(prop.anchor.x, prop.anchor.z)
            }
            made.append(prop)
        }
        props = made
        guard moves else { return }
        for var prop in left {
            prop.lift(to: waterline)
            lifts.append(prop)
        }
    }

    /// 離新的缸位還有 offset 那麼遠，提到 height 高搬過去。
    func travel(from offset: SIMD3<Float>, height: Float) {
        away = offset
        carry = max(height, offset.y)
        travelled = 0
    }

    var isTravelling: Bool { travelled < Self.travelling }

    /// 現在離自己的缸位多遠。先提起來，再過去，最後放下。
    var offset: SIMD3<Float> {
        guard isTravelling else { return SIMD3(0, 0, 0) }
        let k = travelled / Self.travelling
        let up = museum3DSmooth(k / Self.lifted)
        let across = museum3DSmooth((k - Self.lifted) / (1 - 2 * Self.lifted))
        let down = museum3DSmooth((k - 1 + Self.lifted) / Self.lifted)
        let y: Float = (away.y + (carry - away.y) * up) * (1 - down)
        return SIMD3(away.x * (1 - across), y, away.z * (1 - across))
    }

    /// 變大的時候，現在是新尺寸的幾倍。
    var swell: SIMD3<Float> {
        guard swelled < Self.growing else { return SIMD3(1, 1, 1) }
        let k = Self.spring(swelled / Self.growing)
        return swollenFrom + (SIMD3<Float>(1, 1, 1) - swollenFrom) * k
    }

    /// 魚現在可以用的大小：還沒長到的地方不能去。
    var room: SIMD3<Float> {
        let now = swell
        return SIMD3(size.x * min(1, now.x), size.y * min(1, now.y), size.z * min(1, now.z))
    }

    /// 過場往前走 dt 秒。
    func pass(_ dt: Float) {
        age = min(Self.growing, age + dt)
        swelled = min(Self.growing, swelled + dt)
        travelled = min(Self.travelling, travelled + dt)
        for index in props.indices { props[index].age = min(props[index].takes, props[index].age + dt) }
        for index in lifts.indices { lifts[index].age += dt }
        lifts.removeAll { $0.isDone }
        for index in ripples.indices { ripples[index].age += dt }
        ripples.removeAll { $0.age >= Self.rippling }
        if isStirred, swelled >= Self.growing, props.allSatisfy(\.isDone) { isStirred = false }
    }

    /// 過場全部直接到結果。停住、減少動態、低耗電都走這裡。
    public func settle() {
        age = Self.growing
        swelled = Self.growing
        travelled = Self.travelling
        for index in props.indices { props[index].age = props[index].takes }
        lifts = []
        leavers = []
        ripples = []
        for index in swimmers.indices {
            var fish = swimmers[index]
            calm(&fish)
            swimmers[index] = fish
        }
        isStirred = false
    }

    /// 這條魚直接到結果。缸底剛變過的話，被石頭、造景蓋住的要讓開。
    private func calm(_ fish: inout Swimmer) {
        fish.grow = 1
        fish.greets = 0
        let ground = under(fish, fish.at.x, fish.at.z, fish.angle)
        let high = ceiling(fish)
        let low: Float = ground + 0.05 + fish.ext.z
        let crawls = fish.body.crawls
        let isStuck = crawls ? ground > 0.3 : low > high
        if isStirred, isStuck {
            fish.at = goal(&fish, isFirst: true)
            stayInside(&fish)
        } else if fish.isFalling {
            fish.at.y = crawls ? Self.ground : min(high, max(low, fish.to.y))
        } else if isStirred, !crawls {
            fish.at.y = min(high, max(low, fish.at.y))
        }
        if fish.isFalling || isStirred {
            fish.rise = 0
            fish.tilt = 0
        }
        fish.isFalling = false
    }

    // MARK: 魚落水、出水

    /// 擺到水面上面，等著落下來。
    func hold(_ fish: inout Swimmer) {
        fish.at.y = waterline + Self.above + fish.ext.z
        fish.grow = 0
        fish.speed = 0
        fish.isFalling = true
    }

    /// 正要離開的又回來了：從現在的地方接下去。
    func comeBack(_ fish: inout Swimmer) {
        fish.isFalling = fish.at.y > (fish.body.crawls ? Self.ground : ceiling(fish))
    }

    /// 落下來。會游的一進到游得到的高度就換自己游，爬的慢慢沉到底。
    func fall(_ fish: inout Swimmer, _ dt: Float) {
        let crawls = fish.body.crawls
        let bottom = crawls ? Self.ground : ceiling(fish)
        let was = fish.at.y
        if was > waterline {
            fish.rise = max(-Self.fastest, fish.rise - Self.gravity * dt)
        } else {
            let want: Float = crawls ? min(Self.sinking, (was - bottom) * 2.2 + Self.landing) : Self.plunge
            fish.rise += (-want - fish.rise) * min(1, dt * Self.drag)
        }
        fish.at.y = was + fish.rise * dt
        if was > waterline, fish.at.y <= waterline { splash(fish.at.x, fish.at.z) }
        if !crawls { fish.tilt = Self.tilt(fish.rise) }
        guard fish.at.y <= bottom else { return }
        fish.isFalling = false
        if crawls {
            fish.at.y = bottom
            fish.rise = 0
        }
    }

    /// 要離開的往上游，出了水面就變小、不見。
    func leave(_ dt: Float) {
        guard !leavers.isEmpty else { return }
        for index in leavers.indices {
            var fish = leavers[index]
            let was = fish.at.y
            fish.rise += (Self.leaving - fish.rise) * min(1, dt * Self.hurrying)
            fish.speed += (0.12 - fish.speed) * min(1, dt * 2)
            fish.at.x += cos(fish.angle) * fish.speed * dt
            fish.at.z -= sin(fish.angle) * fish.speed * dt
            stayInside(&fish)
            fish.at.y = was + fish.rise * dt
            if !fish.body.crawls { fish.tilt = Self.tilt(fish.rise) }
            if was < waterline, fish.at.y >= waterline { splash(fish.at.x, fish.at.z) }
            if fish.at.y >= waterline { fish.grow = max(0, fish.grow - dt / Self.vanishing) }
            beat(&fish, dt)
            leavers[index] = fish
        }
        leavers.removeAll { $0.grow <= 0 }
    }

    // MARK: 水紋

    /// 水面這裡起一圈水紋，不會超出玻璃。
    private func splash(_ x: Float, _ z: Float) {
        let wide: Float = size.x / 2 - abs(x) - 0.05
        let deep: Float = size.z / 2 - abs(z) - 0.05
        let reach = min(Self.widest, min(wide, deep))
        guard reach > 0.08 else { return }
        ripples.append(Ripple(x: x, z: z, reach: reach))
    }

    /// 水紋。借缸底那片平面，形狀在 museumFlat 裡畫，rep.x 是負的就是水紋。只有館裡畫，看魚頁不畫。
    func rippleItems(at place: Museum3DMatrix) -> [Museum3DItem] {
        guard let plane, !ripples.isEmpty else { return [] }
        return ripples.map { ripple in
            let k = min(1, ripple.age / Self.rippling)
            // 一開始散得快，後來慢下來。
            let far: Float = 1 - (1 - k) * (1 - k)
            let wide: Float = 2 * ripple.reach * (0.25 + 0.75 * far)
            var part = Museum3DModel.Part(mesh: plane)
            part.kind = .flat
            part.order = 5
            part.casts = false
            part.isClear = true
            part.rep = SIMD2(-1, 1)
            part.day = SIMD4(1, 1, 1, Self.faint * (1 - k))
            part.night = part.day
            let at = SIMD3<Float>(ripple.x, room.y - 0.07 + Self.skim, ripple.z)
            return Museum3DItem(part, at: place.then(.move(at)).then(.grow(SIMD3(wide, 1, wide))))
        }
    }
}
