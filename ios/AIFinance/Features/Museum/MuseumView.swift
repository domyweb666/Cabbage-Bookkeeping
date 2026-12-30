import FinanceCore
import SwiftUI

/// 水族館分頁，自己藏導覽列。
/// 中間是立體的館（MuseumStage），上面資源列和換館（MuseumHUD），下面今天卡（MuseumTodayCard）和分頁列；
/// 點缸位從下面升起蓋缸或缸內的視窗，上面留著看那一缸。
struct MuseumView: View {
    /// 從下面升起的視窗。蓋好缸直接換成那一缸，視窗不收。
    enum Panel: Equatable {
        case build(Int)
        case tank(Int)
        /// 換招牌，裡面是現在選到的那一缸，鏡頭跟著它走。
        case star(Int)

        var site: Int {
            switch self {
            case .build(let site), .tank(let site), .star(let site): site
            }
        }
    }

    struct Note: Equatable {
        let id: Int
        let text: String
    }

    private static let half = PresentationDetent.fraction(Theme.Part.hallSheetShare)

    @Environment(LedgerModel.self) var model
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.scenePhase) var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.openReconcile) private var openReconcile
    @Environment(\.closeMonth) private var closeMonth
    /// 從舊水族館換過來、「水族館改版了」那一頁還沒看。看完才輪到開場的卡。
    @AppStorage(MuseumLayer.welcomeKey) private var isWelcomeWaiting = false

    private let onTab: (RootTab) -> Void
    private let onEntry: () -> Void

    // 動作在 MuseumView+Actions.swift，所以下面這些不是 private。

    @State var hasOpened = false
    @State var hall = 0
    @State var mode: MuseumMode?
    /// 視窗收掉的時候內容還要留著，所以開沒開另外記。
    @State var panel = Panel.tank(0)
    @State var showsPanel = false
    /// 視窗還在畫面上，包含正在往下收的那一下。
    @State var isPanelUp = false
    /// 等視窗收完才做的事。
    @State var queued: (() -> Void)?
    @State var look: Int?
    @State var showsDex = false
    /// 今天在這一頁收了幾張。
    @State var collected = 0
    @State var burst: MuseumBurst?
    @State var note: Note?
    @State var serial = 0
    @State var isVeiled = false
    /// 星等、開館布置、裝修那個視窗。
    @State var showsStars = false
    /// 設施（售票亭、過濾機房）和今天的門票怎麼算那個視窗。
    @State var showsFacility = false
    /// 空地（紀念品店、小吃部、休息區）的視窗，和它是第幾館的。動作在 MuseumView+Lots.swift。
    @State var lot: MuseumLotPick?
    /// 第一次有開銷的說明。
    @State var showsCostsNote = false
    /// 說過了沒有。畫面測試每次打開都從頭（Preferences.forget）。
    @AppStorage(MuseumLayer.costsNoteKey) var hasToldCosts = false
    /// 這次打開 app 才剛說過開銷。同一次就不接著說員工，免得連跳兩個。
    @State var toldCostsNow = false
    /// 設施視窗裡員工那一區要不要排最上面（從「看員工」進來）。
    @State var facilityStaffFirst = false
    /// 直接開的一樣設施、一位員工的視窗（館上面那一條、立體畫面）。動作在 MuseumView+Costs.swift。
    @State var facility: MuseumFacilityPick?
    @State var staff: MuseumStaffPick?
    /// 第一次能請人的說明。動作在 MuseumView+Staff.swift。
    @State var showsStaffNote = false
    @AppStorage(MuseumLayer.staffNoteKey) var hasToldStaff = false
    /// 換日後員工做了什麼，說過的那一份。
    @State var toldStaffReport: MuseumStaffReport?
    /// 一打開先看的信（或舊玩家的說明）。
    @State var intro: MuseumIntroCard?
    @State private var hudBottom: CGFloat = 0
    @State private var dockHeight: CGFloat = 0
    @State private var ticketPoint = CGPoint.zero

    init(onTab: @escaping (RootTab) -> Void, onEntry: @escaping () -> Void) {
        self.onTab = onTab
        self.onEntry = onEntry
    }

    var body: some View {
        let state = model.museum
        GeometryReader { outer in
            let safe = outer.safeAreaInsets
            GeometryReader { screen in
                page(state, size: screen.size, safe: safe)
            }
            .ignoresSafeArea()
        }
        // 彈出視窗裡的鍵盤不要算進下面的安全區，分頁列才不會被頂上來、鏡頭也不會跟著動。
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .background(Theme.hallSea.ignoresSafeArea())
        // 只給收藏頁左上的返回鈕用。
        .navigationTitle(Words.Aquarium.title)
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(isPresented: $showsDex) { CollectionView() }
        .sheet(isPresented: $showsPanel, onDismiss: panelDismissed) { panelSheet(state) }
        .onChange(of: showsPanel) { _, isUp in
            if isUp { isPanelUp = true }
        }
        .sheet(isPresented: $showsStars) { starsSheet(state) }
        .sheet(item: $intro, onDismiss: introClosed) { card in
            MuseumLetterSheet(card: card) { acceptIntro(card) }
        }
        .task(id: wantsIntro) { await offerIntro() }
        .sheet(isPresented: $showsFacility) { facilitySheet(state) }
        .sheet(item: $lot) { pick in lotSheet(state, hall: pick.hall) }
        .sheet(item: $facility) { pick in facilityDetailSheet(state, pick.facility) }
        .sheet(item: $staff) { pick in staffSheet(state, pick.kind) }
        .alert(Words.Costs.noteTitle, isPresented: $showsCostsNote) {
            Button(Words.Costs.noteGo) { openFacilityAfterNote() }
            Button(Words.Costs.noteOK, role: .cancel) {}
        } message: {
            Text(Words.Costs.noteBody)
        }
        .task(id: wantsCostsNote) { await offerCostsNote() }
        .alert(Words.Staff.noteTitle, isPresented: $showsStaffNote) {
            Button(Words.Staff.noteGo) { openStaffAfterNote() }
            Button(Words.Staff.noteOK, role: .cancel) {}
        } message: {
            Text(Words.Staff.noteBody)
        }
        .task(id: wantsStaffNote) { await offerStaffNote() }
        .task(id: model.museumStaffReport) { await tellStaffReport() }
        .onAppear { enter() }
        .onChange(of: model.today) {
            collected = 0
            model.tickMuseum()
        }
        .accessibilityAction(.escape) { leave() }
    }

    // MARK: - 畫面

    /// 還沒看過信、別的說明也都看完了。MuseumView+Actions.swift 也要問，所以不是 private。
    var wantsIntro: Bool {
        Self.showsIntro && !isWelcomeWaiting && !model.loadFailed && MuseumTakeover.intro(model.museum) != nil
    }

    /// 開始有開銷了、還沒說過，信和改版說明也都看完了。
    var wantsCostsNote: Bool {
        return AppConfig.current.costsNotice && !hasToldCosts && !isWelcomeWaiting && !wantsIntro && intro == nil
            && !model.loadFailed && MuseumCosts.isCharging(model.museum)
    }

    /// 能請人了、還沒說過，前面幾個說明也都看完了。
    var wantsStaffNote: Bool {
        return AppConfig.current.staffNotice && !hasToldStaff && !isWelcomeWaiting && !wantsIntro && intro == nil
            && !model.loadFailed && !wantsCostsNote && !showsCostsNote && !toldCostsNow
            && MuseumRules.staffIsOpen(model.museum)
    }

    private var dockShare: CGFloat {
        typeSize.isAccessibilitySize ? Theme.Part.hallDockShareLarge : Theme.Part.hallDockShare
    }

    private func page(_ state: MuseumState, size: CGSize, safe: EdgeInsets) -> some View {
        MuseumLookPassage(site: look, isInstant: AppConfig.current.inMemory) {
            hallPage(state, size: size, safe: safe)
        } look: { site in
            MuseumLookView(
                state: state, site: site, safe: safe, isMoving: isMoving,
                onSite: { next in
                    // 已經在離開了就不要又走回去。
                    if look != nil { look = next }
                },
                onClose: endLook
            )
        }
    }

    /// 走進看魚頁時，上下的東西先淡掉。
    private var isEntering: Bool { look != nil }

    private func hallPage(_ state: MuseumState, size: CGSize, safe: EdgeInsets) -> some View {
        ZStack(alignment: .top) {
            stage(state, size: size, safe: safe)
            Theme.hallShadow
                .opacity(isVeiled ? 0.7 : 0)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            hud(state)
                .padding(.top, safe.top)
                // 摺疊機右邊有一條時間和鏡頭，圖鑑和材料要讓開。一般手機左右是 0。
                .padding(.leading, safe.leading)
                .padding(.trailing, safe.trailing)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { hudBottom = $0 }
                .opacity(isEntering ? 0 : 1)
                .animation(Motion.changeReduced, value: isEntering)
                // 不對讀屏藏起來：藏過再放出來，系統給讀屏的按鈕位置會跑掉。讀屏按了就先收視窗再做。
                .allowsHitTesting(!showsPanel)
            bottom(state)
                .padding(.horizontal, Theme.Part.hallEdge)
                // 跟帳本的分頁列停在同一個高度；摺疊機右邊那一條也讓開。
                .padding(.bottom, safe.bottom + Gap.group)
                .padding(.leading, safe.leading)
                .padding(.trailing, safe.trailing)
                .frame(maxHeight: size.height * dockShare, alignment: .bottom)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .opacity(showsPanel || isEntering ? 0 : 1)
                .animation(Motion.changeReduced, value: showsPanel || isEntering)
                .allowsHitTesting(!showsPanel)
            if showsPanel, canLook(panel, state) { lookButton(size, safe) }
            noteView
                .padding(.leading, safe.leading)
                .padding(.trailing, safe.trailing)
        }
        .frame(width: size.width, height: size.height)
        // 門票要飛到資源列上面，所以疊在最外層。
        .overlayPreferenceValue(MuseumTakeoffs.self) { takeoffs in
            if let burst, !reduceMotion {
                MuseumTicketFlights(burst: burst, takeoffs: takeoffs, ticketPoint: ticketPoint)
                    .id(burst.id)
            }
        }
        .coordinateSpace(.named(MuseumSpace.page))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("museum")
    }

    @ViewBuilder
    private func stage(_ state: MuseumState, size: CGSize, safe: EdgeInsets) -> some View {
        let tags = MuseumSiteTag.all(in: hall, state: state, mode: mode)
        if MuseumScene.isAvailable {
            MuseumStage(
                state: state, spots: MuseumScene.spots(state), aim: aim(size, safe), tags: tags,
                burst: burst, isMoving: isMoving,
                onTap: { site in tapCanvas(site, state) }, onTag: { site in tapSite(site, state) },
                onLot: { hall in tapLot(hall: hall) }, onFacility: { facility in tapFacility(facility) },
                show: MuseumShowStatus.current(
                    state, today: model.today, days: model.days, hasRecorded: hasRecorded(state)
                )
            )
        } else {
            ScrollView {
                VStack(spacing: Gap.group) {
                    MuseumSiteList(tags: tags) { site in tapSite(site, state) }
                    // 立體畫面開不了，空地也要點得到。
                    if state.lots.indices.contains(hall) { lotListRow(state) }
                }
                .padding(.horizontal, Gap.cardPad)
                .padding(.leading, safe.leading)
                .padding(.trailing, safe.trailing)
                .padding(.top, hudBottom + Gap.group)
                .padding(.bottom, dockHeight + safe.bottom + Gap.group * 2)
                .opacity(tags.isEmpty ? 0 : 1)
            }
            .accessibilityHidden(showsPanel)
        }
    }

    private func aim(_ size: CGSize, _ safe: EdgeInsets) -> MuseumAim {
        let isReady = hudBottom > 0 && dockHeight > 0
        // 走進看魚頁：上下都沒東西擋，看準那一缸。
        if let look {
            return MuseumAim(
                size: size, top: 0, bottom: 0, hall: hall, site: look, isEntering: true, isReady: isReady
            )
        }
        return MuseumAim(
            size: size, top: hudBottom,
            bottom: showsPanel ? size.height * Theme.Part.hallSheetShare : dockHeight + safe.bottom + Gap.group,
            hall: hall, site: showsPanel ? panel.site : nil, isEntering: false, isReady: isReady
        )
    }

    private func hud(_ state: MuseumState) -> some View {
        MuseumHUD(
            state: state, hall: hall, burst: burst,
            canInstall: MuseumTakeover.setup(state).canInstall, onStars: openStars,
            onDex: { afterPanel { showsDex = true } }, onHall: { select($0, state) },
            onFacility: MuseumFacilityChip.isShown(state) ? openFacility : nil, onAllFacilities: openAllFacilities,
            onTicketPoint: { ticketPoint = $0 }
        )
    }

    /// 下面那張卡、分頁列，和浮在卡片上面的提示條。
    /// 提示條用疊的，不佔位子：它出來和收掉時，鏡頭不會跟著動，今天卡也不會被擠小。
    private func bottom(_ state: MuseumState) -> some View {
        VStack(spacing: Gap.group) {
            dock(state)
                .overlay(alignment: .top) { awayTickets }
            // 搬家到一半不能換頁。
            RootTabBar(
                tab: .museum, showsMuseum: true, onPick: { target in afterPanel { onTab(target) } },
                onEntry: { afterPanel(onEntry) }
            )
            .padding(.horizontal, Gap.item)
            .allowsHitTesting(mode == nil)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { dockHeight = $0 }
        .overlay(alignment: .top) {
            ToastSlot().alignmentGuide(.top) { $0[.bottom] + Gap.group }
        }
    }

    @ViewBuilder
    private func dock(_ state: MuseumState) -> some View {
        if let mode {
            MuseumDockCard { MuseumModeDock(mode: mode) { self.mode = nil } }
        } else if hall >= state.halls {
            MuseumOpenCard(state: state, onOpen: openHall)
        } else {
            MuseumTodayCard(
                state: state, hasRecorded: hasRecorded(state), hasMissed: hasMissed(state), collected: collected,
                actions: MuseumTodayActions(
                    star: { chooseStar(state) },
                    collect: collect,
                    entry: { afterPanel(onEntry) },
                    goal: { goGoal($0, state) },
                    look: startLook,
                    reconcile: { afterPanel(openReconcile) },
                    month: { month in afterPanel { closeMonth(month) } }
                )
            )
        }
    }

    /// 別的館收到的門票，寫在下面那張卡的上緣。
    @ViewBuilder private var awayTickets: some View {
        if let burst, !reduceMotion {
            HStack(spacing: Gap.item) {
                ForEach(burst.others(than: hall), id: \.hall) { other in
                    Text(Words.Museum.hall(other.hall) + " " + Words.MuseumHall.plus(other.count))
                        .font(Typo.subheadline.font.weight(.semibold).monospacedDigit())
                        .foregroundStyle(Theme.primaryText)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .modifier(MuseumLifted(fill: Theme.card, shape: .capsule))
                }
            }
            .fixedSize()
            .dynamicTypeSize(...DynamicTypeSize.large)
            .alignmentGuide(.top) { $0[.bottom] + Gap.cardPad }
            .transition(.opacity)
            .accessibilityHidden(true)
        }
    }

    private func lookButton(_ size: CGSize, _ safe: EdgeInsets) -> some View {
        Button {
            startLook(panel.site)
        } label: {
            Label(Words.MuseumHall.look, systemImage: "eye.fill")
                .font(Typo.headline.font)
                .foregroundStyle(Theme.primaryText)
                .padding(.horizontal, Gap.cardPad)
                .frame(minHeight: 48)
                .modifier(MuseumLifted(fill: Theme.card, shape: .capsule))
        }
        .buttonStyle(.press)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityIdentifier("museum-look-open")
        .padding(.trailing, safe.trailing + Gap.cardPad)
        .padding(.bottom, size.height * Theme.Part.hallSheetShare + Gap.group)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
    }

    @ViewBuilder private var noteView: some View {
        if let note {
            Text(note.text)
                .font(Typo.subheadline.font)
                .foregroundStyle(Theme.background)
                .multilineTextAlignment(.center)
                .padding(.horizontal, Gap.cardPad)
                .padding(.vertical, 10)
                .background(Theme.primaryText, in: .rect(cornerRadius: Theme.keyRadius, style: .continuous))
                .padding(.horizontal, Gap.screenMargin)
                .padding(.top, hudBottom + Gap.item)
                .allowsHitTesting(false)
                .transition(.opacity)
                .accessibilityIdentifier("museum-note")
        }
    }

    // MARK: - 視窗

    private func panelSheet(_ state: MuseumState) -> some View {
        panelContent(state)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .presentationDetents([Self.half, .large])
            .presentationDragIndicator(.visible)
            .presentationContentInteraction(.scrolls)
            .presentationBackgroundInteraction(.enabled(upThrough: Self.half))
            .presentationBackground(Theme.background)
    }

    @ViewBuilder
    private func panelContent(_ state: MuseumState) -> some View {
        switch panel {
        case .build(let site):
            MuseumBuildSheet(
                state: state, site: site, onBuild: { kind, fills in build(kind, at: site, fills: fills) },
                onClose: closePanel
            )
            // 換一個缸位就重來，選過的「用自選材料補」不會帶過去。
            .id(site)
        case .tank(let site):
            MuseumTankSheet(
                state: state, site: site, met: Set(SmallFishDex.shared.met.map { "s\($0)" }), actions: actions(site)
            )
            .id(site)
        case .star(let site):
            MuseumStarSheet(
                state: state, guest: model.museumGuest, hasRecorded: hasRecorded(state), picked: site,
                onPick: pickStar,
                onStar: { site in
                    closePanel()
                    setStar(site)
                },
                onClose: closePanel
            )
        }
    }

    /// 星等、開館布置、裝修。開到最高，三張卡用捲的。
    private func starsSheet(_ state: MuseumState) -> some View {
        MuseumStarsSheet(
            state: state, setup: MuseumTakeover.setup(state), said: note?.text,
            onInstall: installPiece, onRefit: refit, onClose: { showsStars = false }
        )
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.background)
    }

    private func actions(_ site: Int) -> MuseumTankActions {
        MuseumTankActions(
            close: closePanel,
            star: {
                closePanel()
                setStar(site)
            },
            move: {
                closePanel()
                Haptics.selected()
                mode = .move(site)
            },
            take: { index in take(index, from: site) },
            add: { fish in add(fish, to: site) },
            upgrade: { fills in upgrade(site, fills: fills) },
            addDecor: { decor in addDecor(decor, to: site) },
            takeDecor: { decor in takeDecor(decor, from: site) }
        )
    }
}
