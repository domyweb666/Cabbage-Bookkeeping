import FinanceCore
import SwiftUI

// 看共用帳本時，帳本頁總額卡上面那一條「分帳　小安要給你 1,240 元 ›」，點了進分帳。
// 有人要給誰才有；沒有人加入、還沒支出、大家付的一樣多、都結清了，都沒有這一條。

/// 那一條要寫的。記著是哪一本的，換帳本那一下才不會畫到上一本。
struct LedgerSplitLine: Equatable {
    let ledger: UUID
    /// 跟分帳那一頁最上面同一句。
    let text: String
}

struct LedgerSplitBar: View {
    @Environment(LedgerModel.self) private var model

    let line: LedgerSplitLine
    let action: () -> Void

    /// 自己和開這本帳的人都沒買：只寫「分帳」，不先說金額。
    private var text: String? {
        model.ownerBoughtFull(line.ledger) || FullVersion.shared.isUnlocked ? line.text : nil
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: Gap.group) {
                Image(systemName: "person.2")
                    .font(Typo.body.font)
                    .foregroundStyle(Theme.accent)
                // 字放大時一排放不下，那一句換到下一排。
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: Gap.group) { words }
                    VStack(alignment: .leading, spacing: Gap.tight) { words }
                }
                Spacer(minLength: Gap.item)
                Image(systemName: "chevron.right")
                    .font(Typo.footnote.font)
                    .foregroundStyle(Theme.accent)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.row)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([Words.Split.title, text].compactMap { $0 }.joined(separator: "，"))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("ledgerSplit")
    }

    @ViewBuilder
    private var words: some View {
        Text(Words.Split.title)
            .font(Typo.subheadline.font)
            .foregroundStyle(Theme.secondaryText)
        if let text {
            Text(text)
                .font(Typo.headline.font.monospacedDigit())
                .foregroundStyle(Theme.primaryText)
        }
    }
}

/// 掛在帳本頁上：算那一條、開分帳和付費頁。
/// 視窗不能掛在那一條上：在分帳裡按了結清，那一條會不見，視窗會跟著被關掉。
private struct LedgerSplitModifier: ViewModifier {
    @Environment(LedgerModel.self) private var model

    @Binding var line: LedgerSplitLine?
    @Binding var opens: Bool

    /// 跟 iCloud 問到的自己的編號。同步已經知道的話用不到。
    @State private var fetchedMe: String?
    @State private var gate = FullGate()
    @State private var opened: Ledger?

    /// 會影響那一句的東西。有變才重算，平常重畫不會把整本帳算一遍。
    private struct Input: Equatable {
        let ledger: UUID
        let today: String
        let currency: String?
        let myId: String?
        let members: [SharedMember]
        let rows: [Txn]
        let authors: [UUID: String]
        let settled: [SplitSettlement]
    }

    /// 現在這本沒有共用是 nil。
    @MainActor
    private var input: Input? {
        let shared = SharedLedgers.shared
        let id = model.currentLedgerId
        guard !model.loadFailed, shared.isShared(id) else { return nil }
        return Input(
            ledger: id, today: model.today, currency: model.travel(of: id)?.code,
            myId: SplitIdentity.real(shared.saved.user) ?? fetchedMe, members: shared.members(id),
            rows: model.transactions, authors: shared.authors, settled: shared.settled.filter { $0.ledgerId == id }
        )
    }

    func body(content: Content) -> some View {
        let input = self.input
        content
            .onChange(of: input, initial: true) { _, now in line = now.flatMap { makeLine($0) } }
            .onChange(of: opens) { _, wants in
                guard wants else { return }
                opens = false
                open()
            }
            .task(id: input?.ledger) {
                if let input, input.myId == nil { fetchedMe = await SplitIdentity.fetch() }
            }
            .fullVersionGate(
                $gate,
                reason: SharedLedgers.shared.isOwner(model.currentLedgerId)
                    ? Words.Split.forSplit : Words.Split.forSplitGuest
            )
            .sheet(item: $opened) { ledger in
                SplitView(ledger: ledger)
                    .environment(model)
            }
    }

    @MainActor
    private func makeLine(_ input: Input) -> LedgerSplitLine? {
        // SplitBoard 會把金額後面的字換成這一本的。別本的分帳可能正開著，算完換回去。
        let unit = Words.Split.unit
        defer { Words.Split.unit = unit }
        let board = SplitBoard(ledger: input.ledger, model: model, shared: .shared, myId: input.myId)
        guard board.kind == .open else { return nil }
        return LedgerSplitLine(ledger: input.ledger, text: board.headline)
    }

    /// 跟「一起記」裡的分帳那一列同一套：自己買了、或開這本帳的人買了都能進，都沒買先到付費頁。
    @MainActor
    private func open() {
        let ledger = model.currentLedger
        if model.ownerBoughtFull(ledger.id) {
            opened = ledger
        } else {
            gate.run { opened = ledger }
        }
    }
}

extension View {
    func ledgerSplit(_ line: Binding<LedgerSplitLine?>, opens: Binding<Bool>) -> some View {
        modifier(LedgerSplitModifier(line: line, opens: opens))
    }
}
