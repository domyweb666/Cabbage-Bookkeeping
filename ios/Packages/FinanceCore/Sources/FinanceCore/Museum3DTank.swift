import Foundation

/// 一缸：造景、玻璃和游來游去的魚。照草稿 world.js 的 stock、spot、swim，座標從缸底中間算。
public final class Museum3DTank {
    /// 這缸長什麼樣子。跟這個一樣就不用重組，只換魚。
    struct Shape: Equatable {
        let kind: MuseumKind
        let level: Int
        let isBack: Bool
        let hasShip: Bool
        /// 沉船以外的造景，第幾個就擺第幾個位置。
        let decor: [String]
        let isFlipped: Bool
    }

    /// 一條魚。
    struct Swimmer {
        let id: String
        let body: Museum3DModel.Body
        let little: Museum3DModel.Little?
        let ext: SIMD4<Float>
        var dice: Museum3DDice
        var at = SIMD3<Float>(0, 0, 0)
        var to = SIMD3<Float>(0, 0, 0)
        var angle: Float
        var speed: Float = 0.3
        var rise: Float = 0
        var tilt: Float = 0
        var age: Float = 0
        var rest: Float = 0
        /// 每條魚錯開一點。
        let shift: Float
        var phase: Float
        var swing: Float = 0.45
        /// 多大，剛出現和要離開時才不是 1。整條一起變，不壓扁。
        var grow: Float = 1
        /// 正從水面落下來，還沒開始自己游。
        var isFalling = false
        /// 還要看著 greetAt 幾秒。
        var greets: Float = 0
        var greetAt = SIMD3<Float>(0, 0, 0)
        /// 還要等幾秒才跳進來：水還沒滿。等的時候不畫。
        var wait: Float = 0
    }

    /// 變大、造景換位置要幾秒。
    static let growing: Float = 0.48
    private static let floor: Float = 0.15
    /// 爬的貼著的高度。
    static let ground: Float = 0.16
    // 點了打招呼：幾秒、轉多快、最快一秒轉多少、往前多快、尾巴快幾倍。
    static let greeting: Float = 1.5
    private static let facing: Float = 5
    private static let spinning: Float = 2.6
    private static let hovering: Float = 0.08
    private static let wagging: Float = 1.6
    /// 模型檔裡每種造景有幾個位置：左、右、中間。
    static let decorSpots = 3
    /// 剛擺好先在心裡游一下，停住的畫面才不會有魚插在石頭裡。
    private static let warmUp = 60

    // 過場的部分在 Museum3DTankMoves.swift，那邊也要改得到，所以沒有寫 private。
    var shape: Shape
    var size: SIMD3<Float>
    let model: Museum3DModel
    var site: Int
    /// 缸本身：框、玻璃、水、缸底本來的石頭。
    private var base: [Museum3DItem] = []
    /// 缸底本來的石頭、珊瑚。
    private var bed: Museum3DModel.Bump?
    /// 一單位大的平面，水紋借來用。
    private(set) var plane: Int?
    /// 後來擺進去的：沉船、造景。
    var props: [Prop] = []
    /// 正在收上去的造景。
    var lifts: [Prop] = []
    var swimmers: [Swimmer] = []
    /// swimmers 每一條在存檔的第幾個。認不得的魚沒有畫，所以會跳號。
    private var slots: [Int] = []
    /// 正要離開的魚。不算在 swimmers 裡，點不到、也不擋路。
    var leavers: [Swimmer] = []
    var ripples: [Ripple] = []
    private var hatched = 0
    /// 剛修好的：從壞掉的樣子亮起來過了幾秒。
    var mended = Museum3DTank.mending
    /// 注水：過了幾秒、從幾成滿開始、先退到幾成、第幾秒開始往上加。
    var poured = Museum3DTank.calming
    var pourFrom: Float = 1
    var pourLow: Float = 1
    var refills: Float = 0
    /// 水面晃多大，0 是不晃。
    var slosh: Float = 0
    /// 造景還藏著，水到哪裡露到哪裡。新蓋的才會。
    var isCut = false
    /// 變大：從幾倍開始、過了幾秒。
    var swollenFrom = SIMD3<Float>(1, 1, 1)
    var swelled = Museum3DTank.growing
    /// 搬家：從多遠的地方來、提多高、過了幾秒。
    var away = SIMD3<Float>(0, 0, 0)
    var carry: Float = 0
    var travelled = Museum3DTank.travelling
    /// 缸底剛變過，魚還沒讓開。
    var isStirred = false
    private(set) var time: Float = 0

    static func shape(of tank: MuseumTank, site: Int) -> Shape {
        // 同一種缸隔一個位置就左右翻過來，看起來才不會一模一樣。
        Shape(
            kind: tank.kind, level: Museum3DPlan.level(tank), isBack: Museum3DPlan.isBack(site),
            hasShip: tank.hasShip, decor: Array(tank.decor.prefix(decorSpots)), isFlipped: site % 4 >= 2
        )
    }

    public init(_ tank: MuseumTank, site: Int, model: Museum3DModel) {
        let shape = Self.shape(of: tank, site: site)
        self.shape = shape
        self.site = site
        self.model = model
        size = Museum3DPlan.sizes[shape.level]
        layBase()
        layProps(moves: false)
        stock(tank.fish)
        for _ in 0..<Self.warmUp { swim(0.05) }
    }

    /// 照 shape 擺缸本身。
    func layBase() {
        let key = "tank/\(shape.kind.rawValue)/\(shape.level)/\(shape.isBack ? "back" : "front")"
        let draws = model.groups[key] ?? []
        let isFlipped = shape.isFlipped
        bed = model.bumps[key]
        plane = draws.first { $0.kind == .pool }?.mesh
        let mirror = Museum3DMatrix.grow(SIMD3(-1, 1, 1))
        base = draws.map { part in
            // 只有缸裡本來的石頭水草要翻，框和玻璃本來就對稱。
            let flips = isFlipped && part.kind == .lit && part.role != .trim
            var item = Museum3DItem(part, at: flips ? mirror : .identity)
            item.isFlipped = flips
            item.inTank = true
            return item
        }
    }

    /// 缸和造景現在的樣子。缸在前，造景照順序接在後面。
    var parts: [Museum3DItem] {
        let swell = self.swell
        let extra = (props + lifts).flatMap(\.shown)
        guard isPouring || swell != SIMD3<Float>(1, 1, 1) else { return base + extra }
        let cut = self.cut
        let worn = self.worn
        // 框和玻璃跟著尺寸走；石頭、水草整個一起變大，不壓扁拉長。
        let box = Museum3DMatrix.grow(swell)
        let even = min(swell.x, min(swell.y, swell.z))
        let whole = Museum3DMatrix.grow(SIMD3(even, even, even))
        var made: [Museum3DItem] = []
        for one in base {
            var item = one
            let part = one.part
            if part.kind == .water || part.role == .top {
                guard let place = waterPlace(isBody: part.kind == .water, swell) else { continue }
                item.place = place * one.place
            } else if part.kind == .lit, part.role != .trim {
                item.place = whole * one.place
                item.cut = cut
            } else {
                item.place = box * one.place
                if part.kind == .glare {
                    item.part.day.w *= shine
                    item.part.night.w *= shine
                }
                if worn > 0 { Self.wear(&item, worn) }
            }
            made.append(item)
        }
        for one in extra {
            // 罩子、亮點沒辦法切在水面，還沒滿就先不畫，免得單獨浮在空缸裡。
            if cut != nil, one.part.kind != .lit, fill < 1 { continue }
            var item = one
            item.cut = cut
            made.append(item)
        }
        return made
    }

    // MARK: 壞掉的缸

    /// 壞掉的缸借哪一種缸的框。沒有水草石頭，所以哪一種都長一樣。
    private static let wreckKind = MuseumKind.food
    // 壞掉的缸：燈不亮剩多少顏色，前面、後面的玻璃蒙多厚的灰。
    private static let unlit: Float = 0.05
    private static let dusty: Float = 0.16
    private static let dustyBehind: Float = 0.09

    /// 還沒修的缸位擺的東西：最小的缸只剩框、缸底、蒙灰裂掉的玻璃和不亮的燈，沒有水、魚、石頭水草。
    /// 座標從缸底中間算，跟 parts 一樣。
    static func wreck(isBack: Bool, model: Museum3DModel) -> [Museum3DItem] {
        let key = "tank/\(wreckKind.rawValue)/0/\(isBack ? "back" : "front")"
        return (model.groups[key] ?? []).compactMap { part -> Museum3DItem? in
            var part = part
            var worn: Float = 1
            switch part.kind {
            case .lit:
                // 石頭、背板、水草每種缸不一樣，修的時候才知道是哪一種，先不擺。
                guard part.role == .trim else { return nil }
            case .bed:
                part.a = gray(part.a)
                part.b = gray(part.b)
            case .flat:
                if part.role == .trim {
                    part.day = SIMD4(unlit, unlit, unlit, part.day.w)
                    part.night = SIMD4(unlit, unlit, unlit, part.night.w)
                    worn = 0
                } else if part.role == .glass {
                    // 靠鏡頭的兩片才畫裂痕，後面的只蒙灰，不然四片疊在一起太亂。
                    let isNear = part.order > 0
                    part.day.w = isNear ? dusty : dustyBehind
                    part.night.w = part.day.w
                    worn = isNear ? 1 : 0
                } else {
                    return nil
                }
            case .water, .glare, .pool, .tile, .sea:
                return nil
            }
            var item = Museum3DItem(part, at: .identity)
            item.worn = worn
            return item
        }
    }

    /// 顏色退成灰的，w 不動。
    private static func gray(_ color: SIMD4<Float>) -> SIMD4<Float> {
        let light: Float = color.x * 0.2126 + color.y * 0.7152 + color.z * 0.0722
        return SIMD4(light, light, light, color.w)
    }

    /// 修到一半的缸：框、缸底、前面的玻璃照破舊多少變灰，燈和地上的光慢慢亮起來。
    private static func wear(_ item: inout Museum3DItem, _ worn: Float) {
        let part = item.part
        let lit: Float = 1 - worn
        switch part.kind {
        case .lit, .bed:
            item.worn = worn
        case .flat:
            if part.role == .trim {
                let dim: Float = unlit + (1 - unlit) * lit
                item.part.day = SIMD4(part.day.x * dim, part.day.y * dim, part.day.z * dim, part.day.w)
                item.part.night = SIMD4(part.night.x * dim, part.night.y * dim, part.night.z * dim, part.night.w)
            } else if part.role == .glass, part.order > 0 {
                item.worn = worn
            }
        case .pool:
            item.part.a = SIMD4(part.a.x * lit, part.a.y * lit, part.a.z * lit, part.a.w)
        case .water, .glare, .tile, .sea:
            break
        }
    }

    /// 0 到 1，中間會超過一點再回來。
    static func spring(_ k: Float) -> Float {
        let a = k - 1
        return 1 + 2.1 * a * a * a + 1.1 * a * a
    }

    // MARK: 魚

    /// 換成這幾條。本來就在的留在原來的地方，順序照存檔。
    /// moves：新的從水面落下來、拿走的往上游出去。要一直 step 才會動，停住的時候給 false，直接是結果。
    public func stock(_ ids: [String], moves: Bool = false) {
        guard ids != swimmers.map(\.id) else {
            slots = Array(ids.indices)
            return
        }
        var left = swimmers
        var made: [Swimmer] = []
        var places: [Int] = []
        var line = swimmers.filter { $0.wait > 0 }.count
        for (place, id) in ids.enumerated() {
            if let index = left.firstIndex(where: { $0.id == id }) {
                made.append(left.remove(at: index))
            } else if moves, let index = leavers.firstIndex(where: { $0.id == id }) {
                var fish = leavers.remove(at: index)
                comeBack(&fish)
                made.append(fish)
            } else if var fish = hatch(id) {
                if moves {
                    hold(&fish)
                    if poured < Self.filling {
                        fish.wait = max(0, Self.entering - poured) + Float(line) * Self.following
                        line += 1
                    }
                }
                made.append(fish)
            } else {
                continue
            }
            places.append(place)
        }
        swimmers = made
        slots = places
        // 還沒跳進來的本來就看不到，直接拿掉。
        if moves { leavers += left.filter { $0.wait <= 0 } }
    }

    /// 看魚頁點到魚：轉過去看著 point（座標從缸底中間算），快擺幾下尾巴，一下子就回去自己游。
    /// index 是 Seen.index，也就是存檔的順序。爬的只轉身。
    public func greet(_ index: Int, toward point: SIMD3<Float>) {
        guard let place = slots.firstIndex(of: index), swimmers.indices.contains(place) else { return }
        swimmers[place].greets = Self.greeting
        swimmers[place].greetAt = point
    }

    private func hatch(_ id: String) -> Swimmer? {
        let little = model.little[id]
        // 比這一版新的存檔可能有不認得的魚，不畫。
        guard let body = model.fish[id] ?? little.flatMap({ model.bodies[$0.body] }) else { return nil }
        hatched += 1
        var dice = Museum3DDice(site * 131 + hatched * 977 + 7)
        let tall = little?.tall ?? 1
        let wide = little?.wide ?? 1
        let ext: SIMD4<Float> = body.ext * SIMD4<Float>(1, wide, tall, tall)
        let angle = dice.roll(0, 6.3), shift = dice.roll(0, 9), phase = dice.roll(0, 6.28)
        var fish = Swimmer(
            id: id, body: body, little: little, ext: ext, dice: dice, angle: angle, shift: shift, phase: phase
        )
        fish.at = goal(&fish, isFirst: true)
        stayInside(&fish)
        fish.to = goal(&fish, isFirst: false)
        return fish
    }

    /// 缸底最高到哪裡。
    private func top(_ x: Float, _ z: Float) -> Float {
        func look(_ bump: Museum3DModel.Bump, _ x: Float) -> Float {
            let column = min(bump.nx - 1, max(0, Int(((x + size.x / 2) / 0.12).rounded(.down))))
            let row = min(bump.nz - 1, max(0, Int(((z + size.z / 2) / 0.12).rounded(.down))))
            return bump.tops[row * bump.nx + column]
        }
        var high = Self.floor
        if let bed { high = max(high, look(bed, shape.isFlipped ? -x : x)) }
        for prop in props {
            if let bump = prop.bump { high = max(high, look(bump, x)) }
        }
        return high
    }

    /// 魚在這裡、朝這邊的時候，身體底下最高的東西。
    func under(_ fish: Swimmer, _ x: Float, _ z: Float, _ angle: Float) -> Float {
        let dx = cos(angle) * fish.ext.x * 0.75, dz = sin(angle) * fish.ext.x * 0.75
        return max(top(x, z), top(x + dx, z - dz), top(x - dx, z + dz))
    }

    /// 最高游到哪裡，背不會露出水面。水淺的時候跟著變低。
    func ceiling(_ fish: Swimmer) -> Float { level - Self.below - fish.ext.w }

    /// 挑下一個要去的地方，路上不要撞到石頭。
    func goal(_ fish: inout Swimmer, isFirst: Bool) -> SIMD3<Float> {
        let crawls = fish.body.crawls
        let edge = (crawls ? fish.ext.x : min(fish.ext.x, size.z * 0.36)) + 0.05
        // 水還沒滿也照滿的挑，路上再照現在的水面壓低。
        let high: Float = full - Self.below - fish.ext.w
        var best = SIMD3<Float>(0, crawls ? Self.ground : high, 0)
        var least = Float.infinity
        for _ in 0..<16 where least > 0 {
            let x = fish.dice.roll(edge - size.x / 2, size.x / 2 - edge)
            let z = fish.dice.roll(edge - size.z / 2, size.z / 2 - edge)
            let from = isFirst ? SIMD3(x, 0, z) : fish.at
            let angle = atan2(from.z - z, x - from.x)
            var last: Float = 0
            var sum: Float = 0
            for step in 0...5 {
                let k = Float(step) / 5
                let y = under(fish, from.x + (x - from.x) * k, from.z + (z - from.z) * k, angle)
                let room = crawls ? 0.3 - y : high - fish.ext.z - y
                if step > 1 || isFirst { sum += max(0, -room) }
                last = y
            }
            if sum < least {
                least = sum
                let y = crawls ? Self.ground : fish.dice.roll(max(0.3, last + 0.05) + fish.ext.z, high)
                best = SIMD3(x, crawls ? y : min(y, high), z)
            }
        }
        return best
    }

    /// 過 dt 秒。
    public func step(_ dt: Float) {
        pass(dt)
        swim(dt)
        leave(dt)
    }

    private func swim(_ dt: Float) {
        time += dt
        for index in swimmers.indices {
            var fish = swimmers[index]
            if fish.wait > 0 {
                fish.wait = max(0, fish.wait - dt)
                // 輪到了：從水面上面開始落。
                if fish.wait <= 0 { hold(&fish) }
                swimmers[index] = fish
                continue
            }
            fish.grow = min(1, fish.grow + dt / Self.appearing)
            if fish.isFalling {
                fall(&fish, dt)
            } else {
                if fish.greets > 0 { face(&fish, dt) } else { head(&fish, dt) }
                if !fish.body.crawls { giveWay(&fish, index, dt) }
                stayInside(&fish)
                if !fish.body.crawls { dive(&fish, dt) }
            }
            beat(&fish, dt)
            swimmers[index] = fish
        }
    }

    /// 轉向、往前。
    private func head(_ fish: inout Swimmer, _ dt: Float) {
        let crawls = fish.body.crawls
        let dx = fish.to.x - fish.at.x, dz = fish.to.z - fish.at.z
        fish.age += dt
        if (dx * dx + dz * dz).squareRoot() < 0.25 || fish.age > 14 {
            fish.to = goal(&fish, isFirst: false)
            fish.age = 0
            fish.rest = fish.dice.roll(0, crawls ? 5 : 1.2)
        }
        fish.rest = max(0, fish.rest - dt)
        let turn = museum3DTurn(from: fish.angle, to: atan2(-dz, dx))
        fish.angle += turn * min(1, dt * 1.7)
        var want: Float = crawls ? 0.07 : 0.38
        if fish.rest > 0 { want *= 0.25 }
        if abs(turn) > 1.2 { want *= 0.45 }
        fish.speed += (want - fish.speed) * min(1, dt * 2)
        fish.at.x += cos(fish.angle) * fish.speed * dt
        fish.at.z -= sin(fish.angle) * fish.speed * dt
    }

    /// 打招呼：轉過去看著那邊，慢慢漂。
    private func face(_ fish: inout Swimmer, _ dt: Float) {
        fish.greets = max(0, fish.greets - dt)
        let dx = fish.greetAt.x - fish.at.x, dz = fish.greetAt.z - fish.at.z
        if dx * dx + dz * dz > 0.0025 {
            let turn = museum3DTurn(from: fish.angle, to: atan2(-dz, dx)) * min(1, dt * Self.facing)
            let most = Self.spinning * dt
            fish.angle += max(-most, min(most, turn))
        }
        let want: Float = fish.body.crawls ? 0 : Self.hovering
        fish.speed += (want - fish.speed) * min(1, dt * 3)
        fish.at.x += cos(fish.angle) * fish.speed * dt
        fish.at.z -= sin(fish.angle) * fish.speed * dt
    }

    /// 靠太近就讓開。
    private func giveWay(_ fish: inout Swimmer, _ index: Int, _ dt: Float) {
        for other in swimmers.indices where other != index && swimmers[other].wait <= 0 {
            let away = fish.at - swimmers[other].at
            let far = max(1e-3, (away * away).sum().squareRoot())
            let near = (fish.ext.x + swimmers[other].ext.x) * 0.95
            guard far < near else { continue }
            let push: Float = (near - far) / near * dt * 0.8
            fish.at += away * (push / far)
        }
    }

    /// 頭尾、尾巴都算進去，離玻璃一點點就停。
    func stayInside(_ fish: inout Swimmer) {
        let c = abs(cos(fish.angle)), s = abs(sin(fish.angle))
        let long: Float = c * fish.ext.x + s * fish.ext.y + 0.07
        let wide: Float = s * fish.ext.x + c * fish.ext.y + 0.07
        let x = max(0, room.x / 2 - long)
        let z = max(0, room.z / 2 - wide)
        fish.at.x = min(x, max(-x, fish.at.x))
        fish.at.z = min(z, max(-z, fish.at.z))
    }

    /// 上上下下，繞過石頭。
    private func dive(_ fish: inout Swimmer, _ dt: Float) {
        let aheadX: Float = fish.at.x + cos(fish.angle) * 0.3
        let aheadZ: Float = fish.at.z - sin(fish.angle) * 0.3
        let ground = max(under(fish, fish.at.x, fish.at.z, fish.angle), under(fish, aheadX, aheadZ, fish.angle))
        let low = ground + 0.05 + fish.ext.z, high = ceiling(fish)
        let gap = min(high, max(fish.to.y, low)) - fish.at.y
        let want = max(-0.16, min(low > fish.at.y ? 0.45 : 0.16, gap * 0.9))
        fish.rise += (want - fish.rise) * min(1, dt * 3)
        // 剛落水還在往下衝的，不要衝進沙子和石頭裡。
        let least = min(fish.at.y, min(low, high))
        fish.at.y = min(high, max(least, fish.at.y + fish.rise * dt))
        fish.tilt = Self.tilt(fish.rise)
    }

    /// 往上往下游的時候頭抬多少。
    static func tilt(_ rise: Float) -> Float { max(-0.3, min(0.3, rise * 1.3)) }

    /// 擺尾。creatures.js 的 swim。
    func beat(_ fish: inout Swimmer, _ dt: Float) {
        let wags = fish.greets > 0 && !fish.body.crawls && !fish.isFalling
        let want: Float = wags ? 1 : min(1, 0.35 + fish.speed * 1.6)
        fish.swing += (want - fish.swing) * min(1, dt * 5)
        let pace: Float = (3.2 + 8 * fish.swing) * (wags ? Self.wagging : 1)
        fish.phase += dt * pace * fish.body.rate
    }

    // MARK: 給人畫

    func place(of fish: Swimmer) -> Museum3DMatrix {
        var at = fish.at
        if !fish.body.crawls { at.y += sin(time * 0.9 + fish.shift) * 0.03 }
        let tall = fish.little?.tall ?? 1, wide = fish.little?.wide ?? 1
        let scale: Float = fish.body.scale * fish.grow
        let size: SIMD3<Float> = SIMD3<Float>(1, tall, wide) * scale
        return Museum3DMatrix.move(at).then(.turn(y: fish.angle)).then(.turn(z: fish.tilt)).then(.grow(size))
    }

    /// 缸、造景、魚、水紋，館裡要畫的全部。
    func items(at place: Museum3DMatrix) -> [Museum3DItem] {
        var made = parts
        for index in made.indices {
            made[index].place = place * made[index].place
            if let cut = made[index].cut { made[index].cut = cut + place.w.y }
        }
        made += fishItems(at: place)
        made += rippleItems(at: place)
        return made
    }

    /// 魚。順序跟 swimmers 一樣，正要離開的接在後面。還在等水滿的不畫。
    func fishItems(at place: Museum3DMatrix) -> [Museum3DItem] {
        (swimmers.filter { $0.wait <= 0 } + leavers).map { fish in
            var part = Museum3DModel.Part(mesh: fish.body.mesh)
            var fin = SIMD4<Float>(0, 0, 0, 0), tip = fin
            if let little = fish.little, model.fish[fish.id] == nil {
                part.a = SIMD4(little.back.x, little.back.y, little.back.z, part.a.w)
                part.b = SIMD4(little.belly.x, little.belly.y, little.belly.z, part.b.w)
                fin = little.fin
                tip = little.tip
            }
            var item = Museum3DItem(part, at: place * self.place(of: fish))
            item.fin = fin
            item.tip = tip
            item.inTank = true
            let much = fish.body.amp * (0.45 + 0.55 * fish.swing)
            let slow = fish.phase * (fish.body.flaps || fish.body.crawls ? 1 : 0.6)
            // 爬的停下來時腳幾乎不動。海星、海龜另外算。
            var flap: Float = 1
            if fish.id == "D04" { flap = 0.55 + 0.45 * fish.swing }
            if fish.body.crawls, fish.id != "F03" { flap = 0.08 + 0.92 * fish.swing }
            item.wave = SIMD4(
                much * cos(fish.phase), much * sin(fish.phase), flap * sin(slow), flap * cos(slow)
            )
            return item
        }
    }

    /// 一條魚的中間和一半多長，看魚頁拿來對鏡頭、算點到誰。
    public struct Seen: Sendable {
        /// 第幾條，跟存檔的順序一樣。
        public let index: Int
        public let at: SIMD3<Float>
        public let reach: Float
    }

    /// 認不得的魚沒有畫，所以順序要對回存檔。
    public func seen(_ ids: [String]) -> [Seen] {
        var next = 0
        return ids.enumerated().compactMap { index, id in
            guard swimmers.indices.contains(next), swimmers[next].id == id else { return nil }
            defer { next += 1 }
            return Seen(index: index, at: swimmers[next].at, reach: swimmers[next].ext.x)
        }
    }

    /// 看魚頁：缸放在正中間。白框那些不畫。缸和造景永遠是水滿、擺好的樣子，不管過場。
    public func lookItems() -> [Museum3DItem] {
        let still = base + props.flatMap(\.items)
        return still.filter { $0.part.role != .trim } + fishItems(at: .identity)
    }
}
