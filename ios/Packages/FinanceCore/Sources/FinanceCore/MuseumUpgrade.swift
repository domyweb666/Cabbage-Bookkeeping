import Foundation

/// 玩過舊水族館的人換到經營水族館：珍珠換門票，來過的魚收進收起來那區，買過的造景每種可以免費放一次。
/// 舊的 AquariumState 一個字都不改，存檔壞掉時可以重換。
public enum MuseumUpgrade {
    /// 已經有館就用原來的，沒有才從舊的換，所以每次打開 app 都可以叫，珍珠不會換兩次。
    /// 接手水族館之前的存檔會在這裡補上接手那一天（MuseumTakeover.adopt），補過就不再動。
    public static func museum(
        _ existing: MuseumState?, from old: AquariumState, on day: String, params: MuseumParams = .standard
    ) -> MuseumState {
        var state = existing ?? convert(old, on: day, params: params)
        MuseumTakeover.adopt(&state, on: day)
        return state
    }

    /// 舊水族館真的有過的魚，照圖鑑的順序。開館送的兩種，以前沒來過就不算。
    public static func keptFish(from old: AquariumState) -> [String] {
        // 來過但還沒揭曉的也算來過，換版本不能讓牠不見。
        var seen = Set(old.visits.keys).union(old.settled.keys)
        seen.formUnion(old.guests.compactMap(\.fish))
        if old.isOpen(.fixed) { seen.insert("F01") } // 開過固定缸的人，海葵留著。
        return MuseumFish.all.map(\.id).filter { seen.contains($0) }
    }

    /// 換一份新的。沒玩過舊水族館的人，換出來就是剛開館的樣子。
    public static func convert(
        _ old: AquariumState, on day: String, params: MuseumParams = .standard
    ) -> MuseumState {
        var state = MuseumState(openedOn: day, params: params)
        state.tickets += MuseumLimit.clamp(old.pearls) * params.ticketsPerPearl

        // 第一缸已經有的不要再給一條。
        let placed = Set(state.sites.compactMap { $0 }.flatMap(\.fish))
        state.store = keptFish(from: old).filter { !placed.contains($0) }

        state.decor = old.decor.keys.sorted()
        state.decorStock = MuseumState.stock(from: state.decor)
        state.freeShips = old.decor[Decor.shipID] == nil ? 0 : 1

        // 這一週對過帳、上個月月結過的，已經拿過珍珠，不再給一次材料。
        state.lastReconcileWeek = old.lastPearlWeek
        state.closedMonths = old.closedMonths.keys.sorted()
        return state
    }
}
