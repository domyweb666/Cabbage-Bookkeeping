import FinanceCore
import SwiftUI

// 旅行帳本散在各個畫面上的小塊：匯率欄、改匯率、主畫面那一塊、約合台幣的小字。
// 都自己看是不是旅行帳本，一般的帳本什麼都不畫、不佔位置，所以放進既有畫面不會改到原本的樣子。

// MARK: - 匯率欄

/// 「1 日圓 = ＿ 台幣」，下面一行小字舉例，讓人確認有沒有填反。開帳本和改匯率共用。
struct TravelRateField: View {
    /// 還沒選好哪一種錢是 nil：欄位照樣能打，前面先不寫名字。
    let currency: TravelCurrency?
    @Binding var text: String
    /// 還沒填、或填的不能用時下面寫的那一句。
    let hint: String

    private var money: TravelMoney? {
        guard let currency = currency, let rate = Travel.parseRate(text) else { return nil }
        return TravelMoney(code: currency.code, rateMicros: rate)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            Text(Words.Trip.rate)
                .font(Typo.footnote.font)
                .foregroundStyle(Theme.secondaryText)
            HStack(alignment: .firstTextBaseline, spacing: Gap.item) {
                if let currency = currency {
                    Text(Words.Trip.rateStart(currency))
                        .font(Typo.body.font)
                        .foregroundStyle(Theme.primaryText)
                        .fixedSize()
                }
                TextField(
                    Words.Trip.rate, text: $text,
                    prompt: Text(Words.Trip.ratePrompt).foregroundStyle(Theme.secondaryText)
                )
                .font(Typo.title3.font.monospacedDigit())
                .keyboardType(.decimalPad)
                .foregroundStyle(Theme.primaryText)
                .accessibilityLabel(currency.map(Words.Trip.rateField) ?? Words.Trip.rate)
                .accessibilityIdentifier("travelRate")
                Text(Words.Trip.rateEnd)
                    .font(Typo.body.font)
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize()
            }
            .frame(minHeight: Metric.row)
            .padding(.horizontal, Gap.cardPad)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
            Text(money.map(Words.Trip.example) ?? hint)
                .font(Typo.footnote.font.monospacedDigit())
                .foregroundStyle(Theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("travelRateExample")
        }
    }
}

// MARK: - 改匯率

/// 一列「匯率　1 日圓 = 0.21 台幣 ›」，點了改匯率。放在「改帳本」裡。一般的帳本不畫。
struct TravelRatePart: View {
    @Environment(LedgerModel.self) private var model

    let ledger: Ledger

    @State private var isOpen = false

    var body: some View {
        // 畫面手上那一份可能是舊的（剛改完匯率），跟 model 拿現在的。
        if let money = model.travel(of: ledger.id) {
            Button {
                isOpen = true
            } label: {
                HStack(spacing: Gap.item) {
                    VStack(alignment: .leading, spacing: Gap.tight) {
                        Text(Words.Trip.rate)
                            .font(Typo.footnote.font)
                            .foregroundStyle(Theme.secondaryText)
                        Text(Words.Trip.rateLine(money))
                            .font(Typo.body.font.monospacedDigit())
                            .foregroundStyle(Theme.primaryText)
                    }
                    Spacer(minLength: Gap.item)
                    Text(Words.Trip.changeRate)
                        .font(Typo.subheadline.font)
                        .foregroundStyle(Theme.accent)
                    Image(systemName: "chevron.right")
                        .font(Typo.footnote.font)
                        .foregroundStyle(Theme.accent)
                        .accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity, minHeight: Metric.row, alignment: .leading)
                .padding(.horizontal, Gap.cardPad)
                .padding(.vertical, Gap.item)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
                .contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("travelRateRow")
            .sheet(isPresented: $isOpen) {
                TravelRateSheet(ledger: ledger.id, money: money)
                    .environment(model)
            }
        }
    }
}

/// 改匯率：一個欄位，寫清楚改了之後整本的台幣金額會跟著重算。
struct TravelRateSheet: View {
    @Environment(LedgerModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    let ledger: UUID
    /// 打開時的幣別和匯率。
    let money: TravelMoney

    @State private var text = ""
    @State private var loaded = false
    @State private var saveFailed = false

    private var rate: Int? { Travel.parseRate(text) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Gap.section) {
                    TravelRateField(currency: money.currency, text: $text, hint: Words.Trip.rateHint)
                    Text(Words.Trip.rateWarning)
                        .font(Typo.footnote.font)
                        .foregroundStyle(Theme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("travelRateWarning")
                }
                .padding(.horizontal, Gap.screenMargin)
                .padding(.vertical, Gap.group)
            }
            .scrollDismissesKeyboard(.immediately)
            .background(Theme.background.ignoresSafeArea())
            .safeAreaInset(edge: .bottom, spacing: 0) { saveButton }
            .navigationTitle(Words.Trip.changeRate)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(Words.cancel) { dismiss() }
                        .accessibilityIdentifier("travelRateCancel")
                }
            }
            .alert(Words.Failure.saveTitle, isPresented: $saveFailed) {
                Button(Words.ok, role: .cancel) {}
            } message: {
                Text(Words.Failure.saveMessage)
            }
        }
        .tint(Theme.accent)
        .presentationDetents([.medium, .large])
        .onAppear {
            guard !loaded else { return }
            loaded = true
            text = Travel.rateText(money.rateMicros).replacingOccurrences(of: ",", with: "")
        }
    }

    private var saveButton: some View {
        Button(action: save) {
            Text(Words.Trip.save)
                .frame(maxWidth: .infinity, minHeight: Metric.button)
                .primaryFill()
                .clipShape(Capsule())
        }
        .buttonStyle(.press)
        .disabled(rate == nil)
        .accessibilityIdentifier("travelRateSave")
        .padding(.horizontal, Gap.screenMargin)
        .padding(.vertical, Gap.group)
        .background(Theme.background)
    }

    private func save() {
        guard let rate = rate else { return }
        if model.updateTravelRate(of: ledger, rateMicros: rate) {
            dismiss()
        } else {
            saveFailed = true
        }
    }
}

// MARK: - 主畫面

/// 主畫面總額卡下面那一塊：這個月約合台幣多少、整本兩個數字、匯率（點了可以改）。
/// 一般的帳本不畫，不留空白。place 跟水族館那幾塊一樣：清單裡自己一段，空白頁上自己畫底。
struct TravelHomeSlot: View {
    @Environment(LedgerModel.self) private var model

    let place: MuseumPlace

    @State private var isRateOpen = false

    var body: some View {
        if !model.loadFailed, let figures = model.travelFigures {
            block(figures)
        }
    }

    @ViewBuilder
    private func block(_ figures: TravelFigures) -> some View {
        let inset = EdgeInsets(top: Gap.group, leading: Gap.cardPad, bottom: Gap.item, trailing: Gap.cardPad)
        switch place {
        case .list:
            Section {
                content(figures).listRowInsets(inset)
            }
            .listRowBackground(Theme.card)
            .listSectionSpacing(Gap.group)
        case .page:
            content(figures)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(inset)
                .background(Theme.card)
                .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
                .padding(.horizontal, Gap.screenMargin)
                .padding(.top, Gap.group)
        }
    }

    private func content(_ figures: TravelFigures) -> some View {
        let whole = model.moneyText(figures.wholeLocal, of: model.currentLedgerId)
        return VStack(alignment: .leading, spacing: Gap.tight) {
            Text(Words.Trip.monthAbout(figures.monthTWD))
                .font(Typo.subheadline.font.weight(.medium).monospacedDigit())
                .foregroundStyle(Theme.primaryText)
                .accessibilityIdentifier("travelMonthAbout")
            Text(Words.Trip.whole(whole, twd: figures.wholeTWD))
                .font(Typo.footnote.font.monospacedDigit())
                .foregroundStyle(Theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("travelWhole")
            Button {
                isRateOpen = true
            } label: {
                HStack(spacing: Gap.tight) {
                    Text(Words.Trip.rateLine(figures.money))
                    Image(systemName: "chevron.right")
                        .accessibilityHidden(true)
                }
                .font(Typo.footnote.font.monospacedDigit())
                .foregroundStyle(Theme.accent)
                .frame(minHeight: Metric.touch)
                .contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .accessibilityHint(Words.Trip.changeRate)
            .accessibilityIdentifier("travelRateButton")
            .sheet(isPresented: $isRateOpen) {
                TravelRateSheet(ledger: model.currentLedgerId, money: figures.money)
                    .environment(model)
            }
        }
    }
}

// MARK: - 約合台幣的小字

/// 分帳的轉帳清單每一列下面：「約 NT$252」。那一本不是旅行帳本就不畫。
struct TravelAbout: View {
    @Environment(LedgerModel.self) private var model

    let amount: Int
    let ledger: UUID

    var body: some View {
        if let money = model.travel(of: ledger) {
            Text(Words.Trip.about(money.twd(amount)))
                .font(Typo.footnote.font.monospacedDigit())
                .foregroundStyle(Theme.secondaryText)
        }
    }
}

/// 記一筆的金額下面那一行：打了數字就寫約合台幣多少。
/// 還沒打的時候，有小數的錢（美元、歐元）先提醒只記整數。一般的帳本不畫，那張卡的高度跟以前一樣。
struct TravelEntryLine: View {
    @Environment(LedgerModel.self) private var model

    let amount: Int

    var body: some View {
        if let money = model.travel {
            Text(amount == 0 && money.currency.hasCents ? Words.Trip.wholeOnly : Words.Trip.about(money.twd(amount)))
                .font(Typo.footnote.font.monospacedDigit())
                .foregroundStyle(Theme.secondaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                // 記一筆的高度是算好的，字放大到這裡為止，不然數字鍵盤會被推出去。
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                .accessibilityIdentifier("travelEntryAbout")
        }
    }
}
