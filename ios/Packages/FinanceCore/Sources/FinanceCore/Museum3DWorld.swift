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
    private var tanks: [Museum3DTank?] = []
    private var crowds: [Museum3DCrowd] = []
    private var star: Int?
    private var time: Float = 0

    public init(_ model: Museum3DModel) {
        self.model = model
    }

    /// 換成這個進度。只有變了的缸會重組，魚留在原來的地方。
    /// grows：新蓋的、變大的缸要不要長出來。停住的時候給 false。
    public func show(_ state: MuseumState, guest: MuseumGuest, grows: Bool) {
        let isFirst = tanks.isEmpty
        spots = Museum3DPlan.spots(state)
        tanks = state.sites.enumerated().map { site, tank in
            guard let tank else { return nil }
            if tanks.indices.contains(site), let old = tanks[site], old.shape == Museum3DTank.shape(of: tank, site: site) {
                old.stock(tank.fish)
                return old
            }
            let fresh = Museum3DTank(tank, site: site, model: model)
            if grows, !isFirst { fresh.grow() }
            return fresh
        }
        star = tanks.indices.contains(state.star) && tanks[state.star] != nil ? state.star : nil

        let each = MuseumIncome.popularities(state)
        crowds = Array(crowds.prefix(state.halls))
        for hall in 0..<state.halls {
            if crowds.count <= hall { crowds.append(Museum3DCrowd(hall: hall, kind: guest)) }
            let total = each.dropFirst(hall * Museum3DPlan.perHall).prefix(Museum3DPlan.perHall).reduce(0, +)
            crowds[hall].gather(guest, count: Museum3DCrowd.size(total), model: model)
        }
    }

    /// 停住：長到一半的缸直接長好。
    public func settle() { tanks.forEach { $0?.settle() } }

    /// 過 dt 秒。太久沒畫（剛從別頁回來）不會一次跳很遠。
    public func step(_ dt: Float, halls: ClosedRange<Int>) {
        let dt = min(0.05, max(0, dt))
        time += dt
        for (site, tank) in tanks.enumerated() where halls.contains(site / Museum3DPlan.perHall) { tank?.step(dt) }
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
            put(
                hall < crowds.count ? "hall/\(hall)" : "hall/site",
                .move(SIMD3(0, 0, Museum3DPlan.z(ofHall: hall)))
            )
        }
        for (site, spot) in spots.enumerated() where halls.contains(site / Museum3DPlan.perHall) {
            let place = Museum3DMatrix.move(SIMD3(spot.x, 0.02, spot.z))
            guard let tank = tanks[site] else {
                put("plot", place)
                continue
            }
            let grown = tank.rise == 1 ? place : place.then(.grow(SIMD3(1, tank.rise, 1)))
            for var item in tank.parts {
                item.place = grown * item.place
                frame.items.append(item)
            }
            frame.items += tank.fishItems(at: grown)
        }
        if let star, halls.contains(star / Museum3DPlan.perHall) {
            let spot = spots[star]
            let z = spot.z + (spot.isBack ? spot.d / 2 - 0.1 : 0.4 - spot.d / 2)
            put("sign", .move(SIMD3(spot.x + spot.w / 2 + 0.42, 0, z)))
        }
        for crowd in crowds where halls.contains(crowd.hall) {
            let people = crowd.items(bones: &frame.bones)
            frame.items += people
        }
        return frame
    }

    /// 碼頭邊的沉船，會晃。
    private var boat: Museum3DMatrix {
        let at = SIMD3<Float>(-10.6, sin(time * 0.8) * 0.05 - 0.72, 4.6)
        let sway = sin(time * 0.6) * 0.03
        return Museum3DMatrix.move(at).then(.turn(y: 0.5)).then(.turn(z: sway)).then(.grow(SIMD3(1.7, 1.7, 1.7)))
    }
}
