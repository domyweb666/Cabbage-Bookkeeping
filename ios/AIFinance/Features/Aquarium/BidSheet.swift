import FinanceCore
import SwiftUI

extension Theme.Part {
    /// 喊價視窗的高：標題列、選組、平常那一行、三級、按鈕加起來。放不下時裡面會捲，也能拉到全頁。
    static let bidSheetHeight: CGFloat = 420
    /// 三級魚影那一塊的邊長：大的魚 1 倍就是 64。
    static let bidShadow: CGFloat = 64
    /// 選中的那一格外框。
    static let bidRing: CGFloat = 2
}

/// 喊價和改喊（多米 2026-12-23，草稿 design/aquarium/bid-ui/index.html）：三個金額選一個，按一下就完成。
/// 喊價先選好推薦的那一組和中的那一級；改喊先選好原本那一級，已經花超過的不能選。
struct BidSheet: View {
    @Environment(LedgerModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    let isChanging: Bool

    /// 打開那一刻的階段。喊完階段就變了，視窗收下去的時候還要看得到原本的內容。
    @State private var opened: WeeklyBidStage?
    /// 還沒自己選過是 nil，用預設的。
    @State private var pickedGroup: WeeklyBidGroup?
    @State private var pickedLevel: WeeklyBidLevel?
    /// 存好了、視窗正在收。這時再按一下不算。
    @State private var isDone = false
    @State private var saveFailed = false

    private var stage: WeeklyBidStage { opened ?? model.bidStage }

    /// 能喊的組。改喊時是空的。
    private var offers: [WeeklyBidOffer] {
        guard !isChanging, case .canBid(let list) = stage else { return [] }
        return list
    }

    private var plan: BidPlan? {
        if isChanging {
            guard case .canChange(let now, let levels) = stage else { return nil }
            return BidPlan(now, levels: levels)
        }
        let list: [WeeklyBidOffer] = offers
        guard let offer = list.first(where: { $0.group == pickedGroup }) ?? list.first else { return nil }
        return BidPlan(offer)
    }

    private var isLarge: Bool { typeSize.isAccessibilitySize }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Gap.group) {
                    if let plan {
                        if offers.count > 1 { groupPicker(plan) }
                        status(plan)
                        levels(plan)
                    }
                }
                .padding(.horizontal, Gap.screenMargin)
                .padding(.vertical, Gap.item)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize)
            .background(Theme.background.ignoresSafeArea())
            .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar }
            .navigationTitle(isChanging ? Words.Bid.changeTitle : Words.Bid.sheetTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(Words.cancel) { dismiss() }
                        .accessibilityIdentifier("bidCancel")
                }
            }
            .alert(Words.Failure.saveTitle, isPresented: $saveFailed) {
                Button(Words.ok, role: .cancel) {}
            } message: {
                Text(Words.Bid.saveFailed)
            }
        }
        .tint(Theme.accent)
        .presentationDetents(detents)
        .presentationDragIndicator(.visible)
        .onAppear(perform: hold)
    }

    /// 字放很大時直接全頁，三級才看得完。
    private var detents: Set<PresentationDetent> {
        isLarge ? [.large] : [.height(Theme.Part.bidSheetHeight), .large]
    }

    // MARK: - 選哪一組

    private func groupPicker(_ plan: BidPlan) -> some View {
        let count: Int = isLarge ? min(2, offers.count) : offers.count
        let columns: [GridItem] = Array(repeating: GridItem(.flexible(), spacing: Gap.item), count: count)
        return LazyVGrid(columns: columns, spacing: Gap.item) {
            ForEach(offers, id: \.group) { offer in
                groupButton(offer.group, isSelected: offer.group == plan.group)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Words.Bid.groupPicker)
    }

    private func groupButton(_ group: WeeklyBidGroup, isSelected: Bool) -> some View {
        Button {
            guard !isSelected else { return }
            Haptics.selected()
            pickedGroup = group
            // 換一組，金額整個不一樣，回到中的那一級。
            pickedLevel = nil
        } label: {
            Text(Words.Bid.name(group))
                .font(Typo.subheadline.font.weight(isSelected ? .semibold : .regular))
                .foregroundStyle(isSelected ? Theme.accentStrong : Theme.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, minHeight: Metric.touch)
                .modifier(BidChoiceBox(isSelected: isSelected))
        }
        .buttonStyle(.press)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("bidGroup_" + group.rawValue)
    }

    // MARK: - 平常花多少、三級

    private func status(_ plan: BidPlan) -> some View {
        Text(plan.status)
            .font(Typo.subheadline.font.monospacedDigit())
            .foregroundStyle(Theme.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("bidUsual")
    }

    private func levels(_ plan: BidPlan) -> some View {
        let layout: AnyLayout = isLarge
            ? AnyLayout(VStackLayout(spacing: Gap.item))
            : AnyLayout(HStackLayout(alignment: .top, spacing: Gap.item))
        let selected: WeeklyBidLevel = level(in: plan)
        return layout {
            ForEach(WeeklyBidLevel.allCases, id: \.self) { item in
                BidLevelCell(
                    level: item, fishId: plan.group.fish(item), amount: plan.limits.amount(item),
                    isSelected: item == selected, isOpen: plan.open.contains(item)
                ) {
                    if item != selected { Haptics.selected() }
                    pickedLevel = item
                }
            }
        }
    }

    // MARK: - 底部

    @ViewBuilder
    private var bottomBar: some View {
        if let plan {
            Button(action: place) {
                ReconcileButtonLabel(title: buttonTitle(plan))
            }
            .buttonStyle(.press)
            .accessibilityIdentifier("bidPlace")
            .padding(.horizontal, Gap.screenMargin)
            .padding(.vertical, Gap.group)
            .background(Theme.background)
        }
    }

    private func buttonTitle(_ plan: BidPlan) -> String {
        let picked: WeeklyBidLevel = level(in: plan)
        let amount: Int = plan.limits.amount(picked)
        guard isChanging else { return Words.Bid.place(amount) }
        return picked == plan.start ? Words.Bid.keep : Words.Bid.change(amount)
    }

    // MARK: - 動作

    private func level(in plan: BidPlan) -> WeeklyBidLevel { pickedLevel ?? plan.start }

    /// 記住打開時的階段。剛好跨過能喊的那天，沒東西可選就直接收掉。
    private func hold() {
        guard opened == nil else { return }
        guard plan != nil else {
            dismiss()
            return
        }
        opened = model.bidStage
    }

    /// 存好就收掉視窗，震動在 LedgerModel。
    private func place() {
        guard !isDone, let plan else { return }
        let picked: WeeklyBidLevel = level(in: plan)
        let saved: Bool
        if !isChanging {
            saved = model.placeBid(plan.group, level: picked)
        } else if picked == plan.start {
            saved = model.keepBid()
        } else {
            saved = model.changeBid(to: picked)
        }
        guard saved else {
            saveFailed = true
            return
        }
        isDone = true
        dismiss()
    }
}

/// 視窗上要畫的：哪一組、三級多少錢、哪幾級能選、先選好哪一級。
private struct BidPlan {
    let group: WeeklyBidGroup
    let limits: WeeklyBidLimits
    let status: String
    /// 先選好的那一級。改喊時就是原本喊的。
    let start: WeeklyBidLevel
    let open: Set<WeeklyBidLevel>

    init(_ offer: WeeklyBidOffer) {
        group = offer.group
        limits = offer.limits
        status = Words.Bid.usual(offer)
        start = .medium
        open = Set(WeeklyBidLevel.allCases)
    }

    /// 原本那一級一定能選（照原本的），就算已經花超過。
    init(_ now: WeeklyBidProgress, levels: [WeeklyBidLevel]) {
        group = now.bid.group
        limits = now.bid.limits
        status = Words.Bid.changeStatus(now)
        start = now.bid.level
        open = Set(levels + [now.bid.level])
    }
}

/// 一級：魚影、金額、哪一級。平常直的排，字放很大時橫的排。
private struct BidLevelCell: View {
    @Environment(\.dynamicTypeSize) private var typeSize

    let level: WeeklyBidLevel
    let fishId: String
    let amount: Int
    let isSelected: Bool
    let isOpen: Bool
    let action: () -> Void

    private var isLarge: Bool { typeSize.isAccessibilitySize }

    private var amountColor: Color {
        guard isOpen else { return Theme.disabledText }
        return isSelected ? Theme.accentStrong : Theme.primaryText
    }

    var body: some View {
        Button(action: action) {
            label
                .padding(.horizontal, isLarge ? Gap.cardPad : Gap.tight)
                .padding(.vertical, Gap.group)
                .frame(maxWidth: .infinity)
                .modifier(BidChoiceBox(isSelected: isSelected))
        }
        .buttonStyle(.press)
        .disabled(!isOpen)
        .accessibilityLabel(Words.Bid.levelSpoken(level, amount: amount, isOpen: isOpen))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("bidLevel_" + level.rawValue)
    }

    @ViewBuilder
    private var label: some View {
        if isLarge {
            HStack(spacing: Gap.group) {
                shadow
                VStack(alignment: .leading, spacing: Gap.tight) { words }
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            VStack(spacing: Gap.item) {
                shadow
                VStack(spacing: Gap.tight) { words }
            }
        }
    }

    private var shadow: some View {
        BidFishArt(id: fishId, shade: isOpen ? Theme.fishShadow : Theme.disabled)
            .frame(width: Theme.Part.bidShadow, height: Theme.Part.bidShadow)
    }

    @ViewBuilder
    private var words: some View {
        Text(Money.grouped(amount))
            .font(Typo.title3.font.monospacedDigit())
            .foregroundStyle(amountColor)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
        Text(Words.Bid.levelName(level))
            .font(Typo.subheadline.font)
            .foregroundStyle(isOpen ? Theme.secondaryText : Theme.disabledText)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
    }
}

/// 可以選的一格：平常白底；選中是淡主色底加一圈主色。
private struct BidChoiceBox: ViewModifier {
    let isSelected: Bool

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: Theme.keyRadius, style: .continuous)
    }

    func body(content: Content) -> some View {
        content
            .background(isSelected ? Theme.accentSoft : Theme.card, in: shape)
            .overlay {
                if isSelected {
                    shape.strokeBorder(Theme.accent, lineWidth: Theme.Part.bidRing)
                }
            }
            .contentShape(Rectangle())
    }
}
