import FinanceCore
import SwiftUI

// 員工：售票員、飼育員、導覽員、採購員，全館各一位。這個檔是設施視窗裡「員工」那一區，和點了某一位開的視窗。
// 還沒開第 2 館只寫一句；還沒請的視窗最下面一顆金黃的「請〇〇」；在職的是培訓和請走，都是淡底的按鈕。
// 規則在 FinanceCore 的 MuseumStaff，這裡只畫。字在 Words.Staff。

/// 開哪一位的視窗。視窗跟著這個走（sheet(item:)）。
struct MuseumStaffPick: Identifiable, Equatable {
    let kind: MuseumStaffKind
    var id: String { kind.rawValue }
}

/// 員工視窗按下去要做的事。動作在 MuseumView+Staff.swift。
struct MuseumStaffActions {
    /// 請來，或請走以後請回來。
    let hire: () -> Void
    let train: () -> Void
    let dismiss: () -> Void
    let close: () -> Void
}

/// 畫面要寫的幾個數字，從規則換算過來。
enum MuseumStaffFacts {
    private static let params = MuseumParams.standard

    /// 這一位在這一級做到多少：百分之幾、幾個缸、幾間店。
    static func amount(_ kind: MuseumStaffKind, level: Int) -> Int {
        switch kind {
        case .clerk: params.clerkPercent(level: level)
        case .keeper: params.keeperPercent(level: level)
        case .guide: params.guideTanks(level: level)
        case .buyer: params.buyerShops(level: level)
        }
    }

    static func effect(_ kind: MuseumStaffKind, level: Int) -> String {
        Words.Staff.effect(kind, amount: amount(kind, level: level))
    }

    static func salary(_ kind: MuseumStaffKind, level: Int) -> Int {
        params.salary(of: kind, level: max(1, level))
    }

    /// 請這一位（或請回來）要幾張門票，不管現在請不請得了。
    static func hireTickets(_ kind: MuseumStaffKind) -> Int { params.staffHire[kind] ?? 0 }

    /// 換日後那一句：今天換的日才說，隔天就不提。
    static func reportLine(_ report: MuseumStaffReport?, today: String) -> String? {
        guard let report, report.day == today else { return nil }
        return Words.Staff.report(collected: report.collected, restocked: report.restocked)
    }

    /// 換日後館上面說的那一句：員工做的事，再加繁殖室生了小魚。都沒有是 nil。
    static func noticeLine(_ report: MuseumStaffReport?, today: String) -> String? {
        guard let report, report.day == today else { return nil }
        let staff = Words.Staff.report(collected: report.collected, restocked: report.restocked)
        guard let born = report.born else { return staff }
        let baby = Words.Late.born(Words.Museum.fish(born)) + "。"
        return staff.map { $0 + baby } ?? baby
    }
}

/// 員工的小圖：四種各一個符號。
struct MuseumStaffIcon: View {
    let kind: MuseumStaffKind
    var size: CGFloat = Theme.Part.lotIconSmall

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * Theme.Part.lotIconShare, weight: .semibold))
            .foregroundStyle(Theme.accent)
            .frame(width: size, height: size)
            .background(Theme.hallSoft, in: .rect(cornerRadius: Theme.Part.hallTankRadius, style: .continuous))
            .accessibilityHidden(true)
    }

    private var symbol: String {
        switch kind {
        case .clerk: "ticket.fill"
        case .keeper: "fish.fill"
        case .guide: "flag.fill"
        case .buyer: "shippingbox.fill"
        }
    }
}

// MARK: - 設施視窗裡那一區

/// 四位員工一人一列：現在幾級、做什麼、薪水，點了開那一位的視窗。還不能請人時只有一句。
struct MuseumStaffCard: View {
    let state: MuseumState
    /// 換日後員工做了什麼那一句，今天才有。
    let report: String?
    let onOpen: (MuseumStaffKind) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            Text(Words.Staff.cardTitle)
                .font(Typo.title3.font)
                .foregroundStyle(Theme.primaryText)
                .accessibilityAddTraits(.isHeader)
            if MuseumRules.staffIsOpen(state) {
                note(Words.Staff.cardNote)
                if let report {
                    note(Words.Staff.lastOpen(report))
                        .accessibilityIdentifier("museum-staff-report")
                }
                VStack(spacing: 0) {
                    ForEach(Array(MuseumStaffKind.allCases.enumerated()), id: \.element) { index, kind in
                        if index > 0 { RowDivider() }
                        MuseumStaffRow(state: state, kind: kind) { onOpen(kind) }
                    }
                }
            } else {
                note(Words.Staff.locked)
                    .accessibilityIdentifier("museum-staff-locked")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("museum-staff")
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(Typo.subheadline.font.monospacedDigit())
            .foregroundStyle(Theme.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// 一位員工現在怎麼樣，點了開他的視窗。
struct MuseumStaffRow: View {
    let state: MuseumState
    let kind: MuseumStaffKind
    let action: () -> Void

    var body: some View {
        let one = state.staff[kind]
        let pay = Words.Staff.salary(MuseumStaffFacts.salary(kind, level: one.level))
        Button(action: action) {
            HStack(spacing: Gap.group) {
                MuseumStaffIcon(kind: kind)
                VStack(alignment: .leading, spacing: 2) {
                    MuseumFlow {
                        Text(Words.Staff.name(kind))
                            .font(Typo.headline.font)
                            .foregroundStyle(Theme.primaryText)
                        MuseumTag(status(one), .plain)
                        if let ready = ready(one) { MuseumTag(ready, .good) }
                    }
                    line(Words.Staff.does(kind))
                    line(pay)
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: Gap.item)
                Image(systemName: "chevron.right")
                    .font(Typo.footnote.font.weight(.semibold))
                    .foregroundStyle(Theme.tertiaryText)
                    .accessibilityHidden(true)
            }
            .multilineTextAlignment(.leading)
            .padding(.vertical, Gap.item)
            .frame(minHeight: Metric.row)
            .contentShape(Rectangle())
        }
        .buttonStyle(.row)
        .accessibilityLabel(Words.Staff.rowSpoken(kind, status: spokenStatus(one), salary: pay))
        .accessibilityIdentifier("museum-staff-row-\(kind.rawValue)")
    }

    private func line(_ text: String) -> some View {
        Text(text)
            .font(Typo.subheadline.font.monospacedDigit())
            .foregroundStyle(Theme.secondaryText)
    }

    private func status(_ one: MuseumStaff) -> String {
        if one.isHired { return Words.Costs.level(one.level) }
        return one.level > 0 ? Words.Staff.awayLevel(one.level) : Words.Staff.notHired
    }

    /// 現在就請得起、培訓得起才有。請走的人不提，那是玩家自己決定的。
    private func ready(_ one: MuseumStaff) -> String? {
        if one.isHired { return MuseumRules.canTrain(kind, state: state) ? Words.Staff.canTrain : nil }
        return one.level == 0 && MuseumRules.canHire(kind, state: state) ? Words.Staff.canHire : nil
    }

    private func spokenStatus(_ one: MuseumStaff) -> String {
        guard let ready = ready(one) else { return status(one) }
        return status(one) + "，" + ready
    }
}

// MARK: - 視窗

/// 點了某一位開的視窗。said 是剛做完那一句：館上面那一句被視窗蓋住，所以這裡自己再寫一次。
struct MuseumStaffSheet: View {
    let state: MuseumState
    let kind: MuseumStaffKind
    let said: String?
    let actions: MuseumStaffActions

    @State private var asksDismiss = false

    private var one: MuseumStaff { state.staff[kind] }

    var body: some View {
        VStack(spacing: 0) {
            MuseumSheetHead(
                title: Words.Staff.name(kind), note: Words.Staff.does(kind), closeID: "museum-staff-close",
                onClose: actions.close
            )
            ScrollView {
                VStack(spacing: Gap.section) {
                    statusCard
                    if one.isHired {
                        trainCard
                        dismissCard
                    }
                    payCard
                }
                .padding(.horizontal, Gap.screenMargin)
                .padding(.top, Gap.item)
                .padding(.bottom, Gap.section)
            }
            .scrollBounceBehavior(.basedOnSize)
            if !one.isHired { hireFoot }
        }
        .background(Theme.background.ignoresSafeArea())
        .overlay(alignment: .bottom) { saidView }
        .alert(Words.Staff.dismissAsk(kind), isPresented: $asksDismiss) {
            Button(Words.Staff.dismissGo, role: .destructive) { actions.dismiss() }
            Button(Words.cancel, role: .cancel) {}
        } message: {
            Text(Words.Staff.dismissBody(level: one.level, back: MuseumStaffFacts.hireTickets(kind)))
        }
    }

    // MARK: 現在怎麼樣

    private var statusCard: some View {
        // 還沒請、請走的，寫的是請來（請回來）那一級。
        let level = max(1, one.level)
        let effect = MuseumStaffFacts.effect(kind, level: level)
        return VStack(alignment: .leading, spacing: Gap.item) {
            MuseumTag(statusTag, .plain)
                .accessibilityIdentifier("museum-staff-level")
            if one.isHired {
                line(Words.Staff.now(effect))
                    .accessibilityIdentifier("museum-staff-now")
            } else if one.level > 0 {
                note(Words.Staff.awayNote)
                line(Words.Staff.backLine(level, effect))
                    .accessibilityIdentifier("museum-staff-now")
            } else {
                line(Words.Staff.hireLine(effect))
                    .accessibilityIdentifier("museum-staff-now")
            }
            if !one.isHired, let feed = feedLine(to: level, isTraining: false) { line(feed) }
            line(Words.Staff.salary(MuseumStaffFacts.salary(kind, level: level)))
                .accessibilityIdentifier("museum-staff-salary")
            if let extra = kindNote { note(extra) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var statusTag: String {
        if one.isHired { return Words.Costs.level(one.level) }
        return one.level > 0 ? Words.Staff.away : Words.Staff.notHired
    }

    private var kindNote: String? {
        switch kind {
        case .clerk: Words.Staff.clerkNote
        case .keeper: nil
        case .guide: Words.Staff.guideNote
        case .buyer: Words.Staff.buyerNote
        }
    }

    /// 飼育員才有：飼料現在幾張，變成那一級以後幾張。現在沒有飼料要付就不寫。
    private func feedLine(to level: Int, isTraining: Bool) -> String? {
        guard kind == .keeper else { return nil }
        let now = MuseumCosts.feed(state)
        guard now > 0 else { return nil }
        return Words.Staff.feedChange(
            now: now, after: MuseumCosts.feed(state, keeperLevel: level), isTraining: isTraining
        )
    }

    // MARK: 請人

    /// 還沒請、請走了：最下面一顆金黃的。不夠時寫還差幾張，不能按。
    @ViewBuilder private var hireFoot: some View {
        let tickets = MuseumStaffFacts.hireTickets(kind)
        // 只認手上的門票，等著收的要先收。
        let short = max(0, tickets - state.tickets)
        let canHire = MuseumRules.canHire(kind, state: state)
        let title = one.level > 0 ? Words.Staff.back : Words.Staff.hire(kind)
        MuseumSheetFoot(
            note: short > 0 && state.due > 0 ? Words.Takeover.collectFirst(state.due) : Words.Staff.price(tickets),
            title: canHire || short == 0 ? title : Words.Staff.short(short),
            id: "museum-staff-go",
            action: actions.hire
        )
        .disabled(!canHire)
    }

    // MARK: 培訓

    private var trainCard: some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            title(Words.Staff.trainTitle)
            if let price = MuseumRules.trainPrice(kind, state: state) {
                trainUp(level: one.level + 1, tickets: price.tickets)
            } else {
                note(Words.Staff.top)
                    .accessibilityIdentifier("museum-staff-top")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    @ViewBuilder
    private func trainUp(level: Int, tickets: Int) -> some View {
        let canTrain = MuseumRules.canTrain(kind, state: state)
        let short = max(0, tickets - state.tickets)
        line(Words.Staff.trainLine(level, MuseumStaffFacts.effect(kind, level: level)))
            .accessibilityIdentifier("museum-staff-next")
        if let feed = feedLine(to: level, isTraining: true) { line(feed) }
        line(
            Words.Staff.salaryChange(
                now: MuseumStaffFacts.salary(kind, level: one.level), after: MuseumStaffFacts.salary(kind, level: level)
            )
        )
        .accessibilityIdentifier("museum-staff-salary-next")
        note(Words.Staff.price(tickets))
        Button(action: actions.train) {
            MuseumSoftLabel(title: canTrain ? Words.Staff.train(level) : Words.Staff.short(short), fills: true)
        }
        .buttonStyle(.press)
        .disabled(!canTrain)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .padding(.top, Gap.tight)
        .accessibilityLabel(
            canTrain ? Words.Staff.trainSpoken(kind, level: level, tickets: tickets) : Words.Staff.short(short)
        )
        .accessibilityIdentifier("museum-staff-train")
        if short > 0, state.due > 0 {
            note(Words.Takeover.collectFirst(state.due))
        }
    }

    // MARK: 請走

    private var dismissCard: some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            title(Words.Staff.dismissTitle)
            note(Words.Staff.dismissNote(back: MuseumStaffFacts.hireTickets(kind)))
            Button {
                Haptics.selected()
                asksDismiss = true
            } label: {
                MuseumSoftLabel(title: Words.Staff.dismiss(kind), fills: true)
            }
            .buttonStyle(.press)
            .dynamicTypeSize(...DynamicTypeSize.accessibility2)
            .padding(.top, Gap.tight)
            .accessibilityIdentifier("museum-staff-dismiss")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    // MARK: 薪水怎麼付

    private var payCard: some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            title(Words.Staff.payTitle)
            note(Words.Staff.payNote)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    // MARK: 字

    private func title(_ text: String) -> some View {
        Text(text)
            .font(Typo.title3.font)
            .foregroundStyle(Theme.primaryText)
            .accessibilityAddTraits(.isHeader)
    }

    /// 一行放不下的話，在第一個逗號後面換行，不要折在「一天／顧 3 間店」這種地方。
    private func line(_ text: String) -> some View {
        ViewThatFits(in: .horizontal) {
            Text(text).lineLimit(1)
            Text(Self.brokenAtComma(text)).fixedSize(horizontal: false, vertical: true)
        }
        .font(Typo.body.font.monospacedDigit())
        .foregroundStyle(Theme.primaryText)
    }

    private static func brokenAtComma(_ text: String) -> String {
        guard let comma = text.firstIndex(of: "，") else { return text }
        let rest = text[text.index(after: comma)...]
        return rest.isEmpty ? text : String(text[...comma]) + "\n" + String(rest)
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(Typo.subheadline.font.monospacedDigit())
            .foregroundStyle(Theme.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var saidView: some View {
        if let said {
            Text(said)
                .font(Typo.subheadline.font.monospacedDigit())
                .foregroundStyle(Theme.background)
                .multilineTextAlignment(.center)
                .padding(.horizontal, Gap.cardPad)
                .padding(.vertical, Gap.item)
                .background(Theme.primaryText, in: .rect(cornerRadius: Theme.keyRadius, style: .continuous))
                .padding(.horizontal, Gap.screenMargin)
                .padding(.bottom, Gap.group)
                .allowsHitTesting(false)
                .transition(.opacity)
                .accessibilityIdentifier("museum-staff-note")
        }
    }
}
