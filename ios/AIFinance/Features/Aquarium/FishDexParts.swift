import FinanceCore
import SwiftUI

// 圖鑑頁的零件：一條魚在圖鑑裡的三種樣子、點開的詳情（牠喜歡什麼、來過幾次）。
// 魚本身怎麼畫在 FishArt（有圖檔用圖檔，沒有就程式畫），這裡只管沒來過時蓋成剪影、來過了畫淡一點。

extension Theme.Part {
    /// 來過、還沒住下來的魚畫淡一點（不透明度）。
    static let dexFaded: Double = 0.55
    /// 揭曉那一下，彩色的樣子從這個大小長到原本的大小。
    static let dexHatchScale: CGFloat = 0.8
}

/// 一條魚在圖鑑裡的樣子。
enum DexLook: Hashable {
    /// 還沒來過：灰色剪影。
    case unmet
    /// 來過：彩色淡一點。
    case met
    /// 住下來了：彩色。
    case home

    init(_ fish: Fish, in state: AquariumState) {
        if state.livesHere(fish) {
            self = .home
        } else if state.hasMet(fish) {
            self = .met
        } else {
            self = .unmet
        }
    }
}

/// 圖鑑裡的一條魚：格子和詳情共用，大小用 size 給。
/// 還沒來過的把同一張畫壓成灰色剪影（照成就圖章沒拿到時的做法）。
/// 圖不給讀螢幕念，名字和狀態由外面那一層念。
struct DexFishArt: View {
    let fish: Fish
    let look: DexLook
    var size: CGFloat = Theme.Part.stamp

    var body: some View {
        Group {
            switch look {
            case .unmet:
                Theme.disabled
                    .mask { FishArt(fish: fish, size: size) }
            case .met:
                // 先疊成一整張再變淡，不然色塊交疊的地方會透出來。
                FishArt(fish: fish, size: size)
                    .compositingGroup()
                    .opacity(Theme.Part.dexFaded)
            case .home:
                FishArt(fish: fish, size: size)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// 圖鑑一區的標題：左邊名字，右邊見過幾種。
struct DexSectionHead: View {
    let title: String
    let met: Int
    let total: Int

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Gap.item) {
            Text(title)
                .font(Typo.title3.font)
                .foregroundStyle(Theme.primaryText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: Gap.item)
            Text(Words.AquariumDex.metScore(met, of: total))
                .font(Typo.footnote.font.monospacedDigit())
                .foregroundStyle(Theme.secondaryText)
        }
    }
}

/// 詳情的第一張卡：牠喜歡什麼，一條一行。還不知道的留空格，下面說怎麼補。
struct FishWishCard: View {
    let lines: [FishWishLine]
    /// 固定缸、儲蓄深海還沒打開時的一句。
    let closedNote: String?

    var body: some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            Text(Words.AquariumDex.likes)
                .font(Typo.footnote.font)
                .foregroundStyle(Theme.secondaryText)
                .accessibilityAddTraits(.isHeader)
            ForEach(lines) { line in
                Text(line.text)
                    .font(Typo.body.font.monospacedDigit())
                    .foregroundStyle(line.isKnown ? Theme.primaryText : Theme.secondaryText)
                    .accessibilityLabel(Words.NightFeed.spoken(line.text))
                    .accessibilityIdentifier("fishWish_\(line.id)")
            }
            if let closedNote {
                small(closedNote)
            } else if lines.contains(where: { !$0.isKnown }) {
                small(Words.AquariumDex.cluesHint)
                    .accessibilityIdentifier("fishCluesHint")
            }
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func small(_ text: String) -> some View {
        Text(text)
            .font(Typo.footnote.font)
            .foregroundStyle(Theme.secondaryText)
    }
}

/// 詳情的第二張卡：來過幾次、哪天第一次來、哪天住下來。沒來過就沒有這張。
struct FishVisitCard: View {
    let visit: FishVisit
    /// 住下來那天。還沒住下來是 nil。
    let settledDay: String?

    var body: some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            Text(Words.AquariumDex.times(visit.times))
                .font(Typo.headline.font.monospacedDigit())
                .foregroundStyle(Theme.accentStrong)
                .accessibilityIdentifier("fishTimes")
            line(Words.AquariumDex.firstMet(visit.first), id: "fishMetDay")
            if let settledDay {
                line(Words.AquariumDex.settledOn(settledDay), id: "fishSettledDay")
            } else {
                line(
                    Words.AquariumDex.untilHome(max(1, AquariumParams.standard.homeAt - visit.times)),
                    id: "fishUntilHome"
                )
            }
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func line(_ text: String, id: String) -> some View {
        Text(text)
            .font(Typo.subheadline.font.monospacedDigit())
            .foregroundStyle(Theme.secondaryText)
            .accessibilityIdentifier(id)
    }
}

/// 點一格出來的詳情（整頁高的視窗）：大的魚、名字、一句介紹、牠喜歡什麼、來過幾次。
struct FishDetailView: View {
    @Environment(LedgerModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    let fish: Fish
    /// 今晚的樣子，看有沒有牠要的那一組缸。
    let night: Night

    private var state: AquariumState { model.aquarium }

    private var closedNote: String? {
        let special: SpecialTank
        switch fish.tank {
        case .daily: return nil
        case .fixed: special = .fixed
        case .deep: special = .deep
        }
        return state.isOpen(special) ? nil : Words.AquariumDex.tankClosed(special)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: Gap.group) {
                DexFishArt(fish: fish, look: DexLook(fish, in: state), size: Theme.Part.stampLarge)
                    .padding(.bottom, Gap.group)
                Text(Words.AquariumDex.name(fish))
                    .font(Typo.title2.font)
                    .foregroundStyle(Theme.primaryText)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("fishName")
                Text(Words.AquariumDex.intro(fish))
                    .font(Typo.body.font)
                    .foregroundStyle(Theme.secondaryText)
                    .accessibilityIdentifier("fishIntro")
                FishWishCard(lines: model.wishLines(of: fish, night: night), closedNote: closedNote)
                    .padding(.top, Gap.item)
                if let visit = state.visits[fish.id] {
                    FishVisitCard(visit: visit, settledDay: state.settled[fish.id])
                }
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, Gap.screenMargin)
            .padding(.top, Gap.pageTop)
            .padding(.bottom, Gap.section)
        }
        .background(Theme.background.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button {
                dismiss()
            } label: {
                ReconcileButtonLabel(title: Words.close)
            }
            .buttonStyle(.press)
            .accessibilityIdentifier("fishClose")
            .padding(.horizontal, Gap.screenMargin)
            .padding(.vertical, Gap.group)
            .background(Theme.background)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }
}
