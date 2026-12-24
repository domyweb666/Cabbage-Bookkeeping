import FinanceCore
import SwiftUI

/// 水族館：從主畫面推進來的一頁，自己藏導覽列。
/// 中間是立體的館（MuseumStage），上面換館和材料（MuseumHUD），下面一張卡（MuseumDock）；
/// 點缸位從下面升起蓋缸或缸內的視窗，上面留著看那一缸。
struct MuseumView: View {
    /// 從下面升起的視窗。蓋好缸直接換成那一缸，視窗不收。
    enum Panel: Equatable {
        case build(Int)
        case tank(Int)

        var site: Int {
            switch self {
            case .build(let site), .tank(let site): site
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
    @Environment(\.dismiss) var dismiss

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
    @State private var hudBottom: CGFloat = 0
    @State private var dockHeight: CGFloat = 0
    @State private var ticketPoint = CGPoint.zero

    init(onEntry: @escaping () -> Void) {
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
        .background(Theme.hallSea.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(isPresented: $showsDex) { MuseumDexView() }
        .sheet(isPresented: $showsPanel, onDismiss: panelDismissed) { panelSheet(state) }
        .onChange(of: showsPanel) { _, isUp in
            if isUp { isPanelUp = true }
        }
        .onAppear { enter() }
        .onChange(of: model.today) {
            collected = 0
            model.tickMuseum()
        }
        .accessibilityAction(.escape) { leave() }
    }

    // MARK: - 畫面

    @ViewBuilder
    private func page(_ state: MuseumState, size: CGSize, safe: EdgeInsets) -> some View {
        if let look {
            MuseumLookView(
                state: state, site: look, safe: safe, isMoving: isMoving,
                onSite: { self.look = $0 }, onClose: endLook
            )
        } else {
            hallPage(state, size: size, safe: safe)
        }
    }

    private func hallPage(_ state: MuseumState, size: CGSize, safe: EdgeInsets) -> some View {
        ZStack(alignment: .top) {
            stage(state, size: size)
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
                // 不對讀屏藏起來：藏過再放出來，系統給讀屏的按鈕位置會跑掉。讀屏按了就先收視窗再做。
                .allowsHitTesting(!showsPanel)
            dock(state)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { dockHeight = $0 }
                .overlay(alignment: .top) { awayTickets }
                .padding(Theme.Part.hallEdge)
                .frame(maxHeight: size.height * Theme.Part.hallDockShare, alignment: .bottom)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .opacity(showsPanel ? 0 : 1)
                .animation(Motion.changeReduced, value: showsPanel)
                .allowsHitTesting(!showsPanel)
            if showsPanel, canLook(panel, state) { lookButton(size) }
            noteView
                .padding(.leading, safe.leading)
                .padding(.trailing, safe.trailing)
        }
        .frame(width: size.width, height: size.height)
        .coordinateSpace(.named(MuseumSpace.page))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("museum")
    }

    @ViewBuilder
    private func stage(_ state: MuseumState, size: CGSize) -> some View {
        let tags = MuseumSiteTag.all(in: hall, state: state, guest: model.museumGuest, mode: mode)
        if MuseumScene.isAvailable {
            MuseumStage(
                state: state, spots: MuseumScene.spots(state), aim: aim(size), tags: tags,
                links: mode == nil ? MuseumLinkTag.all(in: hall, state: state) : [], burst: burst,
                ticketPoint: ticketPoint, isMoving: isMoving,
                onTap: { site in tapCanvas(site, state) }, onTag: { site in tapSite(site, state) }
            )
        } else {
            ScrollView {
                MuseumSiteList(tags: tags) { site in tapSite(site, state) }
                    .padding(.horizontal, Gap.cardPad)
                    .padding(.top, hudBottom + Gap.group)
                    .padding(.bottom, dockHeight + Theme.Part.hallEdge * 2)
                    .opacity(tags.isEmpty ? 0 : 1)
            }
            .accessibilityHidden(showsPanel)
        }
    }

    private func aim(_ size: CGSize) -> MuseumAim {
        MuseumAim(
            size: size, top: hudBottom,
            bottom: showsPanel ? size.height * Theme.Part.hallSheetShare : dockHeight + Theme.Part.hallEdge,
            hall: hall, site: showsPanel ? panel.site : nil, isReady: hudBottom > 0 && dockHeight > 0
        )
    }

    private func hud(_ state: MuseumState) -> some View {
        MuseumHUD(
            state: state, hall: hall, isCollecting: burst != nil, onBack: { afterPanel { dismiss() } },
            onDex: { afterPanel { showsDex = true } }, onHall: { select($0, state) }, onTicketPoint: { ticketPoint = $0 }
        )
    }

    private func dock(_ state: MuseumState) -> some View {
        MuseumDockCard {
            if let mode {
                MuseumModeDock(mode: mode, guest: model.museumGuest) { self.mode = nil }
            } else if hall >= state.halls {
                MuseumOpenCard(state: state, onOpen: openHall)
            } else {
                MuseumDock(
                    state: state, guest: model.museumGuest, hasRecorded: hasRecorded(state),
                    hasMissed: hasMissed(state), collected: collected, onStar: { chooseStar(state) },
                    onCollect: collect, onEntry: { afterPanel(onEntry) }
                )
            }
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

    private func lookButton(_ size: CGSize) -> some View {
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
        .padding(.trailing, Gap.cardPad)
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
            MuseumBuildSheet(state: state, site: site, onBuild: { build($0, at: site) }, onClose: closePanel)
        case .tank(let site):
            MuseumTankSheet(
                state: state, site: site, met: Set(SmallFishDex.shared.met.map { "s\($0)" }), actions: actions(site)
            )
            .id(site)
        }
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
            upgrade: { upgrade(site) },
            addDecor: { decor in addDecor(decor, to: site) },
            takeDecor: { decor in takeDecor(decor, from: site) }
        )
    }
}
