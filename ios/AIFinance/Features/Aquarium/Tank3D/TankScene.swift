// swiftlint:disable file_length
// 魚、缸、轉盤三層互相要用對方的小地方，放同一個檔比較好讀，所以比一般的檔長。
import FinanceCore
import Foundation
import simd

/// 主畫面 3D 轉盤魚缸裡「會動的東西」：轉到第幾缸、水位、晃動、每條魚游到哪、掉魚和水花。
/// 只算數字，不碰 Metal，怎麼畫在 TankRenderer。數字照 design/aquarium/home-3d/tank.js 的 ring 模式。
/// 全部在主執行緒上用。

// MARK: - 尺寸與數字

/// 缸的大小（世界單位），缸底在 y = 0。
enum TankSize {
    static let width: Float = 11
    static let height: Float = 8
    static let depth: Float = 7.8
}

/// 轉盤怎麼擺。
private enum RingLook {
    /// 轉盤半徑。
    static let radius: Float = 11
    /// 左右拉開一點，旁邊的缸才不會擠在一起。
    static let spread: Float = 1.12
    /// 正前面那缸轉一點角度，看得到側面的玻璃。
    static let frontTurn: Float = 0.42
    /// 旁邊的缸往背景色淡多快、最多淡到多少。
    static let dimRate: Float = 0.55
    static let dimMost: Float = 0.82
    /// 轉到後面（角度的 cos 小於這個）就不畫。
    static let hiddenCos: Float = -0.6
}

/// 水和晃動。
private enum WaterFeel {
    static let levelStiffness = 14.0
    static let levelDamping = 3.4
    static let sloshStiffness = 42.0
    static let sloshDamping = 2.2
    /// 水面最多斜到這樣。
    static let sloshMost = 1.4
    /// 拖一點（畫面的 1 點）、換一缸、晃一下、掉進一條，各推水多少。
    static let dragPush = 0.10
    static let turnPush = 4.0
    static let rockPush = 5.0
    static let splashPush = 3.0
    /// 水花的波多快散掉。
    static let hitFade: Float = 1.9
    static let splashHit: Float = 0.5
    static let tapHit: Float = 0.22
    /// 晃動小於這個就當作停了，可以回到每秒 30 格。
    static let calmValue = 0.04
    static let calmSpeed = 0.25
    static let calmHit: Float = 0.05
}

/// 魚怎麼游。
private enum FishFeel {
    /// 離左右玻璃、前後玻璃至少多遠。
    static let sideRoom: Float = 1.6
    static let endRoom: Float = 1.5
    /// 平常最低游到哪；水很淺時可以再低到 shallowFloor（沙大約到 1.2）。
    static let floor: Float = 1.75
    static let shallowFloor: Float = 1.45
    /// 離水面至少多遠；比較高的魚照身高多留一點，背鰭才不會整片露出來。
    static let surfaceRoom: Float = 0.75
    static let surfaceBody: Float = 0.8
    /// 被嚇到時快幾倍、多久平靜下來。
    static let scareSpeed: Float = 3.4
    static let scareFade: Float = 0.8
    static let splashScare: Float = 0.7
    /// 轉身多快、擺尾多快。
    static let turnRate: Float = 7
    static let tailRate: Float = 8.5
    /// 掉下來的重力、從缸口上面多高掉、入水後幾秒游回隊伍、往下沉多深。
    static let gravity: Float = 26
    static let dropAbove: Float = 5
    static let settleTime: Float = 1.3
    static let settleDip: Float = 1.1
    /// 游走淡掉：幾秒、多快。
    static let leaveTime: Float = 1.0
    static let leaveSpeed: Float = 2.8
    /// 新出現的魚幾秒長到正常大小。
    static let growTime: Float = 0.4
    /// 加進來幾秒內都算「剛加的」，掉魚的事件晚一步到也對得上。
    static let freshTime: Float = 3
    /// 一缸最多幾條（跟 TankRingItem.fish 的上限一樣）。
    static let most = 6
}

/// 水花。
private enum SplashFeel {
    static let count = 26
    static let most = 60
    static let gravity: Float = 24
    static let edge: Float = 0.2
}

/// 停住時一條魚的位置。height 是水裡從低到高的 0…1。
private struct RestSpot {
    let x: Float
    let z: Float
    let height: Float
    let yaw: Float

    /// 前後左右錯開，隔壁兩條一高一低，八條都放得下又不疊在一起。先放的在前面。
    static let all: [RestSpot] = [
        RestSpot(x: -1.8, z: 2.8, height: 0.62, yaw: 0.12),
        RestSpot(x: 2.0, z: 1.6, height: 0.22, yaw: .pi - 0.12),
        RestSpot(x: 1.9, z: 0.4, height: 0.92, yaw: 0.10),
        RestSpot(x: -2.0, z: 1.6, height: 0.08, yaw: -0.10),
        RestSpot(x: 2.1, z: 2.8, height: 0.70, yaw: .pi + 0.10),
        RestSpot(x: -1.9, z: 0.4, height: 1.0, yaw: .pi - 0.10),
        RestSpot(x: 1.8, z: -0.9, height: 0.45, yaw: .pi + 0.12),
        RestSpot(x: -1.8, z: -0.9, height: 0.5, yaw: 0.10),
    ]
}

// MARK: - 固定種子的亂數

/// 同一個種子每次都一樣。Swift 內建的 hash 每次開 app 都不同，不能拿來當種子。
struct TankRandom {
    private var state: UInt64

    init(seed: String, salt: Int = 0) {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in seed.utf8 {
            hash = (hash ^ UInt64(byte)) &* 0x0000_0100_0000_01b3
        }
        state = hash &+ UInt64(bitPattern: Int64(salt)) &* 0x9e37_79b9_7f4a_7c15
    }

    /// 0 到 1，不含 1。
    mutating func next() -> Float {
        state = state &+ 0x9e37_79b9_7f4a_7c15
        var z: UInt64 = state
        z = (z ^ (z >> 30)) &* 0xbf58_476d_1ce4_e5b9
        z = (z ^ (z >> 27)) &* 0x94d0_49bb_1331_11eb
        z ^= z >> 31
        return Float(z >> 40) / Float(1 << 24)
    }
}

// MARK: - 魚

/// 一條魚。
struct TankFish {
    enum Phase: Equatable {
        case swimming
        /// 剛記的那條，還沒輪到牠掉，先不畫。
        case waiting
        case falling
        case leaving
    }

    let serial: Int
    let kind: String
    let slot: Int
    /// 畫多大。
    let size: Float
    /// 身高的一半（已經乘過 size）。
    let halfHeight: Float
    /// 游的快慢、起點、喜歡的高度。
    private let pace: Float
    private let startX: Float
    private let startZ: Float
    private let height: Float
    private let dropX: Float

    var phase: Phase = .swimming
    var position: SIMD3<Float> = .zero
    var yaw: Float = 0
    var roll: Float = 0
    var tail: Float = 0
    /// 加進來多久了（秒）。
    var age: Float
    /// 離開的進度 0…1。
    private(set) var gone: Float = 0
    private var clock: Float
    private var speed: Float = 0
    private var from: SIMD3<Float>?
    private var mix: Float = 0
    private var dips = false
    /// 已經有位置了。剛加進來、一步都還沒走的沒有。
    private var isPlaced = false

    init(serial: Int, kind: String, slot: Int, scene: String, halfHeight: Float, isNew: Bool) {
        var random = TankRandom(seed: scene, salt: slot + 1)
        let size: Float = 0.86 + random.next() * 0.32
        self.serial = serial
        self.kind = kind
        self.slot = slot
        self.size = size
        self.halfHeight = halfHeight * size
        clock = random.next() * 60
        pace = 0.34 + random.next() * 0.1
        startX = random.next() * 6.3
        startZ = random.next() * 6.3
        height = (Float(slot) * 0.382 + random.next() * 0.1).truncatingRemainder(dividingBy: 1)
        dropX = (random.next() - 0.5) * TankSize.width * 0.4
        age = isNew ? 0 : FishFeel.freshTime
    }

    /// 還算這一缸的魚（游走中的不算）。
    var isStaying: Bool { phase != .leaving }
    var isFresh: Bool { age < FishFeel.freshTime }

    /// 現在畫多大：剛出現的長大，離開的縮小。
    var drawnSize: Float {
        let grown: Float = min(1, age / FishFeel.growTime)
        return size * max(0.05, grown) * (1 - 0.65 * gone * gone)
    }

    // MARK: 動作

    /// 從缸口上面開始掉。
    mutating func startFalling() {
        phase = .falling
        isPlaced = true
        age = FishFeel.freshTime
        speed = 0
        tail = 0
        from = nil
        position = SIMD3(dropX, TankSize.height + FishFeel.dropAbove, TankSize.depth * 0.12)
        tiltWhileFalling()
    }

    mutating func startLeaving() {
        phase = .leaving
        gone = 0
        from = nil
    }

    /// 從現在的位置慢慢游回自己的路線，不要用跳的。
    mutating func rejoin(dips: Bool) {
        phase = .swimming
        from = position
        mix = 0
        self.dips = dips
    }

    /// 游到一半停住：留在原地。掉到一半、等著掉、停住時才加的，直接放到自己的路線上。
    mutating func freeze(level: Float) {
        if phase != .swimming || !isPlaced {
            phase = .swimming
            from = nil
            let here: SIMD2<Float> = path(clock)
            let next: SIMD2<Float> = path(clock + 0.06)
            yaw = atan2(-(next.y - here.y), next.x - here.x)
        }
        age = max(age, FishFeel.growTime)
        // 走 0 秒：位置不變，只有水位變了才跟著升降。
        swim(0, level: level, scare: 0)
    }

    /// 一開始就停住：放到固定的位置。
    mutating func rest(at index: Int, level: Float) {
        let spot: RestSpot = RestSpot.all[index % RestSpot.all.count]
        phase = .swimming
        isPlaced = true
        age = FishFeel.freshTime
        gone = 0
        from = nil
        let range: ClosedRange<Float> = swimRange(level: level)
        let y: Float = range.lowerBound + (range.upperBound - range.lowerBound) * spot.height
        position = SIMD3(spot.x, y, spot.z)
        yaw = spot.yaw
        roll = 0
        tail = Float(index) * 1.7
    }

    /// 往下掉一小步，碰到水面回 true。
    mutating func fall(_ dt: Float, level: Float) -> Bool {
        speed -= FishFeel.gravity * dt
        position.y += speed * dt
        tiltWhileFalling()
        return position.y < level
    }

    /// 往旁邊游走一小步，整條淡完回 true。
    mutating func leave(_ dt: Float) -> Bool {
        gone = min(1, gone + dt / FishFeel.leaveTime)
        let side: Float = position.x < 0 ? -1 : 1
        turn(toward: side < 0 ? .pi : 0, dt)
        let edge: Float = TankSize.width / 2 - FishFeel.sideRoom
        position.x = max(-edge, min(edge, position.x + side * FishFeel.leaveSpeed * dt))
        tail += dt * FishFeel.tailRate * 2
        return gone >= 1
    }

    /// 游一小步。
    mutating func swim(_ dt: Float, level: Float, scare: Float) {
        age += dt
        clock += dt * (1 + scare * FishFeel.scareSpeed)
        let here: SIMD2<Float> = path(clock)
        let next: SIMD2<Float> = path(clock + 0.06)
        let range: ClosedRange<Float> = swimRange(level: level)
        let bob: Float = sin(clock * 0.5 + startX) * 0.12
        let up: Float = min(1, max(0, height + bob))
        var spot = SIMD3<Float>(here.x, range.lowerBound + (range.upperBound - range.lowerBound) * up, here.y)
        turn(toward: atan2(-(next.y - here.y), next.x - here.x), dt)
        if let from {
            mix = min(1, mix + dt / FishFeel.settleTime)
            let eased: Float = mix * mix * (3 - 2 * mix)
            spot = from + (spot - from) * eased
            if dips {
                let room: Float = min(1, max(0, (level - 2) / 3))
                let dip: Float = sin(mix * Float.pi) * FishFeel.settleDip
                spot.y -= dip * room
            }
            if mix >= 1 { self.from = nil }
        }
        spot.y = max(range.lowerBound - 0.25, spot.y)
        position = spot
        isPlaced = true
        roll = cos(clock * 0.5 + startX) * 0.06
        tail = clock * FishFeel.tailRate
    }

    // MARK: 小算式

    private mutating func tiltWhileFalling() {
        yaw = -0.5
        roll = -0.9 + position.y * 0.03
    }

    private mutating func turn(toward want: Float, _ dt: Float) {
        let gap: Float = want - yaw
        yaw += atan2(sin(gap), cos(gap)) * min(1, dt * FishFeel.turnRate)
    }

    /// 路線：左右和前後各一個慢慢的來回，x 是左右、y 是前後。
    private func path(_ time: Float) -> SIMD2<Float> {
        let wide: Float = max(0.2, TankSize.width / 2 - FishFeel.sideRoom)
        let deep: Float = max(0.15, TankSize.depth / 2 - FishFeel.endRoom)
        let side: Float = sin(pace * time + startX)
        let along: Float = cos(pace * time * 0.73 + startZ)
        return SIMD2<Float>(wide * side, deep * along)
    }

    /// 這個水位可以游的高度：沙的上面、水面的下面。
    private func swimRange(level: Float) -> ClosedRange<Float> {
        let room: Float = max(FishFeel.surfaceRoom, halfHeight * FishFeel.surfaceBody)
        let high: Float = max(FishFeel.shallowFloor, level - room)
        return min(FishFeel.floor, high)...high
    }
}

// MARK: - 一缸

/// 一個缸：水和裡面的魚。
final class TankModel {
    let id: String
    let scene: String
    /// 泡泡錯開多少，每缸才不會一模一樣。
    let bubbleShift: Float
    private(set) var fish: [TankFish] = []
    /// 水花的波：多大、在哪（x、z）。
    private(set) var hit: Float = 0
    private(set) var hitSpot: SIMD2<Float> = .zero
    /// 剛刪掉幾筆、還沒對到魚的。
    var leavingCount = 0

    private var level: TankSpring
    private var slosh = TankSpring(value: 0, stiffness: WaterFeel.sloshStiffness, damping: WaterFeel.sloshDamping)
    private var goal: Double
    private var scare: Float = 0
    private var nextSerial = 0
    private let halfHeight: (String) -> Float

    init(item: TankRingItem, halfHeight: @escaping (String) -> Float) {
        id = item.id
        scene = item.scene
        self.halfHeight = halfHeight
        var random = TankRandom(seed: item.scene, salt: -1)
        bubbleShift = random.next()
        goal = Self.goal(item.waterPercent)
        level = TankSpring(value: goal, stiffness: WaterFeel.levelStiffness, damping: WaterFeel.levelDamping)
        level.target = goal
        for kind in item.fish { add(kind, isNew: false) }
    }

    private static func goal(_ percent: Int) -> Double {
        // TankView.swift 也有一個同名的水，這裡寫明用 FinanceCore 的。
        Double(TankSize.height) * FinanceCore.TankWater.level(percent: percent)
    }

    var waterLevel: Float { Float(level.value) }
    var waterSlosh: Float { Float(max(-WaterFeel.sloshMost, min(WaterFeel.sloshMost, slosh.value))) }

    /// 水在晃、魚在掉或被嚇到，要畫快一點。
    var isLively: Bool {
        abs(slosh.value) > WaterFeel.calmValue || abs(slosh.velocity) > WaterFeel.calmSpeed
            || hit > WaterFeel.calmHit || scare > 0
            || fish.contains { $0.phase == .falling || $0.phase == .leaving }
    }

    // MARK: 資料變了

    /// 水位和魚換成新的。留著原來的魚，只加多的、拿掉少的。
    func update(_ item: TankRingItem, animated: Bool) {
        goal = Self.goal(item.waterPercent)
        level.target = goal

        var need: [String: Int] = [:]
        for kind in item.fish { need[kind, default: 0] += 1 }
        var extra: [Int] = []
        for index in fish.indices where fish[index].isStaying {
            let left: Int = need[fish[index].kind] ?? 0
            if left > 0 { need[fish[index].kind] = left - 1 } else { extra.append(index) }
        }
        let isSame: Bool = extra.isEmpty && need.values.allSatisfy { $0 == 0 }
        remove(extra, animated: animated)
        for kind in item.fish {
            let left: Int = need[kind] ?? 0
            guard left > 0 else { continue }
            need[kind] = left - 1
            add(kind, isNew: animated)
        }
        // 帳比魚多的缸，刪一筆魚的數目不變：還是要有一條游走，再補一條。
        if animated, isSame, leavingCount > 0, let last = fish.lastIndex(where: { $0.phase == .swimming }),
           fish.filter(\.isStaying).count >= FishFeel.most {
            swapOut(last, isNew: true)
            leavingCount = 0
        }
        if !animated { leavingCount = 0 }
    }

    private func add(_ kind: String, isNew: Bool) {
        let used = Set(fish.filter(\.isStaying).map(\.slot))
        let slot: Int = (0...used.count).first { !used.contains($0) } ?? used.count
        nextSerial += 1
        fish.append(TankFish(
            serial: nextSerial, kind: kind, slot: slot, scene: scene, halfHeight: halfHeight(kind), isNew: isNew
        ))
    }

    /// 少一條、或知道是剛刪的，就讓牠游走；一次換掉很多條（換月份）直接換，不要滿缸都在逃。
    private func remove(_ extra: [Int], animated: Bool) {
        var dropped = Set<Int>()
        for index in extra {
            if animated, extra.count == 1 || leavingCount > 0 {
                leavingCount = max(0, leavingCount - 1)
                fish[index].startLeaving()
            } else {
                dropped.insert(fish[index].serial)
            }
        }
        if !dropped.isEmpty { fish.removeAll { dropped.contains($0.serial) } }
    }

    private func swapOut(_ index: Int, isNew: Bool) {
        let kind: String = fish[index].kind
        fish[index].startLeaving()
        add(kind, isNew: isNew)
    }

    // MARK: 掉魚

    /// 剛記的那條先藏起來等掉。找不到剛加的就回 nil；takesAny 是不管新舊，有同一種就好。
    func holdArrival(_ kind: String, takesAny: Bool) -> Int? {
        guard let index = fish.lastIndex(where: {
            $0.kind == kind && $0.phase == .swimming && ($0.isFresh || takesAny)
        }) else { return nil }
        fish[index].phase = .waiting
        return fish[index].serial
    }

    /// 停住時已經放好的那條，恢復動的時候再補掉一次。
    func holdAgain(_ serial: Int) {
        guard let index = fish.firstIndex(where: { $0.serial == serial && $0.isStaying }) else { return }
        fish[index].phase = .waiting
    }

    /// 開始掉。沒有對到剛加的那條（缸已經滿了、種類都一樣），就讓一條舊的游走，換牠從上面下來。
    func drop(serial: Int?, kind: String) {
        if let serial, let index = fish.firstIndex(where: { $0.serial == serial && $0.isStaying }) {
            fish[index].startFalling()
        } else if let old = fish.lastIndex(where: { $0.kind == kind && $0.phase == .swimming }) {
            swapOut(old, isNew: false)
            fish[fish.count - 1].startFalling()
        }
    }

    /// 不等了：藏著的魚放出來。
    func cancelArrival() {
        for index in fish.indices where fish[index].phase == .waiting { fish[index].phase = .swimming }
    }

    // MARK: 推一下

    func push(_ amount: Double) { slosh.velocity += amount }

    func rock() { push(slosh.value > 0 ? -WaterFeel.rockPush : WaterFeel.rockPush) }

    /// 點一下：魚嚇到，水面起一圈波。
    func startle() {
        scare = 1
        hit = WaterFeel.tapHit
        hitSpot = SIMD2(0, TankSize.depth * 0.3)
    }

    // MARK: 一小步

    func stepWater(_ dt: Double) {
        level.step(dt)
        slosh.step(dt)
        hit *= exp(-Float(dt) * WaterFeel.hitFade)
        scare = max(0, scare - Float(dt) * FishFeel.scareFade)
    }

    /// 魚走一小步。有一條剛入水就回牠的位置（缸裡的座標），給水花用。
    func stepFish(_ dt: Float) -> SIMD3<Float>? {
        var splash: SIMD3<Float>?
        var hasLeft = false
        for index in fish.indices {
            switch fish[index].phase {
            case .waiting:
                break
            case .falling:
                guard fish[index].fall(dt, level: waterLevel) else { continue }
                fish[index].rejoin(dips: true)
                splash = fish[index].position
            case .leaving:
                if fish[index].leave(dt) { hasLeft = true }
            case .swimming:
                fish[index].swim(dt, level: waterLevel, scare: scare)
            }
        }
        if hasLeft { fish.removeAll { $0.phase == .leaving && $0.gone >= 1 } }
        if let splash {
            hit = WaterFeel.splashHit
            hitSpot = SIMD2(splash.x, splash.z)
            push(WaterFeel.splashPush)
            scare = FishFeel.splashScare
        }
        return splash
    }

    // MARK: 停住

    /// 水位直接到位、水面不晃。usesSpots：魚放到固定的位置，不然就停在原地。
    func rest(usesSpots: Bool) {
        level.target = goal
        level.value = goal
        level.velocity = 0
        slosh.value = 0
        slosh.velocity = 0
        hit = 0
        scare = 0
        leavingCount = 0
        fish.removeAll { !$0.isStaying }
        for index in fish.indices {
            if usesSpots {
                fish[index].rest(at: index, level: waterLevel)
            } else {
                fish[index].freeze(level: waterLevel)
            }
        }
    }

    /// 從固定的位置開始動：慢慢游回自己的路線。停在原地的不用叫，接著游就好。
    func wake() {
        for index in fish.indices where fish[index].phase == .swimming { fish[index].rejoin(dips: false) }
    }
}

// MARK: - 整個轉盤

/// 所有的缸、轉盤和水花。
final class TankScene {
    /// 一缸現在擺在哪。
    struct Placement {
        let position: SIMD3<Float>
        let turn: Float
        let dim: Float
    }

    /// 一塊水花。
    struct Drop {
        var position: SIMD3<Float>
        var velocity: SIMD3<Float>
        let floor: Float
        let size: Float
    }

    /// 等著掉的那一條。
    private struct Arrival {
        let tank: String
        let fish: String
        /// 幾點可以掉（跟 step 的 now 同一個時鐘）。
        let due: Double
        var serial: Int?
        /// 停住的時候已經轉到前面過一次，之後使用者拖走就不再拉回來。
        var hasTurned = false
    }

    private enum Pace {
        /// 一開始就停住時，水面和水草固定在這一刻，截圖每次一樣。
        static let stillTime = 4.0
        /// 一格拆成幾小步算，每步最多這麼久，掉格的時候彈簧才不會爆。
        static let stepMost = 0.034
        /// 缸轉到離正前面這麼近（弧度）就可以掉。
        static let dropAngle = 0.25
        /// 停住的時候記的，過了這麼久才恢復就不補掉了。
        static let arrivalLate = 4.0
        /// 停住時把轉盤一次算到底，最多算幾步。
        static let snapSteps = 1200
        static let snapStep = 1.0 / 60
    }

    private(set) var tanks: [TankModel] = []
    private(set) var drops: [Drop] = []
    private(set) var isMoving = false
    private(set) var isDragging = false
    /// 為了掉魚自己轉過去時，告訴外面換到第幾缸。
    var onTurn: ((Int) -> Void)?

    private var ring = TankRing(count: 1)
    private var clock = 0.0
    private var arrival: Arrival?
    private var seenArrival: UUID?
    private var seenLeaving = Set<UUID>()
    private var seenRocks: [String: Int] = [:]
    private var hasStarted = false
    /// 動過了沒。一開始就停住的（畫面測試、減少動態）魚放固定位置，動過才停的留在原地。
    private var hasMoved = false
    /// 停住時先記著拖了多少，放手才一次換過去。
    private var heldDrag = 0.0
    private var random = TankRandom(seed: "splash")
    private let halfHeight: (String) -> Float

    /// halfHeight：一種魚的身高一半（世界單位）。
    init(halfHeight: @escaping (String) -> Float) {
        self.halfHeight = halfHeight
    }

    /// 給著色器的時間。
    var time: Double { hasMoved ? clock : Pace.stillTime }
    var front: Int { ring.target }

    /// 拖、轉、晃、掉魚的時候要每秒 60 格。
    var isLively: Bool {
        isDragging || !ring.isSettled || arrival != nil || !drops.isEmpty || tanks.contains { $0.isLively }
    }

    /// 第幾缸擺在哪；轉到後面看不到就是 nil。
    func placement(of index: Int) -> Placement? {
        let angle: Float = ringAngle(of: index)
        let facing: Float = cos(angle)
        guard facing > RingLook.hiddenCos else { return nil }
        return Placement(
            position: SIMD3(sin(angle) * RingLook.radius * RingLook.spread, 0, (facing - 1) * RingLook.radius),
            turn: angle + RingLook.frontTurn * max(0, facing),
            dim: min(RingLook.dimMost, max(0, (1 - facing) * RingLook.dimRate))
        )
    }

    private func ringAngle(of index: Int) -> Float {
        Float(ring.angle(of: index))
    }

    // MARK: 資料變了

    /// 停住或恢復。停住就全部直接到位。
    func setMoving(_ moving: Bool, now: Double) {
        guard moving != isMoving else { return }
        isMoving = moving
        guard moving else {
            if isDragging {
                // 拖到一半被停住：當作在這裡放手。
                isDragging = false
                ring.release(velocity: 0)
                onTurn?(ring.target)
            }
            rest()
            return
        }
        if !hasMoved {
            hasMoved = true
            for tank in tanks { tank.wake() }
        }
        guard !tanks.isEmpty, let waiting = arrival else { return }
        // 隔太久、或停住的時候使用者自己轉去看別缸，就不補掉了。
        let isElsewhere: Bool = waiting.hasTurned && tanks[clamped(ring.target)].id != waiting.tank
        guard !isElsewhere, now < waiting.due + Pace.arrivalLate, let tank = findTank(waiting.tank) else {
            arrival = nil
            return
        }
        if let serial = waiting.serial { tank.holdAgain(serial) }
    }

    /// 缸、魚、水位或事件變了。第一次不補播以前刪的和晃的；剛記的那一條還在就照掉
    /// （記下第一筆時主畫面換了排法，魚缸是新做的）。
    func update(items: [TankRingItem], events: TankRingEvents, front: Int, now: Double) {
        let isFirst: Bool = !hasStarted
        hasStarted = true
        if !isFirst { noteLeaving(events) }
        updateTanks(items, front: front, animated: isMoving && !isFirst)
        noteArrival(events, isFirst: isFirst, now: now)
        if !isFirst { noteRocks(events) }
        seenLeaving = Set(events.leaving)
        seenRocks = events.rocks
        if !isMoving { rest() }
    }

    private func updateTanks(_ items: [TankRingItem], front: Int, animated: Bool) {
        let old: [String: TankModel] = Dictionary(tanks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let wasFront: String? = tanks.indices.contains(ring.target) ? tanks[ring.target].id : nil
        let isSameOrder: Bool = items.map(\.id) == tanks.map(\.id)
        tanks = items.map { (item: TankRingItem) -> TankModel in
            // 同一缸換了佈景（分類改了圖）就重做一個。
            guard let tank = old[item.id], tank.scene == item.scene else {
                return TankModel(item: item, halfHeight: halfHeight)
            }
            tank.update(item, animated: animated)
            return tank
        }
        guard !isSameOrder else { return }
        // 缸變多變少或換了順序：轉盤重排，前面還是原來那一缸，不播轉動。
        isDragging = false
        heldDrag = 0
        ring = TankRing(count: max(1, tanks.count))
        let kept: Int? = tanks.firstIndex { $0.id == wasFront }
        ring.go(to: kept ?? clamped(front))
        snapRing()
        if ring.target != clamped(front) { turn(to: clamped(front)) }
    }

    private func noteLeaving(_ events: TankRingEvents) {
        for id in events.leaving where !seenLeaving.contains(id) {
            guard let name = events.leavingTank[id] else { continue }
            findTank(name)?.leavingCount += 1
        }
    }

    private func noteArrival(_ events: TankRingEvents, isFirst: Bool, now: Double) {
        if let new = events.arriving, new.id != seenArrival {
            seenArrival = new.id
            // 前一條還沒掉就又記一筆：前一條直接放出來。
            if let last = arrival { findTank(last.tank)?.cancelArrival() }
            arrival = Arrival(tank: new.tank, fish: new.fish, due: now + new.delay, serial: nil)
        }
        // 魚的清單可能晚事件一步才到，每次資料變了都再找一次。
        guard let waiting = arrival, waiting.serial == nil else { return }
        arrival?.serial = findTank(waiting.tank)?.holdArrival(waiting.fish, takesAny: isFirst)
    }

    private func noteRocks(_ events: TankRingEvents) {
        guard isMoving else { return }
        for tank in tanks where (events.rocks[tank.id] ?? 0) > (seenRocks[tank.id] ?? 0) { tank.rock() }
    }

    private func findTank(_ id: String) -> TankModel? { tanks.first { $0.id == id } }

    private func clamped(_ index: Int) -> Int { max(0, min(max(0, tanks.count - 1), index)) }

    // MARK: 轉

    /// 外面點了別的分類名：轉過去。
    func turn(to index: Int) {
        guard tanks.indices.contains(index) else { return }
        guard isMoving else {
            arrival?.hasTurned = true
            ring.go(to: index)
            snapRing()
            return
        }
        // 往右邊的缸轉，水往左邊晃。
        let angle: Float = ringAngle(of: index)
        if abs(angle) > 0.01 {
            let push: Double = angle > 0 ? -WaterFeel.turnPush : WaterFeel.turnPush
            for tank in tanks { tank.push(push) }
        }
        ring.go(to: index)
    }

    func beginDrag() {
        isDragging = true
        heldDrag = 0
    }

    /// 拖動：cards 是幾缸，points 是手指動了幾點。
    func drag(cards: Double, points: Double) {
        guard isDragging else { return }
        guard isMoving else {
            heldDrag += cards
            return
        }
        ring.drag(by: cards)
        for tank in tanks { tank.push(points * WaterFeel.dragPush) }
    }

    /// 放手，回決定停在第幾缸。velocity 是每秒幾缸。
    func endDrag(velocity: Double) -> Int {
        guard isDragging else { return ring.target }
        isDragging = false
        if heldDrag != 0 {
            ring.drag(by: heldDrag)
            heldDrag = 0
        }
        ring.release(velocity: velocity)
        if !isMoving {
            arrival?.hasTurned = true
            snapRing()
        }
        return ring.target
    }

    /// 點一下：前面那缸的魚嚇到。停住的時候不動。
    func startleFront() {
        guard isMoving, tanks.indices.contains(ring.target) else { return }
        tanks[ring.target].startle()
    }

    private func snapRing() {
        for _ in 0..<Pace.snapSteps {
            if ring.isSettled { return }
            ring.step(Pace.snapStep)
        }
    }

    // MARK: 一格

    /// 走 dt 秒，自己拆成小步。
    func step(_ dt: Double, now: Double) {
        guard isMoving, dt > 0 else { return }
        advanceArrival(now)
        let count: Int = max(1, Int((dt / Pace.stepMost).rounded(.up)))
        let part: Double = dt / Double(count)
        for _ in 0..<count {
            clock += part
            if !isDragging { ring.step(part) }
            for (index, tank) in tanks.enumerated() {
                tank.stepWater(part)
                // 轉到後面的缸也要走，不然游走到一半的魚會一直卡在那裡。
                guard let spot = tank.stepFish(Float(part)), let place = placement(of: index) else { continue }
                splash(at: spot, in: place)
            }
            stepDrops(Float(part))
        }
    }

    /// 時間到了：缸不在前面先轉過去，轉到了才掉。
    private func advanceArrival(_ now: Double) {
        guard let waiting = arrival, now >= waiting.due, !isDragging else { return }
        guard let index = tanks.firstIndex(where: { $0.id == waiting.tank }) else {
            arrival = nil
            return
        }
        if ring.target != index {
            turn(to: index)
            onTurn?(index)
        }
        guard abs(Double(ringAngle(of: index))) < Pace.dropAngle else { return }
        arrival = nil
        tanks[index].drop(serial: waiting.serial, kind: waiting.fish)
    }

    /// 停住：什麼過場都不播，轉盤和水位直接到位。剛記的那一缸還是要轉到前面。
    private func rest() {
        drops = []
        if let waiting = arrival, !waiting.hasTurned,
           let index = tanks.firstIndex(where: { $0.id == waiting.tank }) {
            arrival?.hasTurned = true
            if ring.target != index {
                ring.go(to: index)
                onTurn?(index)
            }
        }
        snapRing()
        for tank in tanks { tank.rest(usesSpots: !hasMoved) }
    }

    // MARK: 水花

    private func splash(at spot: SIMD3<Float>, in place: Placement) {
        let c: Float = cos(place.turn)
        let s: Float = sin(place.turn)
        let x: Float = c * spot.x + s * spot.z
        let z: Float = c * spot.z - s * spot.x
        let base: SIMD3<Float> = place.position + SIMD3<Float>(x, spot.y, z)
        for _ in 0..<SplashFeel.count where drops.count < SplashFeel.most {
            let angle: Float = random.next() * 6.3
            let speed: Float = 1 + random.next() * 2.6
            let up: Float = 5 + random.next() * 6
            drops.append(Drop(
                position: base,
                velocity: SIMD3(cos(angle) * speed, up, sin(angle) * speed),
                floor: base.y - 0.2,
                size: SplashFeel.edge * (0.5 + random.next())
            ))
        }
    }

    private func stepDrops(_ dt: Float) {
        guard !drops.isEmpty else { return }
        for index in drops.indices {
            drops[index].velocity.y -= SplashFeel.gravity * dt
            drops[index].position += drops[index].velocity * dt
        }
        drops.removeAll { $0.position.y < $0.floor }
    }
}
