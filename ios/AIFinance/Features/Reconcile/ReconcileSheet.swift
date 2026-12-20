import FinanceCore
import SwiftUI
import UIKit

/// 對帳（白菜水族館第一段，多米 2026-12-20）。從左上選單「對帳」彈出來，水族館關掉也照樣能用。
/// 示意圖：docs/handoff/boards/V2BaicaiReconcile.png（顏色、字體照 app 現有的）。
/// - 第一次：輸入銀行 app 上的餘額，按「記下這個數字」，下次打開就能對。
/// - 之後：輸入餘額，下面當場算出帳上應該有多少、差多少。對上了直接完成；
///   少了、多了可以補一筆「其他」／「其他收入」把差額補平，或按「我想起來了，自己補記」去記一筆。
/// - 完成之後視窗留著，換成結果（ReconcileResult），按「好」才收。
struct ReconcileSheet: View {
    @Environment(LedgerModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 按了「我想起來了，自己補記」。外面記著，等這個視窗收掉之後再打開記一筆。
    var onRemember: () -> Void = {}

    @State private var balanceText = ""
    /// 存好之後的結果。有了就換成結果畫面。
    @State private var outcome: ReconcileOutcome?
    @State private var saveFailed = false
    @FocusState private var focused: Bool

    /// 輸入的餘額。空白、看不懂是 nil。
    private var actual: Int? { ReconcileInput.amount(of: balanceText) }

    /// 跟帳上比的結果。還沒輸入是 nil。
    private var check: ReconcileCheck? { actual.map { model.reconcileCheck(actual: $0) } }

    private var canFinish: Bool { actual != nil && !model.loadFailed }

    var body: some View {
        NavigationStack {
            Group {
                if let outcome {
                    ReconcileResult(outcome: outcome, onClose: { dismiss() })
                } else {
                    form
                }
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle(Words.Reconcile.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbarItems }
            .alert(Words.Failure.saveTitle, isPresented: $saveFailed) {
                Button(Words.ok, role: .cancel) {}
            } message: {
                Text(Words.Failure.saveMessage)
            }
        }
        .tint(Theme.accent)
        // 填到一半不小心往下滑就白填了。結果畫面可以直接滑掉。
        .interactiveDismissDisabled(outcome == nil && !balanceText.isEmpty)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        // 這個視窗只有一件事：輸入餘額。打開就停在那一格。
        .onAppear { focused = outcome == nil }
    }

    @ToolbarContentBuilder
    private var toolbarItems: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            // 存好了就沒有東西可以取消，結果畫面下面有「好」。
            if outcome == nil {
                Button(Words.cancel) { dismiss() }
                    .accessibilityIdentifier("reconcileCancel")
            }
        }
        // 數字鍵盤沒有收起來的鍵，上面放一顆「完成」。
        ToolbarItemGroup(placement: .keyboard) {
            Spacer()
            Button(Words.done) { focused = false }
                .accessibilityIdentifier("reconcileKeyboardDone")
        }
    }

    // MARK: - 輸入

    private var form: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Gap.group) {
                Text(Words.Reconcile.intro)
                    .font(Typo.subheadline.font)
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, Gap.tight)
                    .accessibilityIdentifier("reconcileIntro")
                balanceCard
                if let check, !check.isFirst, !check.isMatched {
                    ReconcileGapCard(check: check, onRemember: remember)
                }
            }
            .padding(.horizontal, Gap.screenMargin)
            .padding(.vertical, Gap.group)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) { mainButton }
    }

    /// 一張卡：現在的餘額那一格；對過帳之後，下面多兩行（帳上算出來的、差額）。
    private var balanceCard: some View {
        VStack(alignment: .leading, spacing: Gap.group) {
            balanceField
            if let expected = model.expectedBalance {
                RowDivider()
                ReconcileLine(
                    label: Words.Reconcile.expected, value: Money.format(expected), id: "reconcileExpected"
                )
                if let check {
                    ReconcileLine(
                        label: Words.Reconcile.difference, value: Words.Reconcile.differenceValue(check),
                        isStrong: true,
                        // 少了、多了用淡橘，不用紅：差額是提醒，不是做錯事。
                        valueColor: check.isMatched ? Theme.primaryText : Theme.overBudgetText,
                        id: "reconcileDifference"
                    )
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var balanceField: some View {
        VStack(alignment: .leading, spacing: Gap.tight) {
            Text(Words.Reconcile.balance)
                .font(Typo.footnote.font)
                .foregroundStyle(Theme.secondaryText)
            HStack(alignment: .firstTextBaseline, spacing: Gap.tight) {
                Text(Words.currency)
                    .font(Typo.subheadline.font)
                    .foregroundStyle(Theme.secondaryText)
                TextField(Words.Reconcile.balancePrompt, text: $balanceText)
                    .font(Typo.largeTitle.font.monospacedDigit())
                    .foregroundStyle(Theme.primaryText)
                    .keyboardType(.numberPad)
                    .focused($focused)
                    .accessibilityLabel(Words.Reconcile.balance)
                    .accessibilityIdentifier("reconcileBalance")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        // 點這一塊的任何地方都開始填，不用瞄準那一格。
        .onTapGesture { focused = true }
    }

    /// 最下面的主要按鈕。字跟著現在的狀況換：第一次、對上了、少了、多了。
    private var mainTitle: String {
        guard model.hasReconciled else { return Words.Reconcile.saveFirst }
        guard let check else { return Words.Reconcile.finish }
        if check.missing > 0 { return Words.Reconcile.fixMissing }
        if check.extra > 0 { return Words.Reconcile.fixExtra }
        return Words.Reconcile.finish
    }

    private var mainButton: some View {
        Button(action: finish) {
            ReconcileButtonLabel(title: mainTitle)
        }
        .buttonStyle(.press)
        .disabled(!canFinish)
        .accessibilityIdentifier("reconcileDone")
        .padding(.horizontal, Gap.screenMargin)
        .padding(.vertical, Gap.group)
        .background(Theme.background)
    }

    // MARK: - 動作

    /// 存對帳紀錄（有差額就同時補一筆）。震動和「咔」那一聲由 LedgerModel.reconcile 決定，這裡不另外震。
    private func finish() {
        guard let actual else { return }
        focused = false
        guard let result = model.reconcile(actual: actual) else {
            saveFailed = true
            return
        }
        UIAccessibility.post(notification: .announcement, argument: result.headline)
        // 減少動態時也只是淡入淡出，換個曲線。
        withAnimation(reduceMotion ? Motion.changeReduced : Motion.change) { outcome = result }
    }

    /// 自己補記：先跟外面說一聲，再收掉視窗。記一筆要等這個視窗收完才打開（RootView 的 onDismiss）。
    private func remember() {
        focused = false
        onRemember()
        dismiss()
    }
}
