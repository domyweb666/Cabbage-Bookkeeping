import Foundation

// 缸變了的過場：空缸放下來、注水，造景落下來、收上去、換位置，整缸變大、搬家，魚落水、出水，水面的一圈水紋。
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

    // 新蓋：空缸從多高放下來、幾秒放好。
    static let lowering: Float = 0.32
    private static let hung: Float = 0.55
    // 注水，都從動工那一刻算：第幾秒滿、第幾秒水面不晃了。
    static let filling: Float = 1.2
    static let calming: Float = 1.7
    // 變大時水先退幾秒、最多退到幾成（魚泡不到就少退一點）。
    private static let draining: Float = 0.5
    private static let shallow: Float = 0.5
    // 第一條魚第幾秒跳，水剛滿時碰到水面；後面的一條隔多久。
    static let entering: Float = 0.8
    static let following: Float = 0.12
    /// 水的底，在沙子下面一點點。
    static let basin: Float = 0.12
    /// 魚的背離水面多遠。
    static let below: Float = 0.09
    /// 造景露出水面多高、水滿以後一秒再多露多少。
    private static let peek: Float = 0.03
    private static let reveal: Float = 3
    // 水面：晃多斜、多快、多快晃起來和停下來。
    private static let sloshing: Float = 0.02
    private static let sloshPace: Float = 13
    private static let sloshEase: Float = 6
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

    /// 水滿、缸也長好的時候，水面多高。
    var waterline: Float { size.y - 0.07 }

    // MARK: 注水

    /// 缸現在這麼大，水滿的話水面多高。
    var full: Float { room.y - 0.07 }

    /// 水面現在多高。
    var level: Float {
        let fill = self.fill
        return fill < 1 ? Self.basin + (full - Self.basin) * fill : full
    }

    /// 幾成滿。新蓋的從零加到滿；變大的先退一點再補滿。
    var fill: Float {
        guard poured < Self.filling else { return 1 }
        let low: Float = pourFrom + (pourLow - pourFrom) * museum3DSmooth(poured / Self.draining)
        let k = museum3DSmooth((poured - refills) / (Self.filling - refills))
        return min(1, low + (1 - low) * k)
    }

    /// 水還在加，或是滿了還在晃。
    var isPouring: Bool { poured < Self.calming }

    /// 空缸還沒放到地上。
    var isLowering: Bool { age < Self.lowering }

    /// 空缸離地多高。
    private var hover: Float {
        let left: Float = 1 - min(1, age / Self.lowering)
        return Self.hung * left * left * left
    }

    /// 造景露到多高（從缸底算）。nil 是不用藏。
    var cut: Float? {
        guard isCut, isPouring else { return nil }
        let more: Float = Self.reveal * max(0, poured - Self.filling)
        return level + Self.peek * min(1, fill * 10) + more
    }

    /// 玻璃反光：快滿了才慢慢出來。
    var shine: Float { min(1, max(0, (fill - 0.75) * 4)) }

    /// 水要怎麼從擺好的樣子變成現在這麼高。水體從底往上拉，水面整片升降、微微晃。沒水是 nil。
    func waterPlace(isBody: Bool, _ swell: SIMD3<Float>) -> Museum3DMatrix? {
        let deep: Float = level - Self.basin
        guard deep > 0.005 else { return nil }
        if isBody {
            let tall: Float = deep / (waterline - Self.basin)
            return Museum3DMatrix.move(SIMD3(0, Self.basin, 0)).then(.grow(SIMD3(swell.x, tall, swell.z)))
                .then(.move(SIMD3(0, 0 - Self.basin, 0)))
        }
        let tip: Float = sin(time * Self.sloshPace) * Self.sloshing * slosh
        return Museum3DMatrix.move(SIMD3(0, level, 0)).then(.turn(z: tip)).then(.grow(SIMD3(swell.x, 1, swell.z)))
            .then(.move(SIMD3(0, 0 - waterline, 0)))
    }

    /// 新蓋的：空缸放下來，注水，滿了魚才一條一條跳進來。
    func build() {
        age = 0
        poured = 0
        pourFrom = 0
        pourLow = 0
        refills = Self.lowering
        slosh = 0
        isCut = true
        for index in swimmers.indices {
            var fish = swimmers[index]
            hold(&fish)
            fish.wait = Self.entering + Float(index) * Self.following
            swimmers[index] = fish
        }
    }

    /// 變大：從現在的水位先退一點，再補滿。還沒跳進來的魚重新等。
    private func pourAgain() {
        let now = fill
        if poured >= Self.filling { isCut = false }
        pourFrom = now
        pourLow = min(now, shallowest)
        refills = pourLow < now ? Self.draining : Self.lowering
        poured = 0
        var line = 0
        for index in swimmers.indices where swimmers[index].wait > 0 {
            swimmers[index].wait = max(swimmers[index].wait, Self.entering + Float(line) * Self.following)
            line += 1
        }
    }

    /// 最淺可以退到幾成：每條魚都還在水裡，也不會被壓進石頭。
    private var shallowest: Float {
        var need: Float = waterline * Self.shallow
        for fish in swimmers where fish.wait <= 0 {
            var low = Self.ground
            if !fish.body.crawls {
                // 水淺的時候魚還會往前游，前面一段路上的石頭都要算。
                var ground = under(fish, fish.at.x, fish.at.z, fish.angle)
                for ahead in [Float(0.3), 0.6] {
                    let x: Float = fish.at.x + cos(fish.angle) * ahead
                    let z: Float = fish.at.z - sin(fish.angle) * ahead
                    ground = max(ground, under(fish, x, z, fish.angle))
                }
                low = ground + 0.05 + fish.ext.z
            }
            need = max(need, low + fish.ext.w + Self.below)
        }
        return min(1, max(0, (need - Self.basin) / (waterline - Self.basin)))
    }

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
            if size != was { pourAgain() }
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
                prop.drop(from: level)
                splash(prop.anchor.x, prop.anchor.z)
            }
            made.append(prop)
        }
        props = made
        guard moves else { return }
        for var prop in left {
            prop.lift(to: level)
            lifts.append(prop)
        }
    }

    /// 離新的缸位還有 offset 那麼遠，提到 height 高搬過去。
    func travel(from offset: SIMD3<Float>, height: Float) {
        away = offset
        carry = max(height, offset.y)
        travelled = 0
        // 還沒放到地上就被搬走，那一點高度已經算在 offset 裡。
        age = Self.lowering
    }

    var isTravelling: Bool { travelled < Self.travelling }

    /// 現在離自己的缸位多遠。搬家先提起來，再過去，最後放下；新蓋的只有離地多高。
    var offset: SIMD3<Float> {
        guard isTravelling else { return SIMD3(0, hover, 0) }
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
        age = min(Self.lowering, age + dt)
        poured = min(Self.calming, poured + dt)
        if isPouring {
            let want: Float = poured > refills && poured < Self.filling ? 1 : 0
            slosh += (want - slosh) * min(1, dt * Self.sloshEase)
        } else {
            slosh = 0
            isCut = false
        }
        swelled = min(Self.growing, swelled + dt)
        travelled = min(Self.travelling, travelled + dt)
        for index in props.indices { props[index].age = min(props[index].takes, props[index].age + dt) }
        for index in lifts.indices { lifts[index].age += dt }
        lifts.removeAll { $0.isDone }
        for index in ripples.indices { ripples[index].age += dt }
        ripples.removeAll { $0.age >= Self.rippling }
        let isLaid = swelled >= Self.growing && poured >= Self.filling
        if isStirred, isLaid, props.allSatisfy(\.isDone) { isStirred = false }
    }

    /// 過場全部直接到結果。停住、減少動態、低耗電都走這裡。
    public func settle() {
        age = Self.lowering
        poured = Self.calming
        slosh = 0
        isCut = false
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
        fish.wait = 0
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

    /// 擺到水面上面，等著落下來。照滿的水面算，碰到水時剛好滿。
    func hold(_ fish: inout Swimmer) {
        fish.at.y = full + Self.above + fish.ext.z
        fish.grow = 0
        fish.speed = 0
        fish.rise = 0
        fish.tilt = 0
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
        let was = fish.at.y, level = self.level
        if was > level {
            fish.rise = max(-Self.fastest, fish.rise - Self.gravity * dt)
        } else {
            let want: Float = crawls ? min(Self.sinking, (was - bottom) * 2.2 + Self.landing) : Self.plunge
            fish.rise += (-want - fish.rise) * min(1, dt * Self.drag)
        }
        fish.at.y = was + fish.rise * dt
        if was > level, fish.at.y <= level { splash(fish.at.x, fish.at.z) }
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
        let level = self.level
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
            if was < level, fish.at.y >= level { splash(fish.at.x, fish.at.z) }
            if fish.at.y >= level { fish.grow = max(0, fish.grow - dt / Self.vanishing) }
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
            let at = SIMD3<Float>(ripple.x, level + Self.skim, ripple.z)
            return Museum3DItem(part, at: place.then(.move(at)).then(.grow(SIMD3(wide, 1, wide))))
        }
    }
}
