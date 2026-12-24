import Foundation

// 晚上放飼料，隔天早上看誰來過（多米 2026-12-22）。規則照網頁試玩版 design/aquarium/play/rules.js。
// - 有飼料的那天晚上來一種魚：喜歡的都符合的裡面，挑最久沒來的；都沒來過就挑條件最多的。沒有抽籤。
// - 每一晚另外補一條圖鑑線索：還沒來過、最接近符合的那一種，先補沒做到的那一條。
// - 來滿 params.homeAt 次就住下來。住下來的讓給還沒住下來的先。

/// 一種魚來過的紀錄。
public struct FishVisit: Codable, Hashable, Sendable {
    public var times: Int
    /// 第一次、最後一次來的那天（yyyy-MM-dd）。
    public var first: String
    public var last: String

    public init(times: Int, first: String, last: String) {
        self.times = times
        self.first = first
        self.last = last
    }
}

/// 某一晚來的客人，還沒揭曉。
public struct NightGuest: Codable, Hashable, Sendable {
    /// 哪一天的晚上。
    public let night: String
    /// 飼料放在哪一缸（NightSpot.id）。
    public let spot: String
    /// 來的是哪一種。nil 是沒有魚來。
    public let fish: String?
    /// 補了哪一種魚的哪一條線索。
    public let clueFish: String?
    public let clue: FishWish.Key?
}

/// 放得了飼料的地方。
public struct NightSpot: Identifiable, Hashable, Sendable {
    /// 日常缸用 TankStatus.id；固定缸、儲蓄深海用 SpecialTank.rawValue。
    public let id: String
    /// nil 是日常缸。
    public let special: SpecialTank?
    /// 日常缸是哪一組分類。「這個月」那一缸是 nil。
    public let group: String?
    /// 水剩百分之幾。
    public let water: Int
    /// 擺了哪些造景（代號）。
    public let decor: Set<String>

    var tank: Fish.Tank {
        switch special {
        case .none: return .daily
        case .fixed: return .fixed
        case .deep: return .deep
        }
    }
}

/// 某一晚的樣子：哪一天、有哪些地方、深海到過多深。
public struct Night: Sendable {
    /// yyyy-MM-dd
    public let day: String
    public let spots: [NightSpot]
    public let deepest: Int

    /// tanks 是那一天的日常缸（Tanks.daily）。打開了的固定缸、夠深的儲蓄深海也放得了飼料。
    public init(day: String, tanks: [TankStatus], state: AquariumState, params: AquariumParams = .standard) {
        let placed = AquariumRules.placements(state, tanks: tanks.map(\.id))
        var spots = tanks.map { tank in
            NightSpot(
                id: tank.id, special: nil, group: tank.category?.group,
                water: tank.hasBudget ? tank.waterPercent : params.noBudgetWater,
                decor: Set(placed.filter { $0.value == tank.id }.keys)
            )
        }
        for special in SpecialTank.allCases where state.isOpen(special) {
            if special == .deep, state.deepest < params.deepSpotMin { continue }
            spots.append(NightSpot(id: special.rawValue, special: special, group: nil, water: 0, decor: []))
        }
        self.day = day
        self.spots = spots
        self.deepest = state.deepest
    }

    /// 飼料放在哪：選過的那一缸還在就是它，不然是水最多的日常缸（一樣多取前面的）。
    public func spot(bait: String?) -> NightSpot? {
        if let picked = spots.first(where: { $0.id == bait }) { return picked }
        var best: NightSpot?
        for spot in spots where spot.special == nil {
            if let now = best, now.water >= spot.water { continue }
            best = spot
        }
        return best
    }

    /// 有沒有這一組分類的缸。
    public func hasGroup(_ group: String) -> Bool {
        spots.contains { $0.group == group }
    }

    /// 這種魚真的會看的條件：沒有那一組的缸時，那一條不算。
    public func wishes(of fish: Fish) -> [FishWish] {
        fish.wishes.filter { wish in
            if case .group(let name) = wish { return hasGroup(name) }
            return true
        }
    }

    func isMet(_ wish: FishWish, at spot: NightSpot) -> Bool {
        switch wish {
        case .group(let name): return spot.group == name
        case .special(let tank): return spot.special == tank
        case .waterAtLeast(let percent): return spot.water >= percent
        case .waterBelow(let percent): return spot.water < percent
        case .decor(let any): return any.contains { spot.decor.contains($0) }
        case .day(let number): return Days.number(of: day) >= number
        case .depth(let percent): return deepest >= percent
        }
    }

    /// 還沒做到的那幾條。
    func missing(_ fish: Fish, at spot: NightSpot) -> [FishWish] {
        wishes(of: fish).filter { !isMet($0, at: spot) }
    }

    func comes(_ fish: Fish, to spot: NightSpot) -> Bool {
        fish.tank == spot.tank && missing(fish, at: spot).isEmpty
    }
}

/// 揭曉一位客人之後的樣子。
public struct NightReveal: Hashable, Sendable {
    public let guest: NightGuest
    /// 來的是誰。nil 是那一晚沒有魚來。
    public let fish: Fish?
    /// 連這次一共來過幾次。
    public let times: Int
    /// 這次來滿了，住下來。
    public let movedIn: Bool

    public var isNew: Bool { times == 1 }
}

public enum AquariumNight {
    /// 有飼料、已經過了一晚、還沒算的那一晚。沒有就是 nil。
    public static func due(_ state: AquariumState, today: String) -> String? {
        guard state.hasStarted, let fed = state.lastFedDay, today > fed, fed > (state.lastNight ?? "") else {
            return nil
        }
        return fed
    }

    /// 算那一晚誰來，排進還沒揭曉的客人。選過的缸用掉，下一晚回到自動。
    public static func settle(_ state: inout AquariumState, night: Night) {
        guard night.day > (state.lastNight ?? ""), let spot = night.spot(bait: state.bait) else { return }
        let fish = whoComes(state, to: spot, night: night)
        let hint = clue(state, at: spot, night: night, coming: fish)
        state.guests.append(NightGuest(
            night: night.day, spot: spot.id, fish: fish?.id, clueFish: hint?.fish.id, clue: hint?.key
        ))
        state.lastNight = night.day
        state.bait = nil
    }

    /// 揭曉最早的那一位：記進圖鑑，補上線索，來滿次數就住下來。沒有客人回 nil。
    public static func reveal(_ state: inout AquariumState, params: AquariumParams = .standard) -> NightReveal? {
        guard !state.guests.isEmpty else { return nil }
        let guest = state.guests.removeFirst()
        if let id = guest.clueFish, let key = guest.clue, !(state.clues[id] ?? []).contains(key) {
            state.clues[id, default: []].append(key)
        }
        guard let fish = guest.fish.flatMap(Fish.named) else {
            return NightReveal(guest: guest, fish: nil, times: 0, movedIn: false)
        }
        let visit = record(fish, on: guest.night, state: &state, params: params)
        return NightReveal(guest: guest, fish: fish, times: visit.times, movedIn: visit.movedIn)
    }

    /// 記一次「來過」：次數加一，來滿 params.homeAt 次就住下來。每週喊價的寄居蟹也走這裡。
    /// 回傳連這次一共來過幾次、是不是這次住下來的。
    static func record(
        _ fish: Fish, on day: String, state: inout AquariumState, params: AquariumParams = .standard
    ) -> (times: Int, movedIn: Bool) {
        var visit = state.visits[fish.id] ?? FishVisit(times: 0, first: day, last: day)
        visit.times += 1
        visit.last = max(visit.last, day)
        state.visits[fish.id] = visit
        let movedIn = visit.times >= params.homeAt && !state.livesHere(fish)
        if movedIn { state.settled[fish.id] = day }
        return (visit.times, movedIn)
    }

    // MARK: - 誰來、補哪一條

    /// 還沒揭曉的也算來過，不然連著幾晚沒看會是同一種。
    static func whoComes(_ state: AquariumState, to spot: NightSpot, night: Night) -> Fish? {
        struct Candidate {
            let fish: Fish
            let lives: Int
            let last: String
            let wishes: Int
        }
        let list = Fish.all.filter { night.comes($0, to: spot) }.map { fish in
            let queued = state.guests.filter { $0.fish == fish.id }.map(\.night).max() ?? ""
            return Candidate(
                fish: fish, lives: state.livesHere(fish) ? 1 : 0,
                last: max(state.visits[fish.id]?.last ?? "", queued), wishes: night.wishes(of: fish).count
            )
        }
        // 比到完全一樣就照目錄順序：只有真的比較好才換掉前面的。
        var best: Candidate?
        for item in list {
            if let now = best {
                let isBetter = (item.lives, item.last, -item.wishes) < (now.lives, now.last, -now.wishes)
                if !isBetter { continue }
            }
            best = item
        }
        return best?.fish
    }

    /// 這一晚補的線索。只補會來日常缸的魚：固定缸、深海的條件圖鑑一開始就寫出來了。
    static func clue(
        _ state: AquariumState, at spot: NightSpot, night: Night, coming: Fish?
    ) -> (fish: Fish, key: FishWish.Key)? {
        guard spot.special == nil else { return nil }
        var best: (fish: Fish, key: FishWish.Key, missing: Int, known: Int)?
        for fish in Fish.of(.daily) where fish.id != coming?.id && !hasCome(fish, state: state) {
            let missing = night.missing(fish, at: spot)
            let known = knownClues(of: fish, state: state)
            guard !missing.isEmpty,
                  let next = (missing + night.wishes(of: fish)).first(where: { !known.contains($0.key) }) else { continue }
            if let now = best, (missing.count, -known.count) >= (now.missing, -now.known) { continue }
            best = (fish, next.key, missing.count, known.count)
        }
        return best.map { ($0.fish, $0.key) }
    }

    private static func hasCome(_ fish: Fish, state: AquariumState) -> Bool {
        state.hasMet(fish) || state.guests.contains { $0.fish == fish.id }
    }

    private static func knownClues(of fish: Fish, state: AquariumState) -> Set<FishWish.Key> {
        let queued = state.guests.filter { $0.clueFish == fish.id }.compactMap(\.clue)
        return Set((state.clues[fish.id] ?? []) + queued)
    }
}
