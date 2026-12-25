import FinanceCore
import SwiftUI

/// 帳本清單最下面的「開旅行帳本」。要完整版：沒買先開付費頁，買好付費頁自己關，接著開。
/// 退款之後，已經開的旅行帳本照常能記、能看、能改匯率，只是這一顆會再帶到付費頁。
struct TravelAddButton: View {
    @Environment(LedgerModel.self) private var model

    @State private var gate = FullGate()
    @State private var isOpen = false

    var body: some View {
        Button {
            gate.run { isOpen = true }
        } label: {
            Label(Words.Trip.add, systemImage: "airplane")
                .font(Typo.headline.font)
                .foregroundStyle(Theme.accent)
                .frame(maxWidth: .infinity, minHeight: Metric.touch)
                .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .disabled(model.loadFailed)
        .accessibilityIdentifier("travelAdd")
        .fullVersionGate($gate, reason: Words.Trip.needsFull)
        .sheet(isPresented: $isOpen) {
            TravelLedgerSheet()
                .environment(model)
        }
    }
}

/// 開一本旅行帳本：名字、用哪一種錢、匯率。按「開這一本」就換過去。
/// 顏色不問，先給一個沒用過的，之後在「改帳本」可以換。
struct TravelLedgerSheet: View {
    @Environment(LedgerModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    private enum Field {
        case name
        case code
    }

    /// 選單上「其他」那一項的代號。清單裡的是幣別代碼。
    private static let otherChoice = ""

    @State private var name = ""
    @State private var choice = Travel.common.first?.code ?? TravelLedgerSheet.otherChoice
    @State private var customCode = ""
    @State private var rateText = ""
    @State private var saveFailed = false
    @FocusState private var focus: Field?

    private var isOther: Bool { choice == Self.otherChoice }
    private var problem: Ledgers.Problem? { model.ledgerProblem(name, excluding: nil) }

    /// 選好的那一種錢。選「其他」但代碼還沒打對是 nil。
    private var currency: TravelCurrency? {
        guard isOther else { return Travel.currency(choice) }
        return Travel.cleanCode(customCode).map(Travel.currency)
    }

    /// 幣別和匯率都填對了才有。
    private var money: TravelMoney? {
        guard let currency = currency, let rate = Travel.parseRate(rateText) else { return nil }
        return TravelMoney(code: currency.code, rateMicros: rate)
    }

    private var isDirty: Bool { !name.isEmpty || !rateText.isEmpty || !customCode.isEmpty }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Gap.section) {
                    namePart
                    currencyPart
                    TravelRateField(currency: currency, text: $rateText, hint: Words.Trip.rateHint)
                    Text(Words.Trip.note)
                        .font(Typo.footnote.font)
                        .foregroundStyle(Theme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, Gap.screenMargin)
                .padding(.vertical, Gap.group)
            }
            .scrollDismissesKeyboard(.immediately)
            .background(Theme.background.ignoresSafeArea())
            .safeAreaInset(edge: .bottom, spacing: 0) { saveButton }
            .navigationTitle(Words.Trip.add)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(Words.cancel) { dismiss() }
                        .accessibilityIdentifier("travelCancel")
                }
            }
            .alert(Words.Failure.saveTitle, isPresented: $saveFailed) {
                Button(Words.ok, role: .cancel) {}
            } message: {
                Text(Words.Failure.saveMessage)
            }
        }
        .tint(Theme.accent)
        .interactiveDismissDisabled(isDirty)
        .onAppear { focus = .name }
    }

    private var namePart: some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            caption(Words.Ledgers.name)
            TextField(
                Words.Ledgers.name, text: $name,
                prompt: Text(Words.Trip.namePrompt).foregroundStyle(Theme.secondaryText)
            )
            .font(Typo.body.font)
            .focused($focus, equals: .name)
            .submitLabel(.done)
            .onSubmit { focus = nil }
            .frame(minHeight: Metric.row)
            .padding(.horizontal, Gap.cardPad)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
            .accessibilityIdentifier("travelName")
            if problem == .duplicate {
                Text(Words.Ledgers.duplicate)
                    .font(Typo.footnote.font)
                    .foregroundStyle(Theme.destructive)
                    .accessibilityIdentifier("travelDuplicate")
            }
        }
    }

    private var currencyPart: some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            caption(Words.Trip.currency)
            Picker(Words.Trip.currency, selection: $choice) {
                ForEach(Travel.common) { item in
                    Text(Words.Trip.option(item)).tag(item.code)
                }
                Text(Words.Trip.other).tag(Self.otherChoice)
            }
            .pickerStyle(.menu)
            .frame(maxWidth: .infinity, minHeight: Metric.row, alignment: .leading)
            .padding(.horizontal, Gap.item)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
            .accessibilityIdentifier("travelCurrency")
            if isOther { codeField }
        }
    }

    /// 清單裡沒有的，自己打代碼。
    private var codeField: some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            TextField(
                Words.Trip.other, text: $customCode,
                prompt: Text(Words.Trip.codePrompt).foregroundStyle(Theme.secondaryText)
            )
            .font(Typo.body.font)
            .textInputAutocapitalization(.characters)
            .autocorrectionDisabled()
            .focused($focus, equals: .code)
            .submitLabel(.done)
            .onSubmit { focus = nil }
            .frame(minHeight: Metric.row)
            .padding(.horizontal, Gap.cardPad)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
            .accessibilityIdentifier("travelCode")
            if !customCode.isEmpty, currency == nil {
                Text(Words.Trip.codeBad)
                    .font(Typo.footnote.font)
                    .foregroundStyle(Theme.destructive)
                    .accessibilityIdentifier("travelCodeBad")
            }
        }
    }

    private func caption(_ text: String) -> some View {
        Text(text)
            .font(Typo.footnote.font)
            .foregroundStyle(Theme.secondaryText)
    }

    private var saveButton: some View {
        Button(action: save) {
            Text(Words.Trip.create)
                .frame(maxWidth: .infinity, minHeight: Metric.button)
                .primaryFill()
                .clipShape(Capsule())
        }
        .buttonStyle(.press)
        .disabled(problem != nil || money == nil)
        .accessibilityIdentifier("travelSave")
        .padding(.horizontal, Gap.screenMargin)
        .padding(.vertical, Gap.group)
        .background(Theme.background)
    }

    private func save() {
        guard let money = money else { return }
        // 先給一個跟現在不同的顏色，一眼分得出來。
        let used = Set(model.ledgerList.map(\.color))
        let color = LedgerColor.allCases.first { !used.contains($0) } ?? .blue
        if model.addTravelLedger(name: name, color: color, money: money) {
            dismiss()
        } else {
            saveFailed = true
        }
    }
}
