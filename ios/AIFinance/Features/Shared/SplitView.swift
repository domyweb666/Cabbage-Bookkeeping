import FinanceCore
import SwiftUI

/// 共用帳本頁上的「分帳」那一列。要完整版：自己買了，或開這本帳的人買了，都能進。
/// 都沒買先開付費頁，買好付費頁自己關，接著進去；被邀請的人看到的那句會多說「開這本帳的人買了，大家都能用」。
struct SplitEntrySection: View {
    @Environment(LedgerModel.self) private var model

    let ledger: Ledger

    @State private var gate = FullGate()
    @State private var isOpen = false

    /// 被邀請的人，不是開這本帳的人。
    private var isGuest: Bool { !SharedLedgers.shared.isOwner(ledger.id) }

    var body: some View {
        Section {
            Button {
                if model.ownerBoughtFull(ledger.id) {
                    isOpen = true
                } else {
                    gate.run { isOpen = true }
                }
            } label: {
                HStack(spacing: Gap.group) {
                    Image(systemName: "arrow.left.arrow.right.circle.fill")
                        .font(Typo.headline.font)
                        .foregroundStyle(Theme.accent)
                        .accessibilityHidden(true)
                    Text(Words.Split.title)
                        .font(Typo.body.font)
                        .foregroundStyle(Theme.primaryText)
                    Spacer(minLength: Gap.item)
                    Image(systemName: "chevron.right")
                        .font(Typo.footnote.font)
                        .foregroundStyle(Theme.secondaryText)
                        .accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity, minHeight: Metric.row, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.row)
            .accessibilityIdentifier("splitEntry")
            .fullVersionGate($gate, reason: isGuest ? Words.Split.forSplitGuest : Words.Split.forSplit)
            .sheet(isPresented: $isOpen) {
                SplitView(ledger: ledger)
                    .environment(model)
            }
        }
    }
}

/// 分帳：每個人付了多少、該分攤多少，誰給誰，最下面一顆結清。
struct SplitView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(LedgerModel.self) private var model

    let ledger: Ledger

    /// 跟 iCloud 問到的自己的編號。同步已經知道的話用不到。
    @State private var fetchedMe: String?
    @State private var confirmSettle = false
    @State private var confirmUndo = false

    private var shared: SharedLedgers { .shared }
    private var myId: String? { SplitIdentity.real(shared.saved.user) ?? fetchedMe }
    /// 連著 iCloud 時要知道自己真正的編號才能結清，不然存下來的紀錄在別人手機上對不起來。
    private var knowsMe: Bool { !SharedLedgers.isCloudReady || myId != nil }
    private var board: SplitBoard { SplitBoard(ledger: ledger.id, model: model, shared: shared, myId: myId) }

    var body: some View {
        let board = self.board
        NavigationStack {
            List {
                Group {
                    Section {
                        Text(board.headline)
                            .font(Typo.title3.font)
                            .foregroundStyle(Theme.primaryText)
                            .frame(maxWidth: .infinity, minHeight: Metric.row, alignment: .leading)
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityIdentifier("splitHeadline")
                        if board.hasDrifted {
                            Text(Words.Split.drifted)
                                .font(Typo.subheadline.font)
                                .foregroundStyle(Theme.destructive)
                                .accessibilityIdentifier("splitDrifted")
                        }
                    }
                    if board.showsNumbers {
                        peopleSection(board)
                        if !board.transfers.isEmpty { transfersSection(board) }
                    }
                    if board.kind != .alone { notesSection(board) }
                    if board.lastSettlement != nil { undoSection }
                }
                .listRowBackground(Theme.card)
            }
            .ledgerList()
            .background(Theme.background.ignoresSafeArea())
            .safeAreaInset(edge: .bottom, spacing: 0) { settleButton(board) }
            .navigationTitle(Words.Split.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(Words.close) { dismiss() }
                        .accessibilityIdentifier("splitClose")
                }
            }
            .alert(Words.Split.settleTitle(board.settleDay), isPresented: $confirmSettle) {
                Button(Words.Split.settle) { settle() }
                Button(Words.cancel, role: .cancel) {}
            } message: {
                Text(Words.Split.settleMessage(board.settleDay))
            }
            .alert(Words.Split.undoTitle, isPresented: $confirmUndo) {
                Button(Words.Split.undoConfirm) { undo() }
                Button(Words.cancel, role: .cancel) {}
            } message: {
                Text(Words.Split.undoMessage(board.lastSettlement?.throughDay ?? board.today))
            }
        }
        .tint(Theme.accent)
        .task {
            if myId == nil { fetchedMe = await SplitIdentity.fetch() }
        }
        // 開著的時候這本不再共用了（主人停掉、被移出去）：沒有東西可以分，收起來。
        .onChange(of: shared.isShared(ledger.id)) { _, isShared in
            if !isShared { dismiss() }
        }
    }

    // MARK: - 動作

    private func settle() {
        guard knowsMe, let record = board.settlement(at: Date()) else { return }
        shared.keep(record)
    }

    private func undo() {
        guard let last = board.lastSettlement else { return }
        shared.keep(last.cancelled(at: Date()))
    }

    // MARK: - 每一段

    private func header(_ text: String) -> some View {
        Text(text)
            .font(Typo.footnote.font)
            .foregroundStyle(Theme.secondaryText)
    }

    private func peopleSection(_ board: SplitBoard) -> some View {
        Section {
            ForEach(board.result.people) { person in
                VStack(alignment: .leading, spacing: Gap.tight) {
                    Text(board.name(person.id))
                        .font(Typo.body.font)
                        .foregroundStyle(Theme.primaryText)
                    Text(Words.Split.paid(person.paid, share: person.isFormer ? nil : person.share))
                        .font(Typo.footnote.font.monospacedDigit())
                        .foregroundStyle(Theme.secondaryText)
                }
                .frame(maxWidth: .infinity, minHeight: Metric.row, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
        } header: {
            header(Words.Split.peopleHeader)
        }
    }

    private func transfersSection(_ board: SplitBoard) -> some View {
        Section {
            ForEach(board.transfers, id: \.self) { transfer in
                VStack(alignment: .leading, spacing: Gap.tight) {
                    Text(Words.Split.transfer(board.name(transfer.from), board.name(transfer.to), transfer.amount))
                        .font(Typo.body.font.monospacedDigit())
                        .foregroundStyle(Theme.primaryText)
                    // 旅行帳本多一行約合台幣；一般的帳本沒有這一行。
                    TravelAbout(amount: transfer.amount, ledger: board.ledger)
                }
                .frame(maxWidth: .infinity, minHeight: Metric.row, alignment: .leading)
            }
        } header: {
            header(Words.Split.transfersHeader)
        }
    }

    /// 小灰字：算到哪天、上次結到哪天、哪些沒算、怎麼算的。
    private func notesSection(_ board: SplitBoard) -> some View {
        Section {
            if board.showsNumbers, let day = board.result.lastDay {
                Text(Words.Split.counted(through: day, count: board.result.count, total: board.result.total))
            }
            if let day = SplitSettle.lastSettledDay(board.saved) {
                Text(Words.Split.lastSettled(day))
            }
            if board.fixedSkipped > 0 {
                Text(Words.Split.fixedSkipped(board.fixedSkipped))
                    .accessibilityIdentifier("splitFixedSkipped")
            }
            if !knowsMe {
                Text(Words.Shared.failedInvite)
            }
            Text(Words.Split.rule)
        }
        .font(Typo.footnote.font)
        .foregroundStyle(Theme.secondaryText)
    }

    private var undoSection: some View {
        Section {
            Button {
                confirmUndo = true
            } label: {
                Text(Words.Split.undo)
                    .font(Typo.body.font)
                    .foregroundStyle(Theme.accent)
                    .frame(maxWidth: .infinity, minHeight: Metric.row, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.row)
            .accessibilityIdentifier("splitUndo")
        }
    }

    @ViewBuilder
    private func settleButton(_ board: SplitBoard) -> some View {
        if board.canSettle {
            Button {
                confirmSettle = true
            } label: {
                Text(Words.Split.settle)
                    .frame(maxWidth: .infinity, minHeight: Metric.button)
                    .primaryFill()
                    .clipShape(Capsule())
            }
            .buttonStyle(.press)
            .disabled(!knowsMe)
            .accessibilityIdentifier("splitSettle")
            .padding(.horizontal, Gap.screenMargin)
            .padding(.vertical, Gap.group)
            .background(Theme.background)
        }
    }
}
