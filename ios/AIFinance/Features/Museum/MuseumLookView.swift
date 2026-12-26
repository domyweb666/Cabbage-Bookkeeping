import FinanceCore
import SwiftUI

/// 看魚：一缸近看，左右拖著轉。幾秒沒碰，按鈕淡掉只剩魚，點一下再出來。純觀賞。
struct MuseumLookView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.accessibilitySwitchControlEnabled) private var switchControl
    @Environment(\.colorScheme) private var scheme

    let state: MuseumState
    let site: Int
    /// 四邊的安全距離，這一頁鋪滿整個畫面。左右只有摺疊機才不是 0。
    let safe: EdgeInsets
    /// false 就整個停住，按鈕也不淡掉（減少動態、畫面測試）。
    let isMoving: Bool
    let onSite: (Int) -> Void
    let onClose: () -> Void

    /// 點著缸裡的第幾條魚。
    @State private var picked: Int?
    /// 點到魚一次加一，再點同一條也算。
    @State private var greets = 0
    @State private var isIdle = false
    /// 碰一次加一，淡掉的時間重新算。
    @State private var touches = 0
    @State private var glow: Double = 1
    /// 魚缸主題的小卡開著沒有。
    @State private var showsThemes = false

    private struct Wake: Equatable {
        let touches: Int
        let staysAwake: Bool
    }

    private var cardTransition: AnyTransition {
        reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity)
    }

    private var staysAwake: Bool { voiceOver || switchControl || !isMoving || showsThemes }

    /// 這一館有魚的缸，左右換著看。
    private var sites: [Int] {
        let hall = MuseumRules.hall(ofSite: site)
        return MuseumSiteTag.sites(in: hall, state: state).filter { state.tank(at: $0)?.fish.isEmpty == false }
    }

    var body: some View {
        let fish = state.tank(at: site)?.fish ?? []
        ZStack {
            Theme.hallRoom
            MuseumLookCanvas(
                state: state, site: site, isNight: scheme == .dark, isMoving: isMoving,
                picked: picked, theme: TankThemeChoice.shared.active, greets: greets,
                onTapFish: { index in tapped(index) }
            )
            .opacity(glow)
            .accessibilityHidden(true)
            controls(fish)
                .opacity(isIdle ? 0 : 1)
                .allowsHitTesting(!isIdle)
        }
        .task(id: Wake(touches: touches, staysAwake: staysAwake)) { await fadeLater() }
        .onChange(of: site) { arrive() }
        .accessibilityElement(children: .contain)
        .accessibilityAction(.escape) { onClose() }
        .accessibilityIdentifier("museum-look")
    }

    // MARK: 按鈕

    private func controls(_ fish: [String]) -> some View {
        VStack(spacing: Gap.group) {
            header
            if voiceOver {
                spokenFish(fish)
            } else {
                Spacer(minLength: 0)
            }
            if showsThemes {
                TankThemeCard { showThemes(false) }
                    .transition(cardTransition)
            } else if let picked, fish.indices.contains(picked) {
                MuseumFishCard(id: fish[picked]) { pick(nil) }
                    .id(picked)
                    .transition(cardTransition)
            }
            if sites.count > 1 { pager }
        }
        .padding(.horizontal, Gap.group)
        // 摺疊機右邊那一條，下面的卡片也要讓開。
        .padding(.leading, safe.leading)
        .padding(.trailing, safe.trailing)
        .padding(.top, safe.top)
        .padding(.bottom, max(Gap.group, safe.bottom))
    }

    private var header: some View {
        HStack(spacing: Gap.item) {
            MuseumRoundButton(
                symbol: "chevron.left", label: Words.MuseumHall.lookBack, id: "museum-look-back", action: onClose
            )
            Text(state.tank(at: site).map { Words.Museum.tank($0.kind) } ?? "")
                .font(Typo.headline.font)
                .foregroundStyle(Color.white)
                .frame(maxWidth: .infinity)
                .accessibilityAddTraits(.isHeader)
            MuseumRoundButton(
                symbol: "paintpalette.fill", label: Words.TankTheme.title, id: "tank-theme-open"
            ) { showThemes(!showsThemes) }
        }
        .padding(.horizontal, Gap.tight)
    }

    /// 讀螢幕開著時，魚會動、點不準：改成一條一列，念名字，點了看牠的卡片。
    private func spokenFish(_ fish: [String]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(fish.enumerated()), id: \.offset) { index, id in
                Button {
                    pick(index)
                } label: {
                    Color.clear
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Words.Museum.fish(id))
                .accessibilityAddTraits(index == picked ? .isSelected : [])
                .accessibilityIdentifier("museum-look-fish-\(index)")
            }
        }
        .frame(maxHeight: .infinity)
    }

    private var pager: some View {
        let sites = self.sites
        let now = sites.firstIndex(of: site) ?? 0
        return HStack(spacing: Gap.item) {
            step(-1, "chevron.left", Words.MuseumHall.previousTank, id: "museum-look-previous")
            HStack(spacing: Gap.group) {
                ForEach(0..<sites.count, id: \.self) { index in
                    Capsule()
                        .fill(index == now ? Theme.accent : Theme.tertiaryText)
                        .frame(width: index == now ? 20 : 8, height: 8)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Words.MuseumHall.spokenPage(now + 1, sites.count))
            .accessibilityIdentifier("museum-look-page")
            step(1, "chevron.right", Words.MuseumHall.nextTank, id: "museum-look-next")
        }
        .modifier(MuseumLifted(fill: Theme.card, shape: .capsule))
    }

    private func step(_ move: Int, _ symbol: String, _ label: String, id: String) -> some View {
        Button {
            let sites = self.sites
            guard let now = sites.firstIndex(of: site) else { return }
            Haptics.selected()
            onSite(sites[(now + move + sites.count) % sites.count])
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Theme.primaryText)
                .frame(width: Metric.touch, height: Metric.touch)
                .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }

    // MARK: 動作

    /// 按鈕淡掉時，第一下只把按鈕叫回來。
    private func tapped(_ index: Int?) {
        if isIdle {
            wake()
        } else if showsThemes {
            showThemes(false)
        } else {
            if let index, index != picked { Haptics.selected() }
            pick(index)
        }
    }

    private func pick(_ index: Int?) {
        withAnimation(reduceMotion ? Motion.changeReduced : Motion.change) {
            picked = index
            // 跟 picked 一起換，畫布才不會先收到次數、還不知道是哪一條。
            if index != nil { greets += 1 }
        }
        wake()
    }

    /// 開、關魚缸主題的小卡。開的時候把點著的魚放掉，兩張卡不會疊在一起。
    private func showThemes(_ shows: Bool) {
        withAnimation(reduceMotion ? Motion.changeReduced : Motion.change) {
            showsThemes = shows
            if shows { picked = nil }
        }
        wake()
    }

    private func wake() {
        withAnimation(Motion.changeReduced) { isIdle = false }
        touches += 1
    }

    private func fadeLater() async {
        guard !staysAwake else {
            isIdle = false
            return
        }
        try? await Task.sleep(for: picked == nil ? Motion.hallIdle : Motion.hallIdleFish)
        guard !Task.isCancelled else { return }
        withAnimation(Motion.hallIdleOut) { isIdle = true }
    }

    /// 換到另一缸：暗一下再亮，點著的魚放掉。
    private func arrive() {
        picked = nil
        wake()
        guard !reduceMotion else { return }
        glow = 0
        withAnimation(Motion.hallVeilOut) { glow = 1 }
    }
}

/// 點到一條魚：名字、大小、喜歡哪種缸、人氣。
private struct MuseumFishCard: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let id: String
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            HStack(spacing: Gap.group) {
                MuseumFishPicture(id: id, size: Theme.Part.hallTank).accessibilityHidden(true)
                Text(Words.Museum.fish(id))
                    .font(Typo.title3.font)
                    .foregroundStyle(Theme.primaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("museum-look-name")
                MuseumCloseButton(id: "museum-look-close", action: onClose)
            }
            if let fish = MuseumFish.named(id) { facts(fish) }
        }
        .padding(.leading, Gap.cardPad)
        .padding(.trailing, Gap.item)
        .padding(.top, Gap.group)
        .padding(.bottom, Gap.cardPad)
        .modifier(MuseumLifted(fill: Theme.card, shape: .rect(cornerRadius: 28)))
    }

    @ViewBuilder
    private func facts(_ fish: MuseumFish) -> some View {
        let popularity = MuseumParams.standard.popularity(of: fish.size)
        let home = fish.home.map { Words.Museum.tank($0) } ?? Words.MuseumHall.anywhere
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Gap.item))
            : AnyLayout(HStackLayout(spacing: Gap.item))
        layout {
            fact(Words.MuseumHall.size, Words.MuseumHall.sizeName(fish.size))
            fact(Words.MuseumHall.home, home)
            fact(Words.MuseumHall.popularity, "\(popularity)")
        }
    }

    private func fact(_ name: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(name)
                .font(Typo.footnote.font)
                .foregroundStyle(Theme.secondaryText)
            Text(value)
                .font(Typo.headline.font.monospacedDigit())
                .foregroundStyle(Theme.primaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
