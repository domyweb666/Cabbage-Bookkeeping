import FinanceCore
import SwiftUI

/// 館這一頁按下去要做的事。改館一律透過 LedgerModel.updateMuseum 和 FinanceCore 的規則。
extension MuseumView {
    /// 畫面測試帶 -museumStill：立體的館停住，看魚的按鈕也不淡掉。
    static let isStill: Bool = {
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains("-museumStill")
        #else
        return false
        #endif
    }()

    /// 畫面測試要拍做完那一句的時候帶 -museumSlowNote，那一句才會留到拍得到。
    static let holdsNotes = ProcessInfo.processInfo.arguments.contains("-museumSlowNote")

    /// 畫面測試的示範資料（-museumDemo）不出信和舊玩家的說明，免得每一條測試都要先按掉；要測的帶 -museumIntro。
    static let showsIntro: Bool = {
        AppConfig.current.museumDemo == nil || ProcessInfo.processInfo.arguments.contains("-museumIntro")
    }()

    /// 退到背景、推了收藏時不用一直畫。
    var isMoving: Bool { !Self.isStill && !reduceMotion && scenePhase == .active && !showsDex }

    func hasRecorded(_ state: MuseumState) -> Bool {
        guard let day = state.today, day.day == model.today else { return false }
        return day.isRecorded
    }

    /// 昨天沒記帳。今天才開館的人沒有昨天。
    func hasMissed(_ state: MuseumState) -> Bool {
        guard let opened = state.openedOn, opened < model.today else { return false }
        return state.lastDay != model.days.adding(days: -1, to: model.today)
    }

    func canLook(_ panel: MuseumView.Panel, _ state: MuseumState) -> Bool {
        guard case .tank(let site) = panel, MuseumScene.isAvailable else { return false }
        return state.tank(at: site)?.fish.isEmpty == false
    }

    /// 第一次進來停在招牌缸那一館。從收藏回來時不動。
    func enter() {
        model.tickMuseum()
        // 星等跟慶祝過的對齊。升星都是在這一頁按出來的，當下就說過了，這裡不用再說。
        model.noteMuseumStars()
        guard !hasOpened else { return }
        hasOpened = true
        hall = min(model.museum.halls - 1, MuseumRules.hall(ofSite: model.museum.star))
    }

    /// 讀螢幕的「返回」手勢：退掉搬家。館是分頁，沒有上一頁。
    func leave() {
        mode = nil
    }

    // MARK: 信、星等

    /// 等自動彈出的記一筆和別的視窗都收了才出來。
    func offerIntro() async {
        guard wantsIntro, intro == nil else { return }
        repeat {
            try? await Task.sleep(for: Motion.hallIntroPoll)
            if Task.isCancelled { return }
        } while MuseumScreens.hasPresented
        guard wantsIntro, intro == nil, let kind = MuseumTakeover.intro(model.museum) else { return }
        mode = nil
        intro = MuseumIntroCard(kind, state: model.museum)
    }

    /// 按了「開始布置」或「知道了」。
    func acceptIntro(_ card: MuseumIntroCard) {
        if model.markMuseumIntroSeen(), card.kind == .letter {
            Haptics.museumOpened()
            say(Words.Takeover.letterSaid)
        }
        intro = nil
    }

    /// 舊玩家的說明往下滑掉也算看過。
    func introClosed() {
        model.markMuseumIntroSeen()
    }

    func openStars() {
        Haptics.selected()
        mode = nil
        afterPanel { showsStars = true }
    }

    // MARK: 選

    /// 換館。搬家時可以換到別館再選；還沒開的館沒有缸位，選到就算取消。
    func select(_ next: Int, _ state: MuseumState) {
        guard next != hall else { return }
        closePanel()
        Haptics.selected()
        if next >= state.halls { mode = nil }
        burst = nil
        hall = next
    }

    /// 視窗開著時點館：點到正在看的那一缸就全螢幕看魚，點別的地方收掉視窗。
    func tapCanvas(_ site: Int?, _ state: MuseumState) {
        guard showsPanel else {
            if let site { tapSite(site, state) }
            return
        }
        if site == panel.site, canLook(panel, state) {
            startLook(panel.site)
        } else {
            closePanel()
        }
    }

    func tapSite(_ site: Int, _ state: MuseumState) {
        guard state.sites.indices.contains(site) else { return }
        let home = MuseumRules.hall(ofSite: site)
        guard home == hall else {
            select(home, state)
            return
        }
        switch mode {
        case .move(let held):
            mode = nil
            if held != site { move(held, to: site) }
        case nil:
            panel = state.tank(at: site) == nil ? .build(site) : .tank(site)
            showsPanel = true
        }
    }

    func closePanel() { showsPanel = false }

    /// 視窗還在往下收的時候推新的一頁，系統會吃掉那一下，之後再按也沒反應。先記著，收完再做。
    func afterPanel(_ action: @escaping () -> Void) {
        guard isPanelUp else { return action() }
        queued = action
        closePanel()
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(3))
            runQueued()
        }
    }

    func panelDismissed() {
        guard !showsPanel else { return }
        runQueued()
    }

    private func runQueued() {
        isPanelUp = showsPanel
        guard !showsPanel, let action = queued else { return }
        queued = nil
        action()
    }

    /// 換招牌：開清單，先選好客人想看的缸裡人氣最高的。一缸都對不上就停在現在的招牌。
    func chooseStar(_ state: MuseumState) {
        let guest = model.museumGuest
        let each = MuseumIncome.popularities(state)
        let wanted = state.sites.indices.filter { site in
            state.tank(at: site).map { MuseumIncome.wants(guest, tank: $0) } ?? false
        }
        mode = nil
        pickStar(wanted.max { each[$0] < each[$1] } ?? state.star)
        showsPanel = true
    }

    /// 清單上選到一缸：館跟著滑過去，看得到是哪一缸。還沒換。
    func pickStar(_ site: Int) {
        Haptics.selected()
        burst = nil
        hall = MuseumRules.hall(ofSite: site)
        panel = .star(site)
    }

    /// 今天卡的主按鈕：材料和門票都夠了。蓋缸開那個缸位的視窗，不直接蓋；開館換到那一館，下面那張卡就是開館的。
    func goGoal(_ goal: MuseumGoal, _ state: MuseumState) {
        switch goal {
        case let .build(_, site, _, _):
            Haptics.selected()
            burst = nil
            hall = MuseumRules.hall(ofSite: site)
            panel = .build(site)
            showsPanel = true
        case let .openHall(next, _, _):
            select(next, state)
        case .done:
            break
        }
    }

    func startLook(_ site: Int) {
        showsPanel = false
        // 還在飛的門票不要跟著鏡頭跑，回來也不要再演一次。
        burst = nil
        look = site
    }

    /// 看完回到那一缸的視窗。
    func endLook() {
        guard let site = look else { return }
        hall = MuseumRules.hall(ofSite: site)
        look = nil
        panel = .tank(site)
        showsPanel = true
    }

    // MARK: 改館

    /// 收門票：先存好，再演門票飛上去、到一張數字加一次。減少動態和畫面測試時直接到位。
    func collect() {
        let before = model.museum
        guard let each = model.collectTickets() else {
            fail()
            return
        }
        let after = model.museum
        // 稱號和裝修多賣的不在每一缸的清單裡，從門票多了幾張算回來。
        let extra = max(0, after.tickets - before.tickets - each.reduce(0, +))
        let total = each.reduce(0, +) + extra
        collected += total
        Haptics.museumCollected()
        if extra > 0 {
            sayExtra(total, extra: extra, state: after)
        } else {
            AccessibilityNotification.Announcement(Words.MuseumHall.collected(total)).post()
        }
        guard !reduceMotion, !MuseumScreens.isStill else { return }
        serial += 1
        let id = serial
        let star = before.star
        let usual = MuseumIncome.score(at: star, state: before)?.popularity ?? 0
        let isDouble = each.indices.contains(star) && each[star] > usual
        let next = MuseumBurst(
            id: id, each: each, star: isDouble ? star : nil, balance: after.tickets,
            // 畫不出立體的館就沒有票在飛，數字一次加上去。
            sites: MuseumScene.isAvailable ? MuseumSiteTag.sites(in: hall, state: after) : []
        )
        burst = next
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(next.length))
            guard burst?.id == id else { return }
            withAnimation(Motion.changeReduced) { burst = nil }
        }
    }

    /// 收到的門票裡有稱號、裝修多賣的：說一句各多幾張。兩種照現在的比例分，加起來一定是 extra。
    private func sayExtra(_ total: Int, extra: Int, state: MuseumState) {
        let share = MuseumIncome.popularity(state)
        let both = share.specExtra + share.refitExtra
        let spec = both > 0 ? extra * share.specExtra / both : 0
        say(Words.Takeover.collected(total, kind: share.spec.kind, spec: spec, refit: both > 0 ? extra - spec : 0))
    }

    /// 裝一樣開館布置，館外觀亮一塊。
    func installPiece() {
        guard let piece = model.installMuseumPiece() else { return fail() }
        Haptics.museumBuilt()
        tell(Words.Takeover.installed(piece))
    }

    /// 做一項裝修。
    func refit(_ refit: MuseumRefit) {
        guard model.refitMuseum(refit) else { return fail() }
        Haptics.museumPlaced()
        tell(Words.Takeover.refitSaid(refit))
    }

    /// fills 是玩家自己選了用自選材料、別種材料補。沒選就只扣同一種。
    func build(_ kind: MuseumKind, at site: Int, fills: Bool) {
        guard model.updateMuseum({ MuseumRules.build(kind, at: site, state: &$0, fills: fills) }) else {
            return fail()
        }
        Haptics.museumBuilt()
        tell(Words.MuseumHall.built(kind))
        panel = .tank(site)
    }

    /// fills 跟蓋缸一樣。
    func upgrade(_ site: Int, fills: Bool) {
        guard model.updateMuseum({ MuseumRules.upgrade(at: site, state: &$0, fills: fills) }) else {
            return fail()
        }
        Haptics.museumBuilt()
        say(Words.MuseumHall.grown)
    }

    func add(_ fish: MuseumFish, to site: Int) {
        let met = Set(SmallFishDex.shared.met.map { "s\($0)" })
        guard model.updateMuseum({ MuseumRules.addFish(fish.id, to: site, state: &$0, met: met) }) else {
            return fail()
        }
        Haptics.museumPlaced()
        tell(Words.MuseumHall.added(Words.Museum.fish(fish.id)))
    }

    func take(_ index: Int, from site: Int) {
        let fish = model.museum.tank(at: site)?.fish ?? []
        guard fish.indices.contains(index) else { return }
        guard model.updateMuseum({ MuseumRules.takeFish(at: index, from: site, state: &$0) }) else { return fail() }
        Haptics.selected()
        say(Words.MuseumHall.taken(Words.Museum.fish(fish[index])))
    }

    func addDecor(_ decor: Decor, to site: Int) {
        guard model.updateMuseum({ MuseumRules.addDecor(decor.id, to: site, state: &$0) }) else { return fail() }
        Haptics.museumPlaced()
        say(Words.MuseumHall.added(Words.AquariumShop.name(decor)))
    }

    func takeDecor(_ decor: Decor, from site: Int) {
        guard model.updateMuseum({ MuseumRules.takeDecor(decor.id, from: site, state: &$0) }) else { return fail() }
        Haptics.selected()
        say(Words.MuseumHall.taken(Words.AquariumShop.name(decor)))
    }

    func move(_ first: Int, to second: Int) {
        guard model.updateMuseum({ MuseumRules.move(from: first, to: second, state: &$0) }) else { return fail() }
        Haptics.museumMoved()
        say(Words.MuseumHall.moved)
    }

    func setStar(_ site: Int) {
        guard model.updateMuseum({ MuseumRules.setStar(site, state: &$0) }) else { return fail() }
        Haptics.selected()
        let guest = model.museumGuest
        say(Words.MuseumHall.starChanged(hits: MuseumIncome.starHits(guest, state: model.museum), guest: guest))
    }

    /// 開新館：先存好，畫面暗一下再亮，新館就在眼前。
    func openHall() {
        let next = model.museum.halls
        guard model.updateMuseum({ MuseumRules.openHall(&$0) }) else { return fail() }
        Haptics.museumOpened()
        say(Words.Takeover.hallOpened(next))
        guard !reduceMotion else { return }
        withAnimation(Motion.hallVeilIn) { isVeiled = true }
        Task { @MainActor in
            try? await Task.sleep(for: Motion.hallVeilStay)
            withAnimation(Motion.hallVeilOut) { isVeiled = false }
        }
    }

    // MARK: 說一句話

    func fail() {
        Haptics.failed()
        say(Words.MuseumHall.saveFailed)
    }

    /// 做完會讓星等變的事（修缸、放魚、還款、裝修）之後說一句。剛好升星就接在後面一起說。
    func tell(_ text: String) {
        guard let level = model.noteMuseumStars() else { return say(text) }
        let state = model.museum
        let opens = MuseumRules.nextHallStars(state) == level
        say(text + "　" + (opens ? Words.Takeover.starsUpOpens(level, hall: state.halls) : Words.Takeover.starsUp(level)))
    }

    /// stay：留多久。平常的一句話很短，換日後員工那一句比較長，留久一點。
    func say(_ text: String, stay: Duration = Motion.hallNote) {
        serial += 1
        let id = serial
        withAnimation(Motion.changeReduced) { note = Note(id: id, text: text) }
        AccessibilityNotification.Announcement(text).post()
        Task { @MainActor in
            try? await Task.sleep(for: Self.holdsNotes ? Motion.hallNoteStill : stay)
            guard note?.id == id else { return }
            withAnimation(Motion.changeReduced) { note = nil }
        }
    }
}
