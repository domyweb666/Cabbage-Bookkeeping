import FinanceCore
import SwiftUI
import UIKit

// 主畫面的水族館卡片（草稿 B）：上面一張館的圖、左下一顆膠囊說門票，下面一句還差什麼和手上的材料。
// 整張點了進館。記一筆拿到的材料會從圖上掉進下面那一格。

extension Theme.Part {
    static let museumCardPicture: CGFloat = 132
    static let museumCardMaterial: CGFloat = 28
    static let museumCardTicket: CGFloat = 22
    /// 手上沒有的那種材料淡一點。
    static let museumCardEmpty: Double = 0.4
}

extension Motion {
    /// 剛拿到的材料：先在圖上冒出來，再掉進口袋，那一格彈一下。減少動態時整段不做，數字直接是新的。
    static let museumPop = Animation.snappy(duration: 0.25)
    static let museumFall = Animation.easeIn(duration: 0.35)
    static let museumBump = Animation.easeOut(duration: 0.15)
    static let museumPopStay: Double = 0.4
    /// 冒出來的地方離口袋多高、多大，好幾份時左右隔多開。
    static let museumPopRise: CGFloat = 104
    static let museumPopScale: CGFloat = 1.4
    static let museumPopSpread: CGFloat = 36
    static let museumBumpScale: CGFloat = 1.28
}

/// 現在有沒有彈出來的視窗（跟 RootView 開記一筆前看的是同一件事）。
@MainActor
enum MuseumScreens {
    static var hasPresented: Bool {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .contains { $0.rootViewController?.presentedViewController != nil }
    }
}

// MARK: - 卡片上的兩句話

extension LedgerModel {
    /// 圖上那顆膠囊。isDue 是有門票等著收。
    func museumCardStatus(_ state: MuseumState) -> (text: String, isDue: Bool) {
        if state.due > 0 { return (Words.MuseumHome.due(state.due), true) }
        if let current = state.today, current.day == today, current.isRecorded {
            let tickets = MuseumIncome.takings(state, guest: museumGuest).total
            return (Words.MuseumHome.tomorrow(tickets), false)
        }
        let yesterday = days.adding(days: -1, to: today)
        // 昨天記過：結算過了，或還沒換日。
        if (state.lastDay ?? "") >= yesterday || state.today?.day == yesterday {
            return (Words.MuseumHome.collected, false)
        }
        // 今天才開館的，昨天本來就沒有館。
        if let opened = state.openedOn, opened < today { return (Words.MuseumHome.missed, false) }
        return (Words.MuseumHome.recordFirst, false)
    }

    /// 下一步還差什麼：有空位先說蓋缸，蓋滿了說開下一館。
    func museumCardGoal(_ state: MuseumState) -> String {
        if let site = state.sites.firstIndex(where: { $0 == nil }),
           let price = MuseumRules.buildPrice(at: site, state: state) {
            return tankGoal(price, state)
        }
        guard let price = MuseumRules.nextHallPrice(state) else { return Words.MuseumHome.allOpen }
        if MuseumRules.canOpenHall(state) { return Words.MuseumHome.canOpen(state.halls) }
        if state.materials < price.materials {
            return Words.MuseumHome.hallNeedsMaterials(state.halls, price.materials - state.materials)
        }
        return Words.MuseumHome.hallNeedsTickets(state.halls, price.tickets - state.tickets)
    }

    /// 四種缸裡最省的那一種還差幾份；材料夠了看門票，等著收的也算進去。
    private func tankGoal(_ price: MuseumPrice, _ state: MuseumState) -> String {
        let shorts = MuseumKind.allCases.map { MuseumRules.payment(price.materials, of: $0, from: state).short }
        let short = shorts.min() ?? 0
        if short > 0 { return Words.MuseumHome.tankNeedsMaterials(short) }
        let tickets = state.tickets + state.due
        if tickets < price.tickets { return Words.MuseumHome.tankNeedsTickets(price.tickets - tickets) }
        return Words.MuseumHome.canBuild
    }
}

// MARK: - 卡片

/// 剛拿到的材料掉到哪了：還沒冒出來、在圖上、進口袋。
enum MuseumCardDrop {
    case hidden, above, landed
}

struct MuseumHomeCard: View {
    @Environment(LedgerModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let action: () -> Void

    @State private var drop = MuseumCardDrop.hidden
    /// 已經掉完的那一則提示。沒掉完之前，口袋的數字先扣著。
    @State private var landedToast: Toast.ID?
    @State private var bumping: Set<MuseumKind?> = []

    /// 四種材料，最後一個 nil 是自選。
    private static let kinds: [MuseumKind?] = MuseumKind.allCases.map { Optional($0) } + [nil]

    /// 有拿到材料的那一則提示。
    private var gainToast: Toast.ID? {
        guard let toast = model.toast, !toast.gains.isEmpty else { return nil }
        return toast.id
    }

    /// 還沒掉進口袋的材料。
    private var arriving: [MuseumGain] {
        guard !reduceMotion, let toast = model.toast, toast.id != landedToast else { return [] }
        return toast.gains
    }

    var body: some View {
        let state = model.museum
        let status = model.museumCardStatus(state)
        let goal = model.museumCardGoal(state)
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                picture(state, status)
                VStack(alignment: .leading, spacing: Gap.item) {
                    // 字放很大時膠囊會蓋掉整張圖，搬到圖下面。
                    if typeSize.isAccessibilitySize { MuseumCardPill(status: status) }
                    goalLine(goal)
                    pocket(state)
                }
                .padding(.horizontal, Gap.cardPad)
                .padding(.vertical, Gap.group)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.row)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(state, status.text, goal))
        .accessibilityHint(Words.MuseumHome.hint)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("museum-card")
        .task(id: gainToast) { await dropGains() }
    }

    private func picture(_ state: MuseumState, _ status: (text: String, isDue: Bool)) -> some View {
        MuseumCardCanvas(state: state, hall: MuseumRules.hall(ofSite: state.star), isNight: scheme == .dark)
            .frame(maxWidth: .infinity)
            .frame(height: Theme.Part.museumCardPicture)
            .background(Theme.hallSea)
            .clipped()
            .allowsHitTesting(false)
            .overlay(alignment: .bottomLeading) {
                if !typeSize.isAccessibilitySize {
                    MuseumCardPill(status: status)
                        .padding(Gap.group)
                }
            }
    }

    private func goalLine(_ goal: String) -> some View {
        HStack(spacing: Gap.item) {
            Text(goal)
                .font(Typo.headline.font.monospacedDigit())
                .foregroundStyle(Theme.primaryText)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right")
                .font(Typo.footnote.font)
                .foregroundStyle(Theme.accent)
        }
    }

    private func pocket(_ state: MuseumState) -> some View {
        let arriving = self.arriving
        return MuseumFlow(spacing: Gap.group) {
            ForEach(0 ..< Self.kinds.count, id: \.self) { index in
                let kind = Self.kinds[index]
                let coming = arriving.reduce(0) { $0 + ($1.kind == kind ? $1.count : 0) }
                MuseumPocketCell(
                    kind: kind, count: max(0, state.held(kind) - coming), coming: coming, drop: drop,
                    isBumping: bumping.contains(kind)
                )
            }
        }
    }

    private func spoken(_ state: MuseumState, _ status: String, _ goal: String) -> String {
        let materials = Self.kinds.map { "\(Words.Museum.material($0)) \(state.held($0))" }
        return ([Words.MuseumHome.title, status, goal] + materials).joined(separator: "，")
    }

    // MARK: - 掉進口袋

    /// 等記一筆的視窗收完才掉。連續記帳視窗一直開著，提示時間到了就不掉了，數字直接是新的。
    private func dropGains() async {
        guard let id = gainToast, id != landedToast, !reduceMotion else { return }
        let kinds = Set(arriving.map(\.kind))
        drop = .hidden
        repeat {
            guard await pause(Motion.afterSheet) else { return }
        } while MuseumScreens.hasPresented
        withAnimation(Motion.museumPop) { drop = .above }
        guard await pause(Motion.museumPopStay) else { return }
        withAnimation(Motion.museumFall) { drop = .landed }
        guard await pause(Motion.museumPopStay) else { return }
        withAnimation(Motion.museumBump) {
            landedToast = id
            bumping = kinds
        }
        _ = await pause(Motion.museumPopStay / 2)
        withAnimation(Motion.change) { bumping = [] }
    }

    /// 等一下。中途被取消（換了一則提示）回 false。
    private func pause(_ seconds: Double) async -> Bool {
        try? await Task.sleep(for: .seconds(seconds))
        return !Task.isCancelled
    }
}

extension MuseumState {
    /// 手上這種材料有幾份。nil 是自選。
    fileprivate func held(_ kind: MuseumKind?) -> Int {
        guard let kind else { return free }
        return mats[kind]
    }
}

/// 圖上那顆膠囊。有門票可以收是主色加門票圖，其他是白底。
private struct MuseumCardPill: View {
    let status: (text: String, isDue: Bool)

    var body: some View {
        HStack(spacing: Gap.tight) {
            if status.isDue {
                // 黃底上看不清楚黃色的門票，用同一個字色的符號。
                Image(systemName: "ticket.fill")
                    .resizable()
                    .scaledToFit()
                    .frame(width: Theme.Part.museumCardTicket, height: Theme.Part.museumCardTicket)
                    .foregroundStyle(Theme.onAccent)
                    .accessibilityHidden(true)
            }
            Text(status.text)
                .font(Typo.subheadline.font.weight(status.isDue ? .semibold : .medium).monospacedDigit())
                .foregroundStyle(status.isDue ? Theme.onAccent : Theme.primaryText)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, Gap.group)
        .padding(.vertical, Gap.tight)
        .modifier(MuseumLifted(
            fill: status.isDue ? Theme.accentFill : Theme.card, shape: .rect(cornerRadius: Theme.badgeRadius)
        ))
    }
}

/// 口袋的一格：材料圖示和幾份。coming 是正要掉進來的幾份。
private struct MuseumPocketCell: View {
    let kind: MuseumKind?
    let count: Int
    let coming: Int
    let drop: MuseumCardDrop
    let isBumping: Bool

    var body: some View {
        HStack(spacing: Gap.tight) {
            MuseumMaterialIcon(kind, size: Theme.Part.museumCardMaterial)
                .opacity(count == 0 ? Theme.Part.museumCardEmpty : 1)
                .overlay { falling }
            Text(Money.grouped(count))
                .font(Typo.subheadline.font.weight(count == 0 ? .regular : .semibold).monospacedDigit())
                .foregroundStyle(count == 0 ? Theme.secondaryText : Theme.primaryText)
        }
        .scaleEffect(isBumping ? Motion.museumBumpScale : 1)
    }

    private var falling: some View {
        ForEach(0 ..< coming, id: \.self) { index in
            MuseumMaterialIcon(kind, size: Theme.Part.museumCardMaterial)
                .scaleEffect(drop == .landed ? 1 : Motion.museumPopScale)
                .offset(drop == .landed ? .zero : start(index))
                .opacity(drop == .hidden ? 0 : 1)
        }
    }

    /// 冒出來的位置：在圖上，好幾份就左右排開。
    private func start(_ index: Int) -> CGSize {
        let middle = CGFloat(coming - 1) / 2
        return CGSize(width: (CGFloat(index) - middle) * Motion.museumPopSpread, height: -Motion.museumPopRise)
    }
}
