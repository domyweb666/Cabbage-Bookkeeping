import FinanceCore
import SwiftUI

// 從舊水族館更新上來，第一次打開時的說明（草稿 I），看一次就不再出現。
// 還沒看過記在 UserDefaults（MuseumLayer.welcomeKey），換存檔那一刻由 LedgerModel.takeMuseumGains 設好。

extension Theme.Part {
    static let museumWelcomeHero: CGFloat = 192
    static let museumWelcomeFish: CGFloat = 76
    static let museumWelcomeBigFish: CGFloat = 96
    static let museumWelcomeIcon: CGFloat = 48
    /// 還沒量到內容多高之前，視窗先開這麼高。
    static let museumWelcomeHeight: CGFloat = 600
    /// 上面那幾隻魚：x 是寬的幾成（魚的左邊），y 是離上緣多遠。照草稿。
    static let museumWelcomeSpots: [CGPoint] = [
        CGPoint(x: 0.05, y: 76), CGPoint(x: 0.29, y: 30), CGPoint(x: 0.57, y: 72),
        CGPoint(x: 0.78, y: 24), CGPoint(x: 0.03, y: 14), CGPoint(x: 0.41, y: 106),
        CGPoint(x: 0.77, y: 100), CGPoint(x: 0.21, y: 104), CGPoint(x: 0.52, y: 14),
    ]
}

/// 多久看一次別的視窗收了沒（不是動畫，不放 Motion）。
private let museumWelcomePoll: Duration = .milliseconds(400)

// MARK: - 掛在 RootView 上

extension View {
    /// 不管停在哪一個分頁都要管的水族館三件事：換存檔和換日、月結的視窗、改版說明。
    /// isHome 是停在分頁的根頁，改版說明只在這時候出。
    func museumHome(
        closing: Binding<MonthCloseTarget?>, isHome: Bool, onAquarium: @escaping () -> Void
    ) -> some View {
        modifier(MuseumHomeHost(closing: closing, isHome: isHome, onAquarium: onAquarium))
    }
}

private struct MuseumHomeHost: ViewModifier {
    @Environment(LedgerModel.self) private var model
    @AppStorage(GameLayer.storageKey) private var aquariumOn = true
    @AppStorage(MuseumLayer.welcomeKey) private var isWaiting = false

    @Binding var closing: MonthCloseTarget?
    let isHome: Bool
    let onAquarium: () -> Void

    @State private var showsWelcome = false
    /// 按了「去看看」，視窗收完才換到館。
    @State private var goes = false

    /// 水族館開著時是今天，換日、剛打開開關都會變。
    private var tickDay: String { MuseumLayer.shows(aquariumOn) ? model.today : "" }

    private var canWelcome: Bool {
        isWaiting && isHome && !model.loadFailed && MuseumLayer.shows(aquariumOn)
    }

    func body(content: Content) -> some View {
        content
            .onAppear { model.tickMuseum() }
            .onChange(of: tickDay) { _, day in
                if !day.isEmpty { model.tickMuseum() }
            }
            .sheet(item: $closing) { MonthCloseSheet(month: $0.month) }
            .task(id: canWelcome) { await welcome() }
            .sheet(isPresented: $showsWelcome, onDismiss: welcomed) {
                MuseumWelcomeSheet {
                    goes = true
                    showsWelcome = false
                }
            }
    }

    /// 打開 app 會自動彈出記一筆，等它和別的視窗都收了才出來。
    private func welcome() async {
        guard canWelcome, !showsWelcome else { return }
        repeat {
            try? await Task.sleep(for: museumWelcomePoll)
            if Task.isCancelled { return }
        } while MuseumScreens.hasPresented
        showsWelcome = true
    }

    /// 按按鈕、往下滑掉都算看過。
    private func welcomed() {
        isWaiting = false
        guard goes else { return }
        goes = false
        onAquarium()
    }
}

// MARK: - 那一頁

struct MuseumWelcomeSheet: View {
    @Environment(LedgerModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize

    let onGo: () -> Void

    @State private var contentHeight: CGFloat = 0
    @State private var footHeight: CGFloat = 0

    var body: some View {
        let state = model.museum
        // 只算以前真的有的，開館送的不算。
        let kept = MuseumUpgrade.keptFish(from: model.aquarium)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                MuseumWelcomeHero(fish: kept.isEmpty ? Self.fish(in: state) : kept)
                VStack(alignment: .leading, spacing: Gap.cardPad) {
                    heading
                    changes(state, kept: kept.count)
                }
                .padding(.horizontal, Gap.screenMargin)
                .padding(.vertical, Gap.cardPad)
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            goButton
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { footHeight = $0 }
        }
        .background(Theme.background.ignoresSafeArea())
        .tint(Theme.accent)
        .presentationDetents([detent])
        .presentationDragIndicator(.visible)
    }

    /// 平常剛好包住內容；字放很大時開到最高，裡面用捲的。
    private var detent: PresentationDetent {
        if typeSize.isAccessibilitySize { return .large }
        guard contentHeight > 0, footHeight > 0 else { return .height(Theme.Part.museumWelcomeHeight) }
        return .height(contentHeight + footHeight)
    }

    /// 館裡和收起來的魚，一種一隻，照順序。
    private static func fish(in state: MuseumState) -> [String] {
        var seen: Set<String> = []
        let all = state.sites.compactMap { $0 }.flatMap(\.fish) + state.store
        return all.filter { seen.insert($0).inserted }
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: Gap.tight) {
            Text(Words.MuseumHome.welcomeTitle)
                .font(Typo.title1.font)
                .foregroundStyle(Theme.primaryText)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("museum-welcome-title")
            Text(Words.MuseumHome.welcomeIntro)
                .font(Typo.body.font)
                .foregroundStyle(Theme.secondaryText)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// 沒有珍珠、以前沒有魚，那一列就不出現。
    private func changes(_ state: MuseumState, kept: Int) -> some View {
        let params = MuseumParams.standard
        let pearls = model.aquarium.pearls
        return VStack(alignment: .leading, spacing: 0) {
            if kept > 0 {
                row(Words.MuseumHome.welcomeFish(kept), Words.MuseumHome.welcomeFishNote) {
                    Image(systemName: "fish.fill")
                }
                RowDivider()
            }
            if pearls > 0 {
                row(
                    Words.MuseumHome.welcomePearls(pearls, pearls * params.ticketsPerPearl),
                    Words.MuseumHome.welcomeTickets(gift: params.startTickets, now: state.tickets)
                ) {
                    MuseumTicketIcon()
                }
                RowDivider()
            }
            row(Words.MuseumHome.welcomeWater, Words.MuseumHome.welcomeWaterNote) {
                Image(systemName: "drop.fill")
            }
        }
        .padding(.horizontal, Gap.cardPad)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
    }

    private func row<Icon: View>(_ title: String, _ note: String, @ViewBuilder icon: () -> Icon) -> some View {
        HStack(alignment: .top, spacing: Gap.group) {
            icon()
                .font(Typo.title3.font)
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                .foregroundStyle(Theme.onAccentSoft)
                .frame(width: Theme.Part.museumWelcomeIcon, height: Theme.Part.museumWelcomeIcon)
                .background(
                    Theme.accentSoft, in: RoundedRectangle(cornerRadius: Theme.badgeRadius, style: .continuous)
                )
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Gap.tight) {
                Text(title)
                    .font(Typo.headline.font.monospacedDigit())
                    .foregroundStyle(Theme.primaryText)
                Text(note)
                    .font(Typo.footnote.font.monospacedDigit())
                    .foregroundStyle(Theme.secondaryText)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, Gap.group)
        .accessibilityElement(children: .combine)
    }

    private var goButton: some View {
        Button(action: onGo) {
            ReconcileButtonLabel(title: Words.MuseumHome.welcomeGo)
        }
        .buttonStyle(.press)
        .accessibilityIdentifier("museum-welcome-go")
        .padding(.horizontal, Gap.screenMargin)
        .padding(.vertical, Gap.group)
        .background(Theme.background)
    }
}

/// 最上面那一片水和帶過來的魚，最多九隻。純裝飾，不念。
private struct MuseumWelcomeHero: View {
    let fish: [String]

    var body: some View {
        let spots = Theme.Part.museumWelcomeSpots
        GeometryReader { geo in
            ForEach(0 ..< min(fish.count, spots.count), id: \.self) { index in
                picture(fish[index], at: spots[index], width: geo.size.width)
            }
        }
        .frame(height: Theme.Part.museumWelcomeHero)
        .background {
            LinearGradient(
                colors: [Theme.DexWater.light, Theme.DexWater.middle], startPoint: .top, endPoint: .bottom
            )
        }
        .clipped()
        .accessibilityHidden(true)
    }

    private func picture(_ id: String, at spot: CGPoint, width: CGFloat) -> some View {
        let isBig = MuseumFish.named(id)?.size == .large
        let base = Theme.Part.museumWelcomeFish
        return MuseumFishImage(id, size: isBig ? Theme.Part.museumWelcomeBigFish : base)
            // 大小不同的魚都以同一個中心放。
            .position(x: width * spot.x - Gap.item + base / 2, y: spot.y + base / 2)
    }
}
