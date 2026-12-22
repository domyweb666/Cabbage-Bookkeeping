import FinanceCore
import SwiftUI

/// 一本帳的「一起記」：還沒共用時說明會怎樣、按下去邀請；共用中列出誰在記，可以邀請、移出、離開。
struct SharedLedgerView: View {
    @Environment(\.dismiss) private var dismiss

    let ledger: Ledger

    @State private var sheet: SharedInvite.Sheet?
    @State private var isPreparing = false
    @State private var confirmLeave = false

    private var shared: SharedLedgers { .shared }
    private var isShared: Bool { shared.isShared(ledger.id) }
    private var isOwner: Bool { shared.isOwner(ledger.id) }
    private var members: [SharedMember] { shared.members(ledger.id) }

    var body: some View {
        NavigationStack {
            List {
                if let trouble = shared.trouble(ledger.id) {
                    Text(trouble)
                        .font(Typo.subheadline.font)
                        .foregroundStyle(Theme.destructive)
                }
                if isShared, !members.isEmpty { peopleSection }
                Section {
                    Text(Words.Shared.intro)
                    Text(Words.Shared.need)
                }
                .font(Typo.subheadline.font)
                .foregroundStyle(Theme.secondaryText)
                if isShared { leaveSection }
            }
            .ledgerList()
            .background(Theme.background.ignoresSafeArea())
            .safeAreaInset(edge: .bottom, spacing: 0) { inviteButton }
            .navigationTitle(ledger.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(Words.close) { dismiss() }
                        .accessibilityIdentifier("sharedClose")
                }
            }
            .alert(isOwner ? Words.Shared.stopTitle : Words.Shared.leaveTitle, isPresented: $confirmLeave) {
                Button(isOwner ? Words.Shared.stop : Words.Shared.leave, role: .destructive) {
                    shared.leave(ledger.id)
                    dismiss()
                }
                Button(Words.cancel, role: .cancel) {}
            } message: {
                Text(isOwner ? Words.Shared.stopMessage : Words.Shared.leaveMessage)
            }
            .alert(
                Words.Shared.failedTitle,
                isPresented: Binding(get: { shared.problem != nil }, set: { if !$0 { shared.problem = nil } })
            ) {
                Button(Words.ok, role: .cancel) {}
            } message: {
                Text(shared.problem ?? "")
            }
        }
        .tint(Theme.accent)
        .sheet(item: $sheet) { item in
            SharedInviteSheet(
                sheet: item,
                onChange: { shared.sharingChanged($0) },
                onStop: {
                    sheet = nil
                    shared.leave(ledger.id)
                    dismiss()
                },
                onFail: {
                    sheet = nil
                    shared.problem = Words.Shared.failedInvite
                }
            )
            .ignoresSafeArea()
        }
    }

    private var peopleSection: some View {
        Section {
            ForEach(members) { member in
                HStack(spacing: Gap.group) {
                    Image(systemName: "person.crop.circle.fill")
                        .font(Typo.headline.font)
                        .foregroundStyle(member.hasJoined ? Theme.accent : Theme.secondaryText)
                        .accessibilityHidden(true)
                    Text(member.isMe ? Words.Shared.me : SharedLedgers.name(member))
                        .font(Typo.body.font)
                        .foregroundStyle(Theme.primaryText)
                    Spacer(minLength: Gap.item)
                    if let status = status(member) {
                        Text(status)
                            .font(Typo.footnote.font)
                            .foregroundStyle(Theme.secondaryText)
                    }
                }
                .frame(minHeight: Metric.row)
                .accessibilityElement(children: .combine)
            }
        } header: {
            Text(Words.Shared.people)
                .font(Typo.footnote.font)
                .foregroundStyle(Theme.secondaryText)
        }
    }

    private func status(_ member: SharedMember) -> String? {
        if member.isOwner { return Words.Shared.owner }
        return member.hasJoined ? nil : Words.Shared.waiting
    }

    private var leaveSection: some View {
        Section {
            Button(role: .destructive) {
                confirmLeave = true
            } label: {
                Text(isOwner ? Words.Shared.stop : Words.Shared.leave)
                    .font(Typo.body.font)
                    .foregroundStyle(Theme.destructive)
                    .frame(maxWidth: .infinity, minHeight: Metric.row, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.row)
            .accessibilityIdentifier("sharedLeave")
        }
    }

    /// 只有主人能邀請。
    @ViewBuilder private var inviteButton: some View {
        if isOwner {
            Button {
                isPreparing = true
                Task {
                    sheet = await shared.prepareInvite(ledger)
                    isPreparing = false
                }
            } label: {
                Group {
                    if isPreparing {
                        ProgressView().tint(Theme.onTint)
                    } else {
                        Label(isShared ? Words.Shared.manage : Words.Shared.invite, systemImage: "person.badge.plus")
                    }
                }
                .frame(maxWidth: .infinity, minHeight: Metric.button)
                .primaryFill()
                .clipShape(Capsule())
            }
            .buttonStyle(.press)
            .disabled(isPreparing)
            .accessibilityIdentifier("sharedInvite")
            .padding(.horizontal, Gap.screenMargin)
            .padding(.vertical, Gap.group)
            .background(Theme.background)
        }
    }
}
