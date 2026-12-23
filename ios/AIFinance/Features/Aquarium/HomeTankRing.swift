import Combine
import FinanceCore
import SwiftUI
import UIKit

// 主畫面的 3D 轉盤魚缸（多米 2026-12-23 選「轉盤」，樣子照 design/aquarium/home-3d 的 ring）。
// 一次看一缸，左右拖換缸，下面一排分類名點了也能換；點魚缸去水族館頁。
// 怎麼畫、手勢都在 TankRingView（Tank3D/），這裡管資料、什麼時候可以動、底下的字、讀屏。
// 開不了 Metal 的手機照舊畫 HomeTanksStrip 那一條。

extension Theme.Part {
    /// 轉盤魚缸的高。
    static let ringTank: CGFloat = 300
    /// 一筆紀錄都沒有的那一頁不能捲，矮的手機上魚缸最多縮到這麼矮。
    static let ringTankMin: CGFloat = 160
    /// 一缸最多幾條魚。
    static let ringFishMax = 6
    /// 分類名一排放不下時，一排放幾個。
    static let ringNameColumns = 2
}

extension Motion {
    /// 隔多久看一次有沒有視窗蓋住魚缸（秒）。系統沒有通知可以聽，只好自己看；只有魚在動的時候才看。
    static let ringCoverCheck: Double = 0.2
}

// MARK: - 放在主畫面哪裡

/// 主畫面放魚缸的位置。一缸都沒有就整塊不出現。
struct HomeTankSlot: View {
    enum Place {
        /// 明細的清單裡，自己一段。
        case list
        /// 一筆紀錄都沒有時，直接排在頁面上。
        case page
    }

    private let place: Place
    private let tanks: [TankStatus]
    private let leaving: [Txn]
    @Binding private var front: String?
    private let action: () -> Void

    init(
        _ place: Place, tanks: [TankStatus], leaving: [Txn], front: Binding<String?>, action: @escaping () -> Void
    ) {
        self.place = place
        self.tanks = tanks
        self.leaving = leaving
        self._front = front
        self.action = action
    }

    var body: some View {
        if !tanks.isEmpty {
            switch place {
            case .list: listSection
            case .page: page
            }
        }
    }

    @ViewBuilder
    private var listSection: some View {
        if TankRingView.isSupported {
            // 放在段落的標題：清單的列會照卡片的圓角裁掉，標題不會，才能左右滿版；也沒有底色和分隔線。
            Section {
                EmptyView()
            } header: {
                ring(minHeight: Theme.Part.ringTank)
                    .padding(.horizontal, -Gap.screenMargin)
                    .textCase(nil)
                    .listRowInsets(EdgeInsets())
            }
            .listSectionSpacing(Gap.group)
        } else {
            Section {
                strip
                    .listRowInsets(
                        EdgeInsets(top: Gap.group, leading: Gap.cardPad, bottom: Gap.group, trailing: Gap.cardPad)
                    )
            }
            .listSectionSpacing(Gap.group)
        }
    }

    @ViewBuilder
    private var page: some View {
        if TankRingView.isSupported {
            ring(minHeight: Theme.Part.ringTankMin)
                .padding(.top, Gap.group)
                .layoutPriority(1)
        } else {
            strip
                .card()
                .padding(.horizontal, Gap.screenMargin)
                .padding(.top, Gap.group)
        }
    }

    private func ring(minHeight: CGFloat) -> some View {
        HomeTankRing(tanks: tanks, leaving: leaving, minHeight: minHeight, frontId: $front, action: action)
    }

    private var strip: some View {
        HomeTanksStrip(tanks: tanks, leaving: leaving, action: action)
    }
}

// MARK: - 魚缸和底下的字

struct HomeTankRing: View {
    @Environment(LedgerModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.isCurrentPage) private var isCurrentPage

    /// 一定至少有一缸。
    let tanks: [TankStatus]
    /// 剛左滑刪掉、紙條還在揉的那幾筆（刪之前的樣子）：各有一條魚游走。
    let leaving: [Txn]
    let minHeight: CGFloat
    /// 轉到哪一缸。記缸的 id，缸變少、換順序時才不會指到別缸。
    @Binding var frontId: String?
    let action: () -> Void

    @State private var isLowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    @State private var isOnScreen = false
    @State private var isCovered = false
    /// 每一缸現在畫的水位。記下一筆時晚一點才換成新的，等記一筆的視窗收掉。
    @State private var shownWater: [String: Int] = [:]
    /// 每一缸晃過幾次。加 1 就晃一次。
    @State private var rocks: [String: Int] = [:]

    var body: some View {
        VStack(spacing: Gap.tight) {
            ring
            VStack(spacing: Gap.tight) {
                HomeTankNow(tank: frontTank, settlesLate: model.stripNewcomer != nil)
                if tanks.count > 1 {
                    HomeTankNames(tanks: tanks, selected: frontTank.id) { frontId = $0 }
                }
                if hasGuest { guest }
            }
            .padding(.horizontal, Gap.screenMargin)
        }
        .frame(maxWidth: .infinity)
        .onAppear {
            isOnScreen = true
            isLowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
            pinFront()
        }
        .onDisappear { isOnScreen = false }
        .onChange(of: tanks.map(\.id)) { _, _ in pinFront() }
        .onChange(of: stress) { old, new in shake(from: old, to: new) }
        .onReceive(Self.powerChanged) { _ in
            isLowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
        .task(id: waters) { await settleWater() }
        .task(id: canMove) { await watchCover() }
    }

    private var ring: some View {
        TankRingView(
            items: tanks.map { item($0) },
            front: frontIndex,
            events: events,
            isMoving: isMoving,
            isDark: colorScheme == .dark,
            background: UIColor(Theme.background).resolvedColor(
                with: UITraitCollection(userInterfaceStyle: colorScheme == .dark ? .dark : .light)
            ),
            onTap: action
        )
        .frame(maxWidth: .infinity, minHeight: minHeight, maxHeight: Theme.Part.ringTank)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Words.HomeTanks.spoken(tanks, hasGuest: hasGuest))
        .accessibilityHint(Words.HomeTanks.hint)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { action() }
        .accessibilityActions {
            if tanks.count > 1 {
                Button(Words.HomeTanks.nextTank) { turn(by: 1) }
                Button(Words.HomeTanks.previousTank) { turn(by: -1) }
            }
        }
        .accessibilityIdentifier("homeTanks")
    }

    /// 昨晚有魚來過、還沒看是誰。
    private var hasGuest: Bool { !model.aquarium.guests.isEmpty }

    private var guest: some View {
        Button(action: action) {
            Text(Words.NightFeed.homeHint)
                .font(Typo.subheadline.font)
                .foregroundStyle(Theme.accentStrong)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: Metric.touch)
                .contentShape(Rectangle())
        }
        .buttonStyle(.row)
        .accessibilityIdentifier("homeTankGuest")
    }
}

// MARK: - 先看哪一缸

private extension HomeTankRing {
    /// 最需要注意的那一缸：超出的先，再來是花掉的比例最高的。一樣就排前面的。
    var neediest: Int {
        var best = 0
        for index in tanks.indices where isNeedier(tanks[index], than: tanks[best]) { best = index }
        return best
    }

    func isNeedier(_ tank: TankStatus, than other: TankStatus) -> Bool {
        let isOver = tank.level == .over
        guard isOver == (other.level == .over) else { return isOver }
        return tank.fillPercent > other.fillPercent
    }

    /// 還沒選過、或選的那一缸不在了，就看最需要注意的那缸。
    var currentIndex: Int { tanks.firstIndex { $0.id == frontId } ?? neediest }

    var frontTank: TankStatus { tanks[currentIndex] }

    var frontIndex: Binding<Int> {
        Binding(
            get: { currentIndex },
            set: { index in
                guard tanks.indices.contains(index) else { return }
                frontId = tanks[index].id
            }
        )
    }

    /// 把一開始看的那缸記下來，之後數字怎麼變都不會自己轉走。
    func pinFront() {
        let id = frontTank.id
        if frontId != id { frontId = id }
    }

    func turn(by step: Int) {
        let index = (currentIndex + step + tanks.count) % tanks.count
        frontId = tanks[index].id
    }
}

// MARK: - 缸裡有什麼、剛剛發生什麼

private extension HomeTankRing {
    func item(_ tank: TankStatus) -> TankRingItem {
        TankRingItem(
            id: tank.id,
            scene: TankModelNames.scene(of: tank.category),
            fish: fish(in: tank),
            waterPercent: shownWater[tank.id] ?? tank.waterPercent
        )
    }

    /// 一條魚一個模型名字，剛記下的那一條已經算在裡面。
    func fish(in tank: TankStatus) -> [String] {
        let most = Theme.Part.ringFishMax
        if let category = tank.category {
            return Array(repeating: TankModelNames.fish(of: category), count: min(tank.fishCount, most))
        }
        var school = model.monthSchool(limit: most).map { TankModelNames.fish(of: $0) }
        // 分類很多時，剛記下的那一類可能排不進前幾條，換掉最後一條讓牠在。
        if let arriving, arriving.tank == tank.id, !school.contains(arriving.fish), !school.isEmpty {
            school[school.count - 1] = arriving.fish
        }
        return school
    }

    /// 剛記下的那一筆。等記一筆的視窗收掉才掉進去。
    var arriving: TankRingEvents.Arrival? {
        guard let row = model.stripNewcomer, let tank = model.stripTank(of: row, in: tanks) else { return nil }
        return TankRingEvents.Arrival(
            id: row.id, tank: tank.id, fish: TankModelNames.fish(of: model.category(of: row)), delay: Motion.afterSheet
        )
    }

    var events: TankRingEvents {
        var homes: [UUID: String] = [:]
        for row in leaving {
            if let tank = model.stripTank(of: row, in: tanks) { homes[row.id] = tank.id }
        }
        return TankRingEvents(
            arriving: arriving,
            leaving: leaving.map(\.id).filter { homes[$0] != nil },
            leavingTank: homes,
            rocks: rocks
        )
    }

    var stress: RingStress {
        RingStress(
            ledger: model.currentLedgerId,
            tanks: Set(tanks.map(\.id)),
            over: Set(tanks.filter { $0.level == .over }.map(\.id)),
            isMonthOver: model.home.isOver
        )
    }

    /// 剛超出的那一缸晃一下。整個月剛超出時，晃剛剛動到的那一筆住的那缸。
    func shake(from old: RingStress, to new: RingStress) {
        guard !reduceMotion, old.ledger == new.ledger else { return }
        var ids = new.over.subtracting(old.over).intersection(old.tanks)
        if new.isMonthOver, !old.isMonthOver, let touched = model.stripTouched(in: tanks) {
            ids.insert(touched.id)
        }
        guard !ids.isEmpty else { return }
        Task {
            // 記一筆、改一筆的視窗收掉才晃，不然看不到。
            try? await Task.sleep(for: .seconds(Motion.afterSheet))
            for id in ids { rocks[id, default: 0] += 1 }
        }
    }

    var waters: [String: Int] {
        Dictionary(tanks.map { ($0.id, $0.waterPercent) }, uniquingKeysWith: { first, _ in first })
    }

    /// 剛記下一筆：水位等視窗收掉才變，跟總額卡的數字一樣。減少動態時不等。
    func settleWater() async {
        let target = waters
        if model.stripNewcomer != nil, !reduceMotion {
            try? await Task.sleep(for: .seconds(Motion.afterSheet))
        }
        // 等的時候數字又變了，就交給新的那一次。
        guard !Task.isCancelled else { return }
        shownWater = target
    }
}

/// 缸該不該晃一下看的幾件事。換帳本時數字整個換掉，不算「剛超出」。
private struct RingStress: Equatable {
    let ledger: UUID
    let tanks: Set<String>
    let over: Set<String>
    let isMonthOver: Bool
}

// MARK: - 什麼時候可以動

private extension HomeTankRing {
    static let powerChanged: AnyPublisher<Notification, Never> = NotificationCenter.default
        .publisher(for: .NSProcessInfoPowerStateDidChange)
        .receive(on: DispatchQueue.main)
        .eraseToAnyPublisher()

    /// 畫面測試時停住：一直動的畫面會讓測試等不到畫面靜止。
    /// 每一支畫面測試都帶 -slowToast，存進手機的那幾支也有。專門看動態的那條另外帶 -movingTanks。
    static let isUITest: Bool = {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-movingTanks") { return false }
        return AppConfig.current.inMemory || ProcessInfo.processInfo.arguments.contains("-slowToast")
        #else
        return false
        #endif
    }()

    /// 除了有沒有視窗蓋住以外的條件。
    var canMove: Bool {
        !reduceMotion && !isLowPower && scenePhase == .active && isOnScreen && isCurrentPage && !Self.isUITest
    }

    /// 有視窗蓋住就停。剛記下的那幾秒照動，視窗收掉那一下的掉魚才看得到。
    var isMoving: Bool { canMove && (!isCovered || arriving != nil) }

    func watchCover() async {
        guard canMove else { return }
        while !Task.isCancelled {
            let covered = Self.hasCover
            if covered != isCovered { isCovered = covered }
            try? await Task.sleep(for: .seconds(Motion.ringCoverCheck))
        }
    }

    /// 上面有沒有視窗。正在收起來的不算，收的時候後面就看得到魚缸了。
    @MainActor
    static var hasCover: Bool {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .contains { window in
                guard let top = window.rootViewController?.presentedViewController else { return false }
                return !top.isBeingDismissed
            }
    }
}

// MARK: - 模型的名字

/// 哪個分類用哪個 3D 模型（Tank3D.bin 裡的名字，見 docs/3D魚缸-程式介面-2026-12-23.md）。
enum TankModelNames {
    /// 對不到時共用的小魚。
    static let commonFish = "fish-0"
    /// 「這個月」那一缸，和對不到組的缸。
    static let commonScene = "month"

    /// 缸裡擺什麼，看分類的大組。
    static func scene(of category: TxCategory?) -> String {
        guard let category else { return commonScene }
        return scenes[category.group] ?? commonScene
    }

    /// 規則跟像素小魚一樣（AquariumArtMode.species）：有編號用自己的，沒有就用同組第一個大分類的。
    static func fish(of category: TxCategory) -> String {
        guard let code = category.number ?? groupHead[category.group] else { return commonFish }
        return "fish-\(code)"
    }

    private static let scenes: [String: String] = [
        "吃喝": "food", "交通": "move", "購物": "shop", "住家": "home", "玩樂": "play",
        "身體": "body", "學習與工作": "learn", "家人與人情": "people", "錢": "money",
    ]

    /// 每一組帶頭的大分類編號，跟 AquariumArtMode 同一份。
    private static let groupHead: [String: Int] = [
        "吃喝": 1, "交通": 2, "購物": 3, "住家": 5, "玩樂": 6,
        "身體": 7, "學習與工作": 8, "家人與人情": 11, "錢": 12,
    ]
}

// MARK: - 魚缸下面的字

/// 「飲食還能花 2,720」，花超過了是「飲食 超出 90」。
private struct HomeTankNow: View {
    @Environment(LedgerModel.self) private var model

    let tank: TankStatus
    /// 剛記下一筆：數字等視窗收掉才滾。
    let settlesLate: Bool

    /// 「這個月」那一缸跟總額卡寫同一個數字（那邊會先扣固定支出），同一頁不會有兩個答案。
    private var left: Int {
        if tank.category == nil, let budget = model.home.budget { return budget.left }
        return tank.left
    }

    private var isOver: Bool { left < 0 }

    /// 快花完、超出都換淡橘。
    private var color: Color {
        isOver || tank.level != .roomy ? Theme.overBudgetText : Theme.accentStrong
    }

    var body: some View {
        let label = Words.HomeTanks.leftLabel(tank, isOver: isOver)
        let amount = abs(left)
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: Gap.item) {
                caption(label).lineLimit(1)
                figure(amount)
            }
            VStack(spacing: Gap.tight) {
                caption(label)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                figure(amount).minimumScaleFactor(0.6)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label) \(Money.grouped(amount))")
        .accessibilityIdentifier("homeTankNow")
    }

    private func caption(_ text: String) -> some View {
        Text(text)
            .font(Typo.subheadline.font)
            .foregroundStyle(Theme.secondaryText)
    }

    private func figure(_ amount: Int) -> some View {
        AmountText(
            text: Money.grouped(amount), value: amount, color: color, font: Typo.title3.font, settlesLate: settlesLate
        )
        .lineLimit(1)
    }
}

/// 一排分類名，點了換缸。一排放不下就兩個一排，再放不下就一個一排，字不會被切掉。
private struct HomeTankNames: View {
    let tanks: [TankStatus]
    /// 選中的那一缸。
    let selected: String
    let onPick: (String) -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            rows(of: tanks.count, wraps: false)
            rows(of: Theme.Part.ringNameColumns, wraps: false)
            rows(of: 1, wraps: true)
        }
    }

    private func rows(of size: Int, wraps: Bool) -> some View {
        VStack(spacing: Gap.tight) {
            ForEach(Array(stride(from: 0, to: tanks.count, by: size)), id: \.self) { start in
                HStack(spacing: Gap.tight) {
                    ForEach(tanks[start ..< min(start + size, tanks.count)]) { tank in
                        chip(tank, wraps: wraps)
                    }
                }
            }
        }
    }

    private func chip(_ tank: TankStatus, wraps: Bool) -> some View {
        let isSelected = tank.id == selected
        let name = Words.HomeTanks.name(tank)
        return Button {
            onPick(tank.id)
        } label: {
            Text(name)
                .font(Typo.subheadline.font)
                .foregroundStyle(isSelected ? Theme.accentStrong : Theme.secondaryText)
                .lineLimit(wraps ? nil : 1)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Gap.item)
                .padding(.vertical, Gap.tight)
                .background(
                    isSelected ? Theme.accentSoft : Color.clear,
                    in: RoundedRectangle(cornerRadius: Theme.badgeRadius, style: .continuous)
                )
                .frame(minWidth: Metric.touch, minHeight: Metric.touch)
                .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("homeTank_\(name)")
    }
}
