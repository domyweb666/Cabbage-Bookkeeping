import FinanceCore
import SwiftUI

/// 連續記帳勾著沒有。記在手機上，下次開記一筆還在。
enum ContinuousEntry {
    static let storageKey = "baicai.continuousEntry"
}

/// 記一筆：按金額、點分類、記下。改一筆也用同一個畫面。
/// 多米 2026-11-27：記一筆改回彈出視窗（常駐分頁太擠、打備註時版面會跳），開 app 時自動彈出來。
struct EntrySheet: View {
    enum Mode: Hashable {
        case new
        case edit(Txn)
    }

    @Environment(LedgerModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let mode: Mode
    /// 記新的時預先填好的日子（查某一天按「記在這一天」，多米 2026-12-10）。沒給就是今天。
    var day: String?
    /// 記下之後要做的事。分頁列的記一筆用它切回明細（多米 2026-11-28）。
    var onSaved: () -> Void = {}

    @State private var type: TxType = .expense
    @State private var pad = AmountPad()
    @State private var categoryId: UUID?
    @State private var date = Date()
    @State private var note = ""
    @State private var isOneOff = false
    /// 剛打開時的內容，用來看有沒有動過。
    @State private var opened: EntryForm?
    @State private var showCategories = false
    @State private var confirmDelete = false
    @State private var saveFailed = false
    /// 掃發票：開著相機、剛掃到等相機關好再填、填進來的那張（記下成功才記進掃過的清單）、記過的那張要問。
    @State private var scanning = false
    @State private var scannedText: String?
    @State private var invoice: InvoiceQR?
    @State private var repeatedInvoice: InvoiceQR?
    /// 連續記帳（多米 2026-12-09）：勾著的時候，記下之後不收起來，清成下一筆接著記。只有記新的才有。
    @AppStorage(ContinuousEntry.storageKey) private var continuous = false
    /// 這次打開連續記了幾筆。記過就把「取消」換成「關閉」，也用來把分類格捲回最上面。
    @State private var savedCount = 0
    /// 剛記下那一筆的提示。還在、而且下一筆還沒開始填，就顯示在金額卡上。
    @State private var savedToast: Toast.ID?
    @FocusState private var noteFocused: Bool

    private static let contentID = "entryContent"
    private let columns = Array(repeating: GridItem(.flexible(), spacing: Gap.group), count: 4)

    private var original: Txn? {
        if case .edit(let row) = mode { return row }
        return nil
    }

    private var form: EntryForm {
        EntryForm(
            type: type,
            amount: pad.value,
            occurredOn: model.days.day(of: date),
            categoryId: categoryId,
            note: note,
            isOneOff: isOneOff
        )
    }

    private var canSave: Bool { form.fields != nil }

    /// 動過的內容不給滑掉，要走就按「取消」。
    private var isDirty: Bool {
        guard let opened else { return false }
        return form != opened
    }

    /// 記下之後留在這一頁接著記。改一筆不會。
    private var keepsGoing: Bool { original == nil && continuous }

    /// 連續記帳剛記下的那一筆。開始填下一筆、按了復原、提示時間到，就是 nil。
    private var justSaved: Toast? {
        guard let toast = model.toast, toast.id == savedToast, !isDirty else { return nil }
        return toast
    }

    /// 可以選到的最後一天是今天。
    private var latestDate: Date { model.days.date(of: model.today) ?? Date() }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                amount
                // 多米 2026-12-10：「買了什麼」放上面，緊接在金額下面。打字時鍵盤從下面升起來，不會把這一格推來推去。
                noteField
                    .padding(.horizontal, Gap.screenMargin)
                    .padding(.top, Gap.item)
                    .padding(.bottom, Gap.tight)
                categoryHeader
                ScrollViewReader { proxy in
                    ScrollView { scrolled }
                    // 平常字級：白卡固定，格子在卡片裡捲。大字：卡片跟著日期、備註一起捲。
                    .background(isLarge ? Color.clear : Theme.card)
                    .clipShape(RoundedRectangle(cornerRadius: isLarge ? 0 : Theme.cardRadius, style: .continuous))
                    .padding(.horizontal, isLarge ? 0 : Gap.screenMargin)
                    // 打開就看得到選好的那一格。
                    .onChange(of: opened) { _, form in
                        guard let id = form?.categoryId else { return }
                        Task { proxy.scrollTo(id) }
                    }
                    // 點到露一半的格子，捲到看得到整格。
                    .onChange(of: categoryId) { _, id in
                        guard let id, !isLarge else { return }
                        withAnimation(scrollMotion) { proxy.scrollTo(id) }
                    }
                    // 連續記帳清成下一筆，格子捲回最上面。
                    .onChange(of: savedCount) { _, _ in
                        withAnimation(scrollMotion) { proxy.scrollTo(Self.contentID, anchor: .top) }
                    }
                    .scrollDismissesKeyboard(.interactively)
                    // 分類超過一個畫面時閃一下捲軸，看得出下面還有。
                    .scrollIndicatorsFlash(onAppear: true)
                    .scrollIndicatorsFlash(trigger: type)
                }

                // 分類再多，日期和連續記帳都固定在鍵盤上面看得到。
                if !typeSize.isAccessibilitySize {
                    details
                        .padding(.horizontal, Gap.screenMargin)
                        .padding(.top, Gap.item)
                }

                // 打備註時讓位給系統鍵盤。
                if !noteFocused {
                    Keypad(pad: $pad, canSave: canSave, onSave: save)
                        .padding(.horizontal, Gap.screenMargin)
                        .padding(.vertical, Gap.group)
                }
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
            .confirmationDialog(Words.Entry.deleteTitle, isPresented: $confirmDelete, titleVisibility: .visible) {
                Button(Words.Entry.deleteConfirm, role: .destructive) {
                    if let original {
                        dismiss()
                        model.delete(original)
                    }
                }
                Button(Words.cancel, role: .cancel) {}
            }
            .alert(Words.Failure.saveTitle, isPresented: $saveFailed) {
                Button(Words.ok, role: .cancel) {}
            } message: {
                Text(Words.Failure.saveMessage)
            }
            .alert(
                Words.Invoice.seenTitle,
                isPresented: Binding(get: { repeatedInvoice != nil }, set: { if !$0 { repeatedInvoice = nil } }),
                presenting: repeatedInvoice
            ) { seen in
                Button(Words.Invoice.recordAnyway) { fill(seen) }
                Button(Words.cancel, role: .cancel) {}
            } message: { seen in
                Text(Words.Invoice.seenMessage(seen))
            }
            // 相機關好才填，記過的提醒才不會跟關相機撞在一起。
            .sheet(isPresented: $scanning, onDismiss: takeScanned) {
                InvoiceScanSheet { text in
                    scannedText = text
                    scanning = false
                }
            }
        }
        .tint(Theme.accent)
        // 連續記帳時視窗不收，新成就的小卡也要在這裡看得到。
        .achievementBanner()
        .interactiveDismissDisabled(isDirty)
        .sheet(isPresented: $showCategories) {
            NavigationStack { CategoryPickerView(kind: type, showsDone: true) }
                .tint(Theme.accent)
        }
        .onAppear(perform: load)
        // 填的時候先叫醒震動，按「記下」那一下才準時。叫醒只維持幾秒，所以每動一次叫一次。
        .onChange(of: form) { _, _ in Haptics.prepareSaved() }
        .onChange(of: type) { _, newType in
            // 換成收入或支出時，對不上的分類要清掉。
            categoryId = model.book.selection(categoryId, kind: newType, keeping: original?.categoryId)
        }
        .onChange(of: model.book) { _, book in
            // 選好的分類不再顯示，就當作還沒選。
            categoryId = book.selection(categoryId, kind: type, keeping: original?.categoryId)
        }
    }

    /// 減少動態時直接捲到位。
    private var scrollMotion: Animation? { reduceMotion ? nil : Motion.change }

    private var isLarge: Bool { typeSize.isAccessibilitySize }

    @ViewBuilder
    private var scrolled: some View {
        if isLarge {
            VStack(spacing: Gap.section) {
                categoryGrid
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
                // 字放到很大時位置不夠，日期和連續記帳跟著一起捲。
                details
            }
            .padding(.horizontal, Gap.screenMargin)
            .padding(.bottom, Gap.item)
            .id(Self.contentID)
        } else {
            categoryGrid.id(Self.contentID)
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            // 連續記過幾筆之後叫「關閉」：寫「取消」會讓人以為剛記的也不算。
            // 不用「完成」，打備註時右邊已經有一顆收鍵盤的「完成」。
            Button(savedCount > 0 ? Words.close : Words.cancel) { dismiss() }
                .accessibilityIdentifier("entryCancel")
        }
        ToolbarItem(placement: .principal) {
            Picker(Words.Entry.kind, selection: $type) {
                ForEach(TxType.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            .frame(width: Theme.Part.kindPicker)
        }
        ToolbarItem(placement: .primaryAction) {
            if noteFocused {
                Button(Words.done) { noteFocused = false }
            } else if original != nil {
                Button(Words.Entry.delete, role: .destructive) { confirmDelete = true }
                    .tint(Theme.destructive)
                    .accessibilityIdentifier("entryDelete")
            } else {
                // 可有可無的捷徑：放在頂部列右邊的小圖示，不跟「記下」搶。
                Button(action: scan) {
                    Image(systemName: "qrcode.viewfinder")
                        .frame(minWidth: Metric.touch, minHeight: Metric.touch)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(Words.Invoice.scan)
                .accessibilityIdentifier("scanInvoice")
            }
        }
    }

    /// 這一筆是什麼、多少錢。
    private var amount: some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            amountRow
            if let hint = budgetHint {
                Text(hint.text)
                    .font(Typo.footnote.font)
                    .foregroundStyle(hint.isOver ? Theme.destructive : Theme.secondaryText)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .accessibilityIdentifier("entryBudgetHint")
            }
        }
        .padding(.horizontal, Gap.cardPad)
        .padding(.vertical, Gap.group)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .overlay { savedNotice }
        .animation(reduceMotion ? nil : Motion.change, value: justSaved)
        .padding(.horizontal, Gap.screenMargin)
        .padding(.top, Gap.item)
    }

    /// 記這一筆之後，這個月還能花多少、那一類還剩多少（多米 2026-12-10：記帳時提醒超出或還剩多少能花）。
    /// 只算這個月的支出；沒訂預算就不講。改一筆時先把原本那筆加回去再算。
    private var budgetHint: (text: String, isOver: Bool)? {
        guard type == .expense else { return nil }
        let thisMonth = model.days.monthStart(of: model.today)
        let day = model.days.day(of: date)
        guard model.days.monthStart(of: day) == thisMonth else { return nil }
        var back = 0
        var backInCategory = 0
        if let original, original.type == .expense, model.days.monthStart(of: original.occurredOn) == thisMonth {
            back = original.amount
            if original.categoryId == categoryId { backInCategory = original.amount }
        }
        var parts: [String] = []
        var isOver = false
        if let status = model.home.budget {
            let after = status.left + back - pad.value
            isOver = after < 0
            parts.append(Words.Entry.budgetAfter(after))
        }
        if let category = model.book.find(categoryId),
           let line = model.categoryBudgets().first(where: { $0.category.id == category.id }) {
            let after = line.left + backInCategory - pad.value
            isOver = isOver || after < 0
            parts.append(Words.Entry.categoryAfter(category.name, after))
        }
        return parts.isEmpty ? nil : (parts.joined(separator: "，"), isOver)
    }

    private var amountRow: some View {
        HStack(spacing: Gap.group) {
            PickedCategory(category: model.book.find(categoryId))
            Spacer(minLength: 0)
            HStack(alignment: .firstTextBaseline, spacing: Gap.tight) {
                Text(Words.currency)
                    .font(Typo.subheadline.font)
                    .foregroundStyle(Theme.secondaryText)
                AmountText(
                    text: Money.grouped(pad.value),
                    color: pad.value == 0 ? Theme.secondaryText : Theme.primaryText,
                    font: .system(.largeTitle, design: .rounded).bold()
                )
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .accessibilityIdentifier("entryAmount")
            }
            // 位置不夠的時候先縮分類名，金額最後才縮。
            .layoutPriority(1)
        }
    }

    /// 連續記帳時視窗不收，明細上的提示條看不到，所以剛記下的那一筆（含復原）蓋在金額卡上。
    /// 這時金額卡本來就是空的；一開始填下一筆就讓開。
    @ViewBuilder
    private var savedNotice: some View {
        if let toast = justSaved {
            HStack(spacing: Gap.group) {
                Image(systemName: "checkmark.circle.fill")
                    .font(Typo.title3.font)
                    .foregroundStyle(Theme.accent)
                    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                    .accessibilityHidden(true)
                Text(toast.message)
                    .font(Typo.subheadline.font)
                    .foregroundStyle(Theme.primaryText)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .accessibilityIdentifier("entrySavedText")
                Spacer(minLength: 0)
                if toast.undo != nil {
                    Button(Words.Ledger.undo) { model.undo(toast) }
                        .font(Typo.subheadline.font.weight(.semibold))
                        .frame(minWidth: Metric.touch, minHeight: Metric.touch)
                        .accessibilityIdentifier("entryUndo")
                }
            }
            .padding(.horizontal, Gap.cardPad)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
            .transition(.opacity)
        }
    }

    /// 固定在格子上面，分類捲到哪裡都按得到「編輯」。
    private var categoryHeader: some View {
        HStack {
            Text(Words.Entry.category)
                .foregroundStyle(Theme.secondaryText)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: Gap.item)
            Button {
                noteFocused = false
                showCategories = true
            } label: {
                Text(Words.Entry.editCategories)
                    .foregroundStyle(Theme.accent)
                    .frame(minWidth: Metric.touch, minHeight: Metric.touch, alignment: .trailing)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .accessibilityLabel(Words.Entry.editCategoriesSpoken)
            .accessibilityIdentifier("editCategories")
        }
        .font(Typo.subheadline.font)
        .padding(.horizontal, Gap.screenMargin + Gap.tight)
    }

    private var categoryGrid: some View {
        LazyVGrid(columns: columns, spacing: isLarge ? Gap.section : Gap.group) {
            ForEach(model.book.choices(type, keeping: original?.categoryId)) { category in
                CategoryCell(category: category, isSelected: category.id == categoryId) {
                    if categoryId != category.id { Haptics.selected() }
                    categoryId = category.id
                }
                .accessibilityLabel(category.name)
                .accessibilityAddTraits(category.id == categoryId ? .isSelected : [])
                .accessibilityIdentifier("category_\(category.name)")
            }
        }
        .padding(Gap.group)
    }

    private var details: some View {
        VStack(spacing: Gap.group) {
            // 多米 2026-12-10：「一次性」拿掉了（舊紀錄的記號照樣留著不動），連續記帳搬到這一排右邊，
            // 正好在數字鍵盤上面、「記下」那一欄的正上方。字放到很大時改成上下兩排。
            let row = isLarge
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: Gap.group))
                : AnyLayout(HStackLayout(spacing: Gap.group))
            row {
                datePicker
                if !isLarge { Spacer(minLength: 0) }
                continuousButton
            }
            .frame(minHeight: Metric.touch)
            // 收據照片記完再補，所以只在改一筆出現。打備註時讓位。
            if let original, !noteFocused {
                ReceiptStrip(txnId: original.id)
            }
        }
    }

    /// 備註：前面一支筆、裡面看分類問一句，看起來是「等你寫一句」而不是「可以跳過」。
    /// 點到整塊都會開鍵盤；寫了字，筆變實心。
    private var noteField: some View {
        HStack(spacing: Gap.item) {
            Image(systemName: note.isEmpty ? "pencil.line" : "pencil")
                .font(Typo.body.font.weight(.semibold))
                .foregroundStyle(Theme.accent)
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                .accessibilityHidden(true)
            TextField(
                Words.Entry.note, text: $note,
                prompt: Text(Words.Entry.notePrompt(model.book.find(categoryId))).foregroundStyle(Theme.secondaryText)
            )
                .focused($noteFocused)
                .submitLabel(.done)
                .onSubmit { noteFocused = false }
                .accessibilityIdentifier("entryNote")
        }
        .padding(.horizontal, Gap.cardPad)
        .frame(minHeight: Metric.field)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.keyRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.keyRadius, style: .continuous)
                .strokeBorder(noteFocused ? Theme.accent : .clear, lineWidth: Metric.hairline * 1.5)
        }
        .contentShape(Rectangle())
        .onTapGesture { noteFocused = true }
    }

    private var datePicker: some View {
        DatePicker(Words.Entry.date, selection: $date, in: ...latestDate, displayedComponents: .date)
            .labelsHidden()
            .environment(\.locale, Locale(identifier: "zh_TW"))
            .environment(\.timeZone, model.days.timeZone)
            .accessibilityIdentifier("entryDate")
    }

    /// 連續記帳的勾選。改一筆沒有這顆。
    @ViewBuilder
    private var continuousButton: some View {
        if original == nil {
            Button {
                continuous.toggle()
            } label: {
                Label(Words.Entry.continuous, systemImage: continuous ? "checkmark.circle.fill" : "circle")
                    .font(Typo.subheadline.font)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .foregroundStyle(continuous ? Theme.accent : Theme.secondaryText)
                    .frame(minHeight: Metric.touch)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .accessibilityAddTraits(continuous ? .isSelected : [])
            .accessibilityHint(Words.Entry.continuousHint)
            .accessibilityIdentifier("entryContinuous")
        }
    }

    private func load() {
        guard opened == nil else { return }
        let newDay = day.map { min($0, model.today) } ?? model.today
        let start = original.map { EntryForm(editing: $0, book: model.book) } ?? EntryForm(today: newDay)
        opened = start
        type = start.type
        pad = AmountPad(value: start.amount)
        categoryId = start.categoryId
        date = model.days.date(of: start.occurredOn) ?? latestDate
        note = start.note
        isOneOff = start.isOneOff
    }

    private func save() {
        guard let fields = form.fields else { return }
        let done = original.map { model.update($0, with: fields) } ?? model.add(fields)
        guard done else {
            saveFailed = true
            return
        }
        if let invoice {
            // 紀錄已經存好了。這份只用來提醒重複，寫不進去也不擋人，下次掃到同一張只是不會提醒。
            _ = try? InvoiceLog.shared.record(invoice)
        }
        onSaved()
        guard keepsGoing else {
            dismiss()
            return
        }
        startNext()
    }

    /// 連續記帳：留在這一頁，清成下一筆。日期和支出收入留著，其他清掉（規則在 EntryForm.next）。
    private func startNext() {
        let next = form.next()
        savedToast = model.toast?.id
        invoice = nil
        noteFocused = false
        pad = AmountPad()
        categoryId = next.categoryId
        note = next.note
        isOneOff = next.isOneOff
        // 清好的樣子當成新的起點：還沒動就可以往下滑掉。
        opened = next
        savedCount += 1
    }

    /// 按「掃發票」。畫面測試沒有相機，帶了 -invoiceQR 就當作掃到那串。
    private func scan() {
        noteFocused = false
        if let text = InvoiceScanInjection.text {
            take(text)
        } else {
            scanning = true
        }
    }

    private func takeScanned() {
        guard let text = scannedText else { return }
        scannedText = nil
        take(text)
    }

    /// 掃到一張：記過的先問，沒記過直接填。
    private func take(_ text: String) {
        guard let read = InvoiceQR.parse(text) else { return }
        // 讀不到掃過的清單就當沒記過，照樣讓人記。
        if (try? InvoiceLog.shared.contains(read)) == true {
            repeatedInvoice = read
        } else {
            fill(read)
        }
    }

    /// 金額填總計額、日期填開立日；備註空的才放第一個品名。分類不猜，照使用者選的。
    private func fill(_ read: InvoiceQR) {
        invoice = read
        // 發票一定是花出去的錢。
        type = .expense
        if read.total > 0, String(read.total).count <= AmountPad.maxDigits {
            pad = AmountPad(value: read.total)
        }
        // 日期最晚到今天。
        if read.day <= model.today, let day = model.days.date(of: read.day) {
            date = day
        }
        if note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, let name = read.firstItemName {
            note = String(name.prefix(EntryForm.maxNoteLength))
        }
    }
}

/// 金額左邊：選了哪一類。還沒選是一格虛線。
private struct PickedCategory: View {
    let category: TxCategory?

    var body: some View {
        HStack(spacing: Gap.group) {
            if let category {
                CategoryIcon(category: category)
            } else {
                RoundedRectangle(cornerRadius: Theme.badgeRadius, style: .continuous)
                    .strokeBorder(Theme.tertiaryText, style: Theme.Part.emptyBadge)
                    .frame(width: Theme.Part.badge, height: Theme.Part.badge)
                    .accessibilityHidden(true)
            }
            Text(category?.name ?? Words.Entry.pickCategory)
                .font(category == nil ? Typo.body.font : Typo.title3.font)
                .foregroundStyle(category == nil ? Theme.secondaryText : Theme.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .accessibilityLabel(category.map { Words.Entry.picked($0.name) } ?? Words.Entry.pickCategory)
        }
    }
}

/// 分類格。記一筆和固定支出共用。
struct CategoryCell: View {
    let category: TxCategory
    let isSelected: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(spacing: Gap.tight) {
                // 每一類都帶自己的顏色：沒選是淡色底配有色圖示，選到變實心再加一圈，一眼分得出類型和選了哪一格。
                Image(systemName: category.icon)
                    .font(Typo.title3.font)
                    // 色塊大小固定，圖示放大到這裡為止，不撐出去。
                    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                    .foregroundStyle(isSelected ? Theme.onTint : Theme.tint(category.tint))
                    .frame(width: Theme.Part.cellIconWidth, height: Theme.Part.cellIconHeight)
                    .background(
                        isSelected ? Theme.tint(category.tint) : Theme.tint(category.tint).opacity(Theme.tintSoftOpacity),
                        in: RoundedRectangle(cornerRadius: Theme.badgeRadius, style: .continuous)
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: Theme.badgeRadius + Theme.Part.cellRing, style: .continuous)
                            .strokeBorder(isSelected ? Theme.tint(category.tint) : .clear, lineWidth: Theme.Part.cellRing)
                            .padding(-Theme.Part.cellRing * 2)
                    }
                Text(category.name)
                    .font(Typo.footnote.font.weight(isSelected ? .semibold : .regular))
                    .foregroundStyle(Theme.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, minHeight: Theme.Part.cell)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
    }
}

/// 數字鍵盤。右邊一欄是退格和記下。
private struct Keypad: View {
    @Binding var pad: AmountPad
    let canSave: Bool
    let onSave: () -> Void

    private static let keyHeight = Metric.button
    private static let tallHeight: CGFloat = keyHeight * 2 + Gap.item

    var body: some View {
        HStack(spacing: Gap.item) {
            VStack(spacing: Gap.item) {
                row(["1", "2", "3"])
                row(["4", "5", "6"])
                row(["7", "8", "9"])
                row(["00", "0"])
            }
            VStack(spacing: Gap.item) {
                Button {
                    pad.backspace()
                } label: {
                    Image(systemName: "delete.left")
                        .font(Typo.title2.font.weight(.regular))
                        .frame(maxWidth: .infinity, minHeight: Self.tallHeight)
                        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.keyRadius, style: .continuous))
                }
                // 按住連刪。
                .buttonRepeatBehavior(.enabled)
                .accessibilityLabel(Words.Entry.backspace)
                .accessibilityIdentifier("key_back")

                Button(action: onSave) {
                    Text(Words.Entry.save)
                        .frame(maxWidth: .infinity, minHeight: Self.tallHeight)
                        .primaryFill()
                        .clipShape(RoundedRectangle(cornerRadius: Theme.keyRadius, style: .continuous))
                }
                .disabled(!canSave)
                .accessibilityIdentifier("entrySave")
            }
            .frame(width: Theme.Part.keySide)
        }
        .buttonStyle(.press)
        .foregroundStyle(Theme.primaryText)
    }

    private func row(_ keys: [String]) -> some View {
        HStack(spacing: Gap.item) {
            ForEach(keys, id: \.self) { key in
                Button {
                    pad.press(key)
                } label: {
                    Text(key)
                        .font(Typo.title2.font.weight(.regular).monospacedDigit())
                        .frame(maxWidth: .infinity, minHeight: Self.keyHeight)
                        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.keyRadius, style: .continuous))
                }
                .accessibilityIdentifier("key_\(key)")
            }
        }
    }
}
