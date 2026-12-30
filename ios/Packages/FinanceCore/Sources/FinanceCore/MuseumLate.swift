import Foundation

// 後面四樣設施（docs/經營成本與設施-規劃-2026-12-30.md 第四段）。全館各一座，各 0 到 3 級，
// 價錢、升不升得起、升級都走設施那一套（MuseumFacility.swift 的 facilityPrice、canUpgradeFacility、upgradeFacility）。
//   飼料間（開始有開銷以後）：飼料少 20／35／50%。跟飼育員是接著省的：飼育員先省，剩下的飼料間再省，
//           兩個都滿級剩原本的 15%，不會變成 0。算法在 MuseumCosts.feed。
//   導覽板（開到第 3 館以後）：對上今天客人的那幾缸（招牌缸對上的、導覽員帶去的），每一缸多賣的那一份再多 25／50／100%。
//           導覽員是「多帶幾缸」，導覽板是「每一缸多賣更多」，兩個一起有才乘得起來。沒有一缸對上就沒有用。
//   繁殖室（開到第 5 館以後）：每 5／4／3 個開館日生一隻小魚，留在繁殖室等玩家接走（放進缸或收起來，都不用門票）。
//           生的是館裡已經有的小魚、中魚；有 10／20／30% 的機會生一隻大魚（買得到的大魚裡挑）。
//           繁殖室最多留 3 隻，滿了就先不生，天數停在「該生了」，接走一隻以後下一個開館日就生。
//           小魚不能賣，魚不會死。生哪一種照「生過幾隻」算，重跑幾次都一樣。
//   表演池（開到第 5 館以後）：每週（週一到週日）第一個開館日是特展日，那天門票多賣 50／100／150%。
//           一週最多一場，整週沒開館就沒有，不累積、不補。店和休息區照那天賣的門票算，所以特展日店也多賣。
//           哪一週辦過記在 MuseumState.showWeek，有沒有表演池都記：週三才蓋好，那一週的第一個開館日已經過了，下週才有。
// 數值在 MuseumParams，跟試玩版一樣，MuseumGoldenTests 會逐步比對。

extension MuseumRules {
    // MARK: - 能不能蓋

    /// 這樣設施現在能不能蓋了。售票亭、過濾機房一開始就能；飼料間要開始有開銷；
    /// 導覽板、繁殖室、表演池看開到第幾館（MuseumParams.fromHalls）。
    public static func facilityIsOpen(
        _ facility: MuseumFacility, state: MuseumState, params: MuseumParams = .standard
    ) -> Bool {
        guard state.halls >= params.fromHalls(of: facility) else { return false }
        return facility != .pantry || MuseumCosts.isCharging(state, params: params)
    }

    // MARK: - 繁殖室

    /// 繁殖室還放得下幾隻小魚。還沒蓋是 0。
    public static func nurseryRoom(_ state: MuseumState, params: MuseumParams = .standard) -> Int {
        state.nurseryLevel > 0 ? max(0, params.nurseryRoom - state.babies.count) : 0
    }

    /// 再過幾個開館日生下一隻。還沒蓋是 nil。
    /// 0 是該生了、在等位子：繁殖室滿了，接走一隻以後下一個開館日就生。
    public static func daysToBaby(_ state: MuseumState, params: MuseumParams = .standard) -> Int? {
        guard state.nurseryLevel > 0 else { return nil }
        return max(0, params.nurseryDays(level: state.nurseryLevel) - state.breedDays)
    }

    /// 館裡有哪幾種魚（缸裡的和收起來的），照目錄的順序。這一版不認得的不算。
    static func ownedFish(_ state: MuseumState) -> [MuseumFish] {
        var held = Set(state.store)
        for tank in state.sites.compactMap({ $0 }) {
            held.formUnion(tank.fish)
        }
        return (MuseumFish.all + MuseumFish.little).filter { held.contains($0.id) }
    }

    /// 繁殖室平常會生的：館裡有的小魚和中魚。只有大魚的話就生那幾種大魚。
    static func breedable(_ state: MuseumState) -> [MuseumFish] {
        let owned = ownedFish(state)
        let small = owned.filter { $0.size != .large }
        return small.isEmpty ? owned : small
    }

    /// 偶爾會生的大魚：現在店裡買得到的那幾種（深海館的要開了深海館才有），館裡沒有的也會出。
    static func rareBabies(_ state: MuseumState, params: MuseumParams = .standard) -> [MuseumFish] {
        MuseumFish.all.filter { $0.size == .large && isOnSale($0, state: state, params: params) }
    }

    /// 下一隻會是哪一種。照「生過幾隻」算，同一個存檔重跑幾次都一樣。館裡一條魚都沒有是 nil。
    static func nextBaby(_ state: MuseumState, params: MuseumParams = .standard) -> String? {
        let hash = MuseumIncome.stableHash("baby\(state.bornCount)")
        let roll = Int(hash % 100)
        let pick = Int((hash / 100) % 1_000_000)
        let rare = rareBabies(state, params: params)
        if roll < params.percent(of: .nursery, level: state.nurseryLevel), !rare.isEmpty {
            return rare[pick % rare.count].id
        }
        let usual = breedable(state)
        return usual.isEmpty ? nil : usual[pick % usual.count].id
    }

    /// 過了一個開館日：天數加一，到了而且還放得下就生一隻，回傳生的是哪一種。
    /// 滿了就停在該生的天數等，不會多算也不會歸零。只有換日（settleBill）會叫。
    static func breed(_ state: inout MuseumState, params: MuseumParams = .standard) -> String? {
        let period = params.nurseryDays(level: state.nurseryLevel)
        guard state.nurseryLevel > 0, period > 0 else { return nil }
        state.breedDays = min(period, state.breedDays + 1)
        guard state.breedDays >= period, state.babies.count < params.nurseryRoom,
              let baby = nextBaby(state, params: params) else { return nil }
        state.babies.append(baby)
        state.bornCount = MuseumLimit.clamp(state.bornCount + 1)
        state.breedDays = 0
        return baby
    }

    /// 把繁殖室的第 index 隻放進這個缸，不用門票。缸放不下、沒有這一隻都不動。
    @discardableResult
    public static func placeBaby(
        at index: Int, to site: Int, state: inout MuseumState, params: MuseumParams = .standard
    ) -> Bool {
        guard state.babies.indices.contains(index), let tank = state.tank(at: site) else { return false }
        let id = state.babies[index]
        guard room(in: tank, params: params) >= (MuseumFish.named(id)?.size.slots ?? 1) else { return false }
        state.babies.remove(at: index)
        state.sites[site]?.fish.append(id)
        return true
    }

    /// 把繁殖室的第 index 隻收起來（跟從缸裡收起來的放在一起，之後放回缸裡不用門票）。沒有這一隻不動。
    @discardableResult
    public static func storeBaby(at index: Int, state: inout MuseumState) -> Bool {
        guard state.babies.indices.contains(index) else { return false }
        state.store.append(state.babies.remove(at: index))
        return true
    }
}

extension MuseumCosts {
    // MARK: - 飼料間

    /// 飼育員、飼料間各是這一級的話，飼料一共少百分之幾（不滿 1% 的零頭不算）。
    /// 接著省：30% 再 20% 是 44%，不是 50%。兩個都滿級是 85%。
    public static func feedCut(keeperLevel: Int, pantryLevel: Int, params: MuseumParams = .standard) -> Int {
        let left = (100 - params.keeperPercent(level: keeperLevel))
            * (100 - params.percent(of: .pantry, level: pantryLevel))
        return 100 - (left + 99) / 100
    }

    /// 現在飼料一共少百分之幾。
    public static func feedCut(_ state: MuseumState, params: MuseumParams = .standard) -> Int {
        feedCut(keeperLevel: state.duty(of: .keeper), pantryLevel: state.pantryLevel, params: params)
    }

    /// 飼料間再升一級，開館一天少付幾張飼料。滿級、還沒有飼料、省不到一張都是 0。
    public static func pantrySaving(_ state: MuseumState, params: MuseumParams = .standard) -> Int {
        guard state.pantryLevel < params.topLevel(of: .pantry) else { return 0 }
        let keeper = state.duty(of: .keeper)
        return feed(state, keeperLevel: keeper, pantryLevel: state.pantryLevel, params: params)
            - feed(state, keeperLevel: keeper, pantryLevel: state.pantryLevel + 1, params: params)
    }
}

extension MuseumCosts {
    /// 飼料間現在升划不划算：省得到，而且 pantryPaybackDays（50）個開館日內省得回這一級的門票價。
    /// 「下一樣」那張卡（nextFacility、nextSide）只在划算的時候提飼料間；不划算也還是可以自己升。
    public static func pantryIsWorth(_ state: MuseumState, params: MuseumParams = .standard) -> Bool {
        guard let price = MuseumRules.facilityPrice(.pantry, state: state, params: params) else { return false }
        let saving = pantrySaving(state, params: params)
        return saving > 0 && price.tickets <= saving * params.pantryPaybackDays
    }
}

extension MuseumIncome {
    // MARK: - 導覽板

    /// 這種客人來的那天，哪幾個缸位對上了：招牌缸（有對上的話）在前，再來是導覽員帶去的。
    public static func hitSites(
        _ guest: MuseumGuest, state: MuseumState, params: MuseumParams = .standard
    ) -> [Int] {
        var sites: [Int] = []
        if starHits(guest, state: state, params: params), state.sites.indices.contains(state.star) {
            sites.append(state.star)
        }
        return sites + guidedSites(guest, state: state, params: params)
    }

    /// 人氣是 popularity 的缸對上客人的時候，導覽板讓它再多賣幾張。沒有導覽板是 0。
    static func boardExtra(_ popularity: Int, state: MuseumState, params: MuseumParams) -> Int {
        rounded(popularity * params.percent(of: .board, level: state.boardLevel))
    }

    // MARK: - 表演池

    /// 這一天有開館的話是不是特展日：這一週（週一到週日）還沒有開過館，這一天就是。
    /// 有沒有表演池另外看（MuseumState.poolLevel）。時鐘倒退到以前的週不算。
    public static func isShowDay(_ day: String, state: MuseumState, days: Days) -> Bool {
        Reconcile.weekStart(of: day, days: days) > (state.showWeek ?? "")
    }

    /// 從這一天算起，最快哪一天會是特展日：這一週還沒開過館就是這一天（要有開館），開過了就是下週一。
    public static func nextShowDay(from day: String, state: MuseumState, days: Days) -> String {
        if isShowDay(day, state: state, days: days) { return day }
        return days.adding(days: 7, to: Reconcile.weekStart(of: day, days: days))
    }

    /// 舊的問法，不知道這一週開過館沒有，只回答這一天是不是週一。請改用 isShowDay(_:state:days:)。
    @available(*, deprecated, message: "改用 isShowDay(_:state:days:)")
    public static func isShowDay(_ day: String, days: Days, params: MuseumParams = .standard) -> Bool {
        Reconcile.weekStart(of: day, days: days) == day
    }

    /// 舊的問法，不知道這一週開過館沒有，回的是這一天或之後的第一個週一。請改用 nextShowDay(from:state:days:)。
    @available(*, deprecated, message: "改用 nextShowDay(from:state:days:)")
    public static func nextShowDay(from day: String, days: Days, params: MuseumParams = .standard) -> String {
        let start = Reconcile.weekStart(of: day, days: days)
        return start == day ? day : days.adding(days: 7, to: start)
    }

    /// 現在這樣擺，這一天的結算單：來哪一種客人、是不是特展日都照日期算。畫面預估今天用這個。
    public static func bill(
        _ state: MuseumState, on day: String, days: Days, params: MuseumParams = .standard
    ) -> MuseumBill {
        bill(
            state, guest: guest(on: day, state: state, days: days),
            show: isShowDay(day, state: state, days: days), params: params
        )
    }
}
