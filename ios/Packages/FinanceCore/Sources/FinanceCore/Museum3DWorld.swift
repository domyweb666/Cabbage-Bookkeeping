import Foundation

/// 整個館：照 MuseumState 拼出來，每一格往前走一點，再說要畫哪些東西。不碰 Metal，所以 Linux 也測得到。
public final class Museum3DWorld {
    /// 一次要畫的。
    public struct Frame: Sendable {
        public var items: [Museum3DItem] = []
        /// 人的骨頭，六個一組。
        public var bones: [Museum3DMatrix] = []
    }

    public let model: Museum3DModel
    public private(set) var spots: [Museum3DSpot] = []
    /// 每間館的空地，點擊和標籤用。空地還不能用的時候是空的。
    public private(set) var lots: [Museum3DLot] = []
    /// 全館各一座的設施（售票亭、導覽板、飼料間、繁殖室、表演池、過濾設備），點擊用。
    public private(set) var facilities: [Museum3DFacilitySpot] = []
    /// 每間開了的館，後場要畫哪幾組（過濾設備、空地上的東西），後面接著這間館的設施。
    private var backstage: [[String]] = []
    private(set) var tanks: [Museum3DTank?] = []
    private var crowds: [Museum3DCrowd] = []
    private var star: Int?
    private var time: Float = 0
    /// 上一次的缸，拿來認誰搬去哪裡。
    private var sites: [MuseumTank?] = []
    /// 這一次剛修好、升級的缸位，客人會轉頭看。
    private var pouring: [Int] = []
    /// 空的缸，靠牆那排和前面那排各一份，每個還沒修的缸位擺一個。
    private let wrecks: [Bool: [Museum3DItem]]
    /// 館的明暗：開館布置裝好幾樣，裝一樣就亮一階。
    private var fade = Museum3DGlow.Fade()

    /// 搬家時提多高：要過得了最高的缸。兩缸對調時另一缸再高一個缸，才不會撞在一起。
    private static let carried: Float = 2.5
    private static let carriedOver: Float = 4.9
    /// 搬走的缸離原來的缸位多近、提不到多高，都算還沒離開。
    private static let close: Float = 0.1
    private static let cleared: Float = 1.9

    public init(_ model: Museum3DModel) {
        self.model = model
        wrecks = [
            true: Museum3DTank.wreck(isBack: true, model: model),
            false: Museum3DTank.wreck(isBack: false, model: model),
        ]
    }

    /// 館現在多亮。還款那一下會慢慢亮上去，要一直 step 才會動。
    public var glow: Museum3DGlow { fade.glow }

    /// 換成這個進度。本來就在的缸和魚都接著用，只有變的地方會動；點擊用的 spots 馬上是新的。
    /// grows：要不要演過場。停住的時候給 false，直接是結果。
    public func show(_ state: MuseumState, guest: MuseumGuest, grows: Bool) {
        let moves = grows && !tanks.isEmpty
        fade.head(to: Museum3DGlow(paid: state.paid, count: MuseumParams.standard.pieceTickets.count), moves: moves)
        place(state, moves: moves)
        lots = Museum3DPlan.lots(state)
        facilities = Museum3DPlan.facilities(state)
        backstage = (0..<state.halls).map {
            Museum3DPlan.backstage(hall: $0, state: state) + Museum3DPlan.facilityParts(hall: $0, state: state)
        }
        star = tanks.indices.contains(state.star) && tanks[state.star] != nil ? state.star : nil

        let each = MuseumIncome.popularities(state)
        crowds = Array(crowds.prefix(state.halls))
        for hall in 0..<state.halls {
            if crowds.count <= hall { crowds.append(Museum3DCrowd(hall: hall, kind: guest)) }
            let total = each.dropFirst(hall * Museum3DPlan.perHall).prefix(Museum3DPlan.perHall).reduce(0, +)
            crowds[hall].gather(guest, count: Museum3DCrowd.size(total), model: model, moves: moves)
        }
        for site in pouring where crowds.indices.contains(site / Museum3DPlan.perHall) {
            crowds[site / Museum3DPlan.perHall].watch(site % Museum3DPlan.perHall)
        }
        if !grows { settle() }
    }

    private func place(_ state: MuseumState, moves: Bool) {
        let oldSpots = spots, oldTanks = tanks
        let sources = Self.sources(of: state.sites, from: sites)
        spots = Museum3DPlan.spots(state)
        sites = state.sites
        pouring = []
        var moved = 0
        tanks = state.sites.enumerated().map { site, tank in
            guard let tank else { return nil }
            guard let source = sources[site], let old = oldTanks[source] else {
                let fresh = Museum3DTank(tank, site: site, model: model)
                if moves {
                    fresh.build()
                    pouring.append(site)
                }
                return fresh
            }
            let offset = old.offset, size = old.size
            old.change(to: tank, site: site)
            if moves, old.size != size { pouring.append(site) }
            if source != site {
                let from = oldSpots[source], to = spots[site]
                let away = SIMD3<Float>(from.x - to.x + offset.x, offset.y, from.z - to.z + offset.z)
                old.travel(from: away, height: moved % 2 == 0 ? Self.carried : Self.carriedOver)
                moved += 1
            }
            return old
        }
    }

    /// 新的每個缸位，是從以前第幾個缸位來的。新蓋的是 nil。
    /// 先認完全沒變的，再認內容一樣、換了位置的，剩下的才是在原地變了樣子的。
    static func sources(of new: [MuseumTank?], from old: [MuseumTank?]) -> [Int?] {
        var found = [Int?](repeating: nil, count: new.count)
        var used = Set<Int>()
        func claim(_ site: Int, _ source: Int) {
            found[site] = source
            used.insert(source)
        }
        for (site, tank) in new.enumerated() where old.indices.contains(site) {
            if let tank, let was = old[site], isSame(tank, was) { claim(site, site) }
        }
        for (site, tank) in new.enumerated() where found[site] == nil {
            guard let tank else { continue }
            let source = old.indices.first { index in
                guard !used.contains(index), let was = old[index] else { return false }
                return isSame(tank, was)
            }
            if let source { claim(site, source) }
        }
        for (site, tank) in new.enumerated() where found[site] == nil && old.indices.contains(site) {
            // 缸只會變大，種類也不會換。不是這樣就是別的缸。
            guard let tank, let was = old[site], !used.contains(site) else { continue }
            if tank.kind == was.kind, tank.hall == was.hall, tank.level >= was.level { claim(site, site) }
        }
        return found
    }

    /// 是不是同一缸。門票一直在變，不看。
    private static func isSame(_ one: MuseumTank, _ two: MuseumTank) -> Bool {
        one.kind == two.kind && one.hall == two.hall && one.level == two.level && one.fish == two.fish
            && one.hasShip == two.hasShip && one.decor == two.decor
    }

    /// 停住：演到一半的直接到結果。
    public func settle() {
        fade.settle()
        tanks.forEach { $0?.settle() }
        for hall in crowds.indices { crowds[hall].settle() }
    }

    /// 過 dt 秒。太久沒畫（剛從別頁回來）不會一次跳很遠。
    public func step(_ dt: Float, halls: ClosedRange<Int>) {
        let dt = min(0.05, max(0, dt))
        time += dt
        fade.step(dt)
        for (site, tank) in tanks.enumerated() {
            // 搬去別館的，兩邊都看得到它在路上，所以不管在哪一館都要走。
            guard let tank, tank.isTravelling || halls.contains(site / Museum3DPlan.perHall) else { continue }
            tank.step(dt)
        }
        for hall in crowds.indices where halls.contains(hall) {
            let first = hall * Museum3DPlan.perHall
            let hasFish = (first..<(first + Museum3DPlan.perHall)).map { site in
                tanks.indices.contains(site) && tanks[site]?.swimmers.isEmpty == false
            }
            crowds[hall].step(dt, hasFish: hasFish, star: star.map { $0 - first })
        }
    }

    /// 水草、海浪、船用的時間（秒）。
    public var clock: Float { time }

    /// 這幾館要畫的東西。還沒開的下一館是工地，halls 有包到才畫。
    public func frame(halls: ClosedRange<Int>) -> Frame {
        var frame = Frame()
        func put(_ name: String, _ place: Museum3DMatrix) {
            for part in model.groups[name] ?? [] { frame.items.append(Museum3DItem(part, at: place)) }
        }
        put("sea", .identity)
        put("shore", .identity)
        put("boat", boat)
        let top = min(Museum3DPlan.mostHalls - 1, crowds.count)
        for hall in 0...top where halls.contains(hall) {
            let place = Museum3DMatrix.move(SIMD3(0, 0, Museum3DPlan.z(ofHall: hall)))
            put(hall < crowds.count ? "hall/\(hall)" : "hall/site", place)
            // 過濾設備、空地上的東西、設施不併在館裡，跟著進度換。一塊空地只畫一種，不會疊在一起。
            if hall < crowds.count, backstage.indices.contains(hall) {
                for name in backstage[hall] { put(name, place) }
            }
        }
        for (site, spot) in spots.enumerated() {
            let isSeen = halls.contains(site / Museum3DPlan.perHall)
            let at = SIMD3<Float>(spot.x, 0.02, spot.z)
            if let tank = tanks[site] {
                if isSeen || tank.isTravelling { frame.items += tank.items(at: .move(at + tank.offset)) }
            } else if isSeen, !isLeaving(site) {
                let place = Museum3DMatrix.move(at)
                for var item in wrecks[spot.isBack] ?? [] {
                    item.place = place * item.place
                    frame.items.append(item)
                }
            }
        }
        if let star, halls.contains(star / Museum3DPlan.perHall), let tank = tanks[star] {
            // 招牌跟著缸走，缸變大時一起讓開。
            let spot = spots[star], size = tank.room
            let z: Float = spot.isBack ? size.z / 2 - 0.1 : 0.4 - size.z / 2
            let beside = SIMD3<Float>(spot.x + size.x / 2 + 0.42, 0, spot.z + z)
            put("sign", .move(beside + tank.offset))
        }
        for crowd in crowds where halls.contains(crowd.hall) {
            let people = crowd.items(bones: &frame.bones)
            frame.items += people
        }
        return frame
    }

    /// 這個缸位的缸剛被提起來要搬走，還沒離開。這時候先不擺空的缸，兩個疊在同一個地方會閃。
    private func isLeaving(_ site: Int) -> Bool {
        let spot = spots[site]
        for (other, tank) in tanks.enumerated() {
            guard let tank, tank.isTravelling else { continue }
            let offset = tank.offset
            let x: Float = spots[other].x + offset.x - spot.x
            let z: Float = spots[other].z + offset.z - spot.z
            if abs(x) < Self.close, abs(z) < Self.close, offset.y < Self.cleared { return true }
        }
        return false
    }

    /// 碼頭邊的沉船，會晃。
    private var boat: Museum3DMatrix {
        let at = SIMD3<Float>(-10.6, sin(time * 0.8) * 0.05 - 0.72, 4.6)
        let sway = sin(time * 0.6) * 0.03
        return Museum3DMatrix.move(at).then(.turn(y: 0.5)).then(.turn(z: sway)).then(.grow(SIMD3(1.7, 1.7, 1.7)))
    }
}
