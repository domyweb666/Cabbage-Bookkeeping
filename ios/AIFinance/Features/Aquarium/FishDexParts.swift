import FinanceCore
import SwiftUI
import UIKit

// 圖鑑頁的零件：一條魚在圖鑑裡的三種樣子、格子上的小字、點開的詳情（孵化在這裡）、訪客簿的位置。
// 魚本身怎麼畫在 FishArt（有圖檔用圖檔，沒有就程式畫），這裡只管沒遇到時蓋成剪影、遇到了畫淡一點。

extension Theme.Part {
    /// 遇到了還沒孵的魚畫淡一點（不透明度）。
    static let dexFaded: Double = 0.55
    /// 孵出來那一下，彩色的樣子從這個大小長到原本的大小。
    static let dexHatchScale: CGFloat = 0.8
}

/// 一條魚在圖鑑裡的樣子。
enum DexLook: Hashable {
    /// 還沒遇到：灰色剪影。
    case unmet
    /// 遇到了還沒孵：彩色淡一點。
    case met
    /// 孵出來了：彩色。
    case hatched

    init(_ fish: Fish, in state: AquariumState) {
        if state.hasHatched(fish) {
            self = .hatched
        } else if state.hasMet(fish) {
            self = .met
        } else {
            self = .unmet
        }
    }
}

/// 圖鑑裡的一條魚：格子和詳情共用，大小用 size 給。
/// 還沒遇到的把同一張畫壓成灰色剪影（照成就圖章沒拿到時的做法）。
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
            case .hatched:
                FishArt(fish: fish, size: size)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// 格子上名字下面的小字：還沒遇到的累積型寫「3／7」，遇到了寫「遇到了」，現在就能孵的是一顆「可以孵化」小標。
/// 孵出來的、做一次就算又還沒遇到的不寫。
struct DexCellNote: View {
    let fish: Fish
    let look: DexLook
    let canHatch: Bool
    let progress: Int

    var body: some View {
        switch look {
        case .hatched:
            EmptyView()
        case .met:
            if canHatch {
                Text(Words.AquariumDex.canHatchTag)
                    .font(Typo.caption.font)
                    .foregroundStyle(Theme.accentStrong)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, Gap.item)
                    .padding(.vertical, Gap.tight)
                    .background(Theme.accentSoft, in: Capsule())
            } else {
                plain(Words.AquariumDex.metTag)
            }
        case .unmet:
            if fish.isCumulative {
                plain(Words.AquariumDex.score(progress, of: fish.goal))
            }
        }
    }

    private func plain(_ text: String) -> some View {
        Text(text)
            .font(Typo.caption.font.monospacedDigit())
            .foregroundStyle(Theme.secondaryText)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// 詳情中間那張卡：做到什麼會遇到，下面是數到哪了，或哪天遇到、哪天孵出來。
struct FishStoryCard: View {
    let fish: Fish
    /// 遇到那天。還沒遇到是 nil。
    let metDay: String?
    /// 孵出來那天。還沒孵是 nil。
    let hatchedDay: String?
    let progress: Int

    var body: some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            Text(metDay == nil ? Words.AquariumDex.howToMeet : Words.AquariumDex.howMet)
                .font(Typo.footnote.font)
                .foregroundStyle(Theme.secondaryText)
                .accessibilityAddTraits(.isHeader)
            Text(Words.AquariumDex.condition(fish))
                .font(Typo.body.font)
                .foregroundStyle(Theme.primaryText)
                .accessibilityIdentifier("fishCondition")
            if let metDay {
                line(Words.AquariumDex.metOn(metDay), id: "fishMetDay")
            } else if fish.isCumulative {
                line(Words.AquariumDex.count(progress, of: fish), id: "fishProgress")
            }
            if let hatchedDay {
                line(Words.AquariumDex.hatchedOn(hatchedDay), id: "fishHatchedDay")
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
            .foregroundStyle(metDay == nil ? Theme.secondaryText : Theme.accentStrong)
            .accessibilityIdentifier(id)
    }
}

/// 點一格出來的詳情（整頁高的視窗）：大的魚、名字、一句介紹、怎麼遇到，最下面是孵化。
/// 孵化照 AquariumRules.hatchProblem：能孵放按鈕；飼料不夠按鈕不能按、寫還差幾份；
/// 還沒遇到、缸還沒打開、已經孵了都只寫一句，不放孵化鈕。
struct FishDetailView: View {
    let fish: Fish
    /// 圖鑑頁算好的數字，寫進度用。
    let snapshot: AquariumSnapshot

    @Environment(LedgerModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var saveFailed = false

    private var state: AquariumState { model.aquarium }

    private var look: DexLook { DexLook(fish, in: state) }

    private var problem: HatchProblem? { AquariumRules.hatchProblem(fish, state: state) }

    /// 遇到了、缸也開著、還沒孵，才有孵化鈕（飼料不夠時在，但不能按）。
    private var showsHatch: Bool {
        guard let problem else { return true }
        if case .notEnoughFeed = problem { return true }
        return false
    }

    /// 孵出來那一下換成彩色的樣子，小小長出來。減少動態時直接換。
    private var appear: AnyTransition {
        reduceMotion ? .identity : .scale(scale: Theme.Part.dexHatchScale).combined(with: .opacity)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: Gap.group) {
                ZStack {
                    DexFishArt(fish: fish, look: look, size: Theme.Part.stampLarge)
                        .id(look)
                        .transition(appear)
                }
                .animation(reduceMotion ? nil : Motion.candyBack, value: look)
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
                FishStoryCard(
                    fish: fish, metDay: state.met[fish.id], hatchedDay: state.hatched[fish.id],
                    progress: AquariumRules.progress(of: fish, in: snapshot)
                )
                .padding(.top, Gap.item)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, Gap.screenMargin)
            .padding(.top, Gap.pageTop)
            .padding(.bottom, Gap.section)
        }
        .background(Theme.background.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar }
        .alert(Words.Failure.saveTitle, isPresented: $saveFailed) {
            Button(Words.ok, role: .cancel) {}
        } message: {
            Text(Words.AquariumDex.saveFailed)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    /// 最下面：一句現在的狀況、孵化鈕（有的話）、關閉。沒有孵化鈕時，關閉就是主要按鈕。
    private var bottomBar: some View {
        VStack(spacing: Gap.item) {
            if let note = Words.AquariumDex.status(problem, fish: fish) {
                Text(note)
                    .font(Typo.subheadline.font.monospacedDigit())
                    .foregroundStyle(Theme.secondaryText)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("fishStatus")
            }
            if showsHatch {
                Button(action: hatch) {
                    ReconcileButtonLabel(title: Words.AquariumDex.hatch(fish.cost))
                }
                .buttonStyle(.press)
                .disabled(problem != nil)
                .accessibilityIdentifier("fishHatch")
            }
            DexCloseButton(isPrimary: !showsHatch, id: "fishClose") { dismiss() }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, Gap.screenMargin)
        .padding(.vertical, Gap.group)
        .background(Theme.background)
    }

    /// 用飼料孵出來。先存進手機，成功了畫面才變；一個動作只震一次。
    private func hatch() {
        let day = model.today
        var done = false
        let saved = model.updateAquarium { next in
            done = AquariumRules.hatch(fish, state: &next, on: day)
        }
        guard saved else {
            Haptics.failed()
            saveFailed = true
            return
        }
        guard done else { return }
        Haptics.saved()
        UIAccessibility.post(notification: .announcement, argument: Words.AquariumDex.hatchedSpoken(fish))
    }
}

/// 詳情最下面的「關閉」。上面有孵化鈕時是一行字；只有它一顆時是主要按鈕的樣子。
struct DexCloseButton: View {
    let isPrimary: Bool
    let id: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            if isPrimary {
                ReconcileButtonLabel(title: Words.close)
            } else {
                Text(Words.close)
                    .font(Typo.headline.font)
                    .foregroundStyle(Theme.accent)
                    .frame(maxWidth: .infinity, minHeight: Metric.touch)
                    .contentShape(Rectangle())
            }
        }
        .buttonStyle(.press)
        .accessibilityIdentifier(id)
    }
}

/// 訪客簿：留下來的訪客（AquariumState.guestbook），一張卡一列一隻，新的在上面。還沒有就一句話。
/// 標題和說明在 FishDexView，這裡不重複。
struct VisitorBook: View {
    @Environment(LedgerModel.self) private var model

    /// 哪個月來的是誰。月份（yyyy-MM）一個月只有一隻，拿來當編號。
    private struct Guest: Identifiable {
        let month: String
        let kind: Visitor.Kind

        var id: String { month }
    }

    private var guests: [Guest] {
        model.aquarium.guestbook.reversed().map { Guest(month: $0.month, kind: $0.record.kind) }
    }

    var body: some View {
        let list = guests
        if list.isEmpty {
            Text(Words.AquariumMonth.bookEmpty)
                .font(Typo.subheadline.font)
                .foregroundStyle(Theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .card()
                .accessibilityIdentifier("visitorBookEmpty")
        } else {
            VStack(spacing: 0) {
                ForEach(list) { guest in
                    if guest.id != list.first?.id { RowDivider() }
                    GuestRow(
                        kind: guest.kind, month: model.days.monthTitle(of: guest.month), id: "guest_\(guest.month)"
                    )
                }
            }
            .padding(.horizontal, Gap.cardPad)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        }
    }
}
