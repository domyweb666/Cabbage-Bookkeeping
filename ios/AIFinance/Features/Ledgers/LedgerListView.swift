import FinanceCore
import SwiftUI

/// 要編輯的帳本。ledger 是 nil 代表新增。
struct LedgerTarget: Identifiable {
    let ledger: Ledger?

    var id: String { ledger?.id.uuidString ?? "new" }
}

/// 設定 › 帳本（K7），帳本頁的換帳本（LedgerSwitchSheet）也是這一份：一本一列，寫這個月花多少，打勾的是現在這本。
/// 點一下換過去；左滑或按住可以改名字、刪除（最後一本不能刪）；最下面新增帳本。
struct LedgerListView: View {
    @Environment(LedgerModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var target: LedgerTarget?
    @State private var deleting: Ledger?
    /// 打開哪一本的「一起記」。
    @State private var sharing: Ledger?

    private let title: String
    /// 點了一本之後做什麼。換帳本的視窗要收起來，設定裡的清單留著。
    private let onPick: () -> Void

    init(title: String = Words.Ledgers.title, onPick: @escaping () -> Void = {}) {
        self.title = title
        self.onPick = onPick
    }

    private var shared: SharedLedgers { .shared }

    var body: some View {
        Group {
            if model.loadFailed {
                EmptyMessage(title: Words.Failure.loadTitle, message: Words.Failure.loadMessage)
            } else {
                List {
                    Section {
                        ForEach(model.ledgerList) { ledger in
                            row(ledger)
                        }
                    } footer: {
                        VStack(alignment: .leading, spacing: Gap.tight) {
                            Text(model.hasManyLedgers ? Words.Ledgers.listHint : Words.Ledgers.note)
                            if MuseumLayer.isOn, SharedLedgers.isOffered { Text(Words.LedgerDay.sharedNote) }
                        }
                        .font(Typo.footnote.font)
                        .foregroundStyle(Theme.secondaryText)
                    }
                    .listRowBackground(Theme.card)
                }
                .ledgerList()
                .animation(reduceMotion ? Motion.changeReduced : Motion.change, value: model.ledgerList)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .sheet(item: $target) { LedgerEditView(ledger: $0.ledger) }
        .sheet(item: $sharing) { SharedLedgerView(ledger: $0) }
        // 重裝過的手機，打開這一頁就把以前共用的找回來。
        .onAppear { shared.connect() }
        .alert(
            Words.Ledgers.deleteTitle(deleting?.name ?? ""),
            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })
        ) {
            Button(Words.Ledgers.deleteConfirm, role: .destructive) {
                if let deleting { shared.delete(deleting) }
                deleting = nil
            }
            Button(Words.cancel, role: .cancel) { deleting = nil }
        } message: {
            Text(deleteMessage)
        }
    }

    private var deleteMessage: String {
        guard let deleting else { return "" }
        return shared.deleteMessage(deleting.id)
            ?? Words.Ledgers.deleteMessage(records: model.recordCount(of: deleting.id))
    }

    /// 左邊整塊是換到這本，右邊的小人是一起記。「我的帳本」不能共用，沒有小人。
    private func row(_ ledger: Ledger) -> some View {
        HStack(spacing: Gap.item) {
            switchButton(ledger)
            if SharedLedgers.isOffered, !ledger.isMain {
                Button {
                    sharing = ledger
                } label: {
                    Image(systemName: shared.isShared(ledger.id) ? "person.2.fill" : "person.badge.plus")
                        .font(Typo.body.font)
                        .foregroundStyle(Theme.accent)
                        .frame(width: Metric.row, height: Metric.row)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.press)
                .accessibilityLabel(Words.Shared.buttonSpoken(ledger.name))
                .accessibilityIdentifier("ledgerShare_\(ledger.name)")
            }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if model.hasManyLedgers {
                Button(role: .destructive) {
                    deleting = ledger
                } label: {
                    Label(Words.Ledgers.delete, systemImage: "trash")
                }
            }
            Button {
                target = LedgerTarget(ledger: ledger)
            } label: {
                Label(Words.Ledgers.rename, systemImage: "pencil")
            }
            .tint(Theme.accent)
        }
    }

    private func switchButton(_ ledger: Ledger) -> some View {
        let isCurrent = ledger.id == model.currentLedgerId
        return Button {
            model.switchLedger(to: ledger.id)
            onPick()
        } label: {
            HStack(spacing: Gap.group) {
                Image(systemName: ledger.symbol)
                    .font(Typo.body.font)
                    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                    .foregroundStyle(Theme.onTint)
                    .frame(width: Theme.Part.badge, height: Theme.Part.badge)
                    .background(
                        ledger.color.color,
                        in: RoundedRectangle(cornerRadius: Theme.badgeRadius, style: .continuous)
                    )
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Gap.tight) {
                    Text(ledger.name)
                        .font(Typo.headline.font)
                        .foregroundStyle(Theme.primaryText)
                    Text(model.monthSpentLine(ledger))
                        .font(Typo.footnote.font.monospacedDigit())
                        .foregroundStyle(Theme.secondaryText)
                    if let people = shared.companions(ledger.id) {
                        Text(people)
                            .font(Typo.footnote.font)
                            .foregroundStyle(Theme.secondaryText)
                    }
                }
                Spacer(minLength: Gap.item)
                if isCurrent {
                    Image(systemName: "checkmark")
                        .font(Typo.headline.font)
                        .foregroundStyle(Theme.accent)
                        .accessibilityHidden(true)
                }
            }
            .frame(minHeight: Metric.row)
            .contentShape(Rectangle())
        }
        .buttonStyle(.row)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
        .accessibilityIdentifier("ledgerRow_\(ledger.name)")
        .contextMenu {
            Button {
                target = LedgerTarget(ledger: ledger)
            } label: {
                Label(Words.Ledgers.rename, systemImage: "pencil")
            }
            if model.hasManyLedgers {
                Button(role: .destructive) {
                    deleting = ledger
                } label: {
                    Label(Words.Ledgers.delete, systemImage: "trash")
                }
            }
        }
    }

    private var bottomBar: some View {
        VStack(spacing: Gap.group) {
            ToastSlot()
            Button {
                target = LedgerTarget(ledger: nil)
            } label: {
                Label(Words.Ledgers.add, systemImage: "plus")
                    .frame(maxWidth: .infinity, minHeight: Metric.button)
                    .primaryFill()
                    .clipShape(Capsule())
            }
            .buttonStyle(.press)
            .disabled(model.loadFailed)
            .accessibilityIdentifier("ledgerAdd")
            // 旅行帳本（完整版）：用當地的錢記。
            TravelAddButton()
        }
        .padding(.horizontal, Gap.screenMargin)
        .padding(.vertical, Gap.group)
        .background(Theme.background)
    }
}
