import FinanceCore
import SwiftUI

/// 記一筆：按金額、點分類、記下。改一筆也用同一個畫面。
/// 多米 2026-11-27：記一筆改回彈出視窗（常駐分頁太擠、打備註時版面會跳），開 app 時自動彈出來。
/// 多米 2026-12-15 改版：備註搬到最上面那張白卡（EntryTopCard）、打字時下面出現以前寫過的備註、
/// 「一次性」的按鈕拿掉、連續記帳換成日期右邊的膠囊開關、分類格鬆一點。小零件在 EntryParts.swift。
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
    /// 記下之後要做的事。分頁列的記一筆用它切回明細（多米 2026-11-28）。
    var onSaved: () -> Void

    @State private var type: TxType
    @State private var pad: AmountPad
    @State private var categoryId: UUID?
    @State private var date: Date
    @State private var note: String
    /// 畫面上已經沒有「一次性」的按鈕（多米 2026-12-15 拿掉）。欄位留著：改舊紀錄時原本是一次性的要維持。
    @State private var isOneOff: Bool
    /// 剛打開時的內容，用來看有沒有動過。
    @State private var opened: EntryForm
    /// 出現後跟 model 對過一次了沒（settle）。畫面不讀它，改它不會重畫。
    @State private var settled = false
    /// 打開時是哪一本。打字時加入或離開共用帳本會換本，記下去還是這本。
    @State private var ledgerId: UUID?
    @State private var showCategories = false
    @State private var confirmDelete = false
    @State private var saveFailed = false
    /// 掃發票：開著相機、剛掃到等相機關好再填、填進來的那張（記下成功才記進掃過的清單）、記過的那張要問。
    @State private var scanning = false
    @State private var scannedText: String?
    @State private var invoice: InvoiceQR?
    @State private var repeatedInvoice: InvoiceQR?
    /// 掃發票要完整版：沒買先開付費頁，買好接著掃。
    @State private var scanGate = FullGate()
    /// 連續記帳（多米 2026-12-09）：開著的時候，記下之後不收起來，清成下一筆接著記。只有記新的才有。
    @AppStorage(ContinuousEntry.storageKey) private var continuous = false
    /// 這次打開連續記了幾筆。記過就把「取消」換成「關閉」，也用來把分類格捲回最上面。
    @State private var savedCount = 0
    /// 剛記下那一筆的提示。還在、而且下一筆還沒開始填，就顯示在金額那一列上。
    @State private var savedToast: Toast.ID?
    /// 以前寫過的備註。第一次點備註欄才整理（不佔彈出來那一下），連續記帳每記一筆丟掉重來。
    @State private var notes: NoteBook?
    @FocusState private var noteFocused: Bool
    /// 沒開系統鍵盤時內容區有多高。打備註時照這個高度排，版面才不會被鍵盤擠（pinnedContent）。
    @State private var layoutHeight: CGFloat?
    /// 按下「記下」那一刻的材料份數。視窗正在收的時候照這個畫，才不會跳成下一筆的份數。
    @State private var savedMaterials: Int?
    /// 按下「記下」那一刻，離下一個目標還差多少。理由同上。
    @State private var savedGoal: MuseumEntryGoal?

    private static let contentID = "entryContent"
    private let columns = Array(repeating: GridItem(.flexible(), spacing: Gap.item), count: 4)

    /// day：記新的時候預設記在哪一天（yyyy-MM-dd），查某一天裡的「記在這天」會給；沒給就是今天。
    ///
    /// 內容在這裡就填好，不等 onAppear（多米 2026-12-15：彈出來不順）。
    /// 等 onAppear 才填的話，升起來的第一格先畫一次空的、馬上又整個重畫。
    /// 這裡拿不到 model，「今天」照 LedgerModel 同一個算法自己算；出現後 settle() 再跟 model 對一次。
    init(mode: Mode, day: String? = nil, onSaved: @escaping () -> Void = {}) {
        self.mode = mode
        self.onSaved = onSaved
        let days = Days.local
        let today = AppConfig.current.today ?? days.day(of: Date())
        let start: EntryForm
        if case .edit(let row) = mode {
            start = EntryForm(stored: row)
        } else {
            start = EntryForm(day: day, today: today)
        }
        _type = State(initialValue: start.type)
        _pad = State(initialValue: AmountPad(value: start.amount))
        _categoryId = State(initialValue: start.categoryId)
        _date = State(initialValue: days.date(of: start.occurredOn) ?? Date())
        _note = State(initialValue: start.note)
        _isOneOff = State(initialValue: start.isOneOff)
        _opened = State(initialValue: start)
    }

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
    private var isDirty: Bool { form != opened }

    /// 記下之後留在這一頁接著記。改一筆不會。
    private var keepsGoing: Bool { original == nil && continuous }

    /// 連續記帳剛記下的那一筆。開始填下一筆、按了復原、提示時間到，就是 nil。
    private var justSaved: Toast? {
        guard let toast = model.toast, toast.id == savedToast, !isDirty else { return nil }
        return toast
    }

    /// 可以選到的最後一天是今天。
    private var latestDate: Date { model.days.date(of: model.today) ?? Date() }

    /// 減少動態時直接捲到位。
    private var scrollMotion: Animation? { reduceMotion ? nil : Motion.change }

    private var isLarge: Bool { typeSize.isAccessibilitySize }

    /// 正在打備註、而且這一種（支出或收入）以前寫過備註，白卡下面就留一排給建議。
    /// 打的字對不上任何一句時這一排還在（空的）：一下有一下沒有，下面的分類會跟著跳。
    private var showsSuggestions: Bool {
        guard noteFocused, let notes else { return false }
        return notes.hasNotes(type)
    }

    private var suggestions: [NoteSuggestion] {
        notes?.suggestions(matching: note, type: type, categoryId: categoryId) ?? []
    }

    var body: some View {
        NavigationStack {
            pinnedContent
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
                .fullVersionGate($scanGate, reason: Words.Invoice.needsFull)
        }
        .tint(Theme.accent)
        .interactiveDismissDisabled(isDirty)
        // 用系統標準的彈出視窗，轉場不自己寫；上面那條小橫桿看得出能往下滑掉。
        .presentationDragIndicator(.visible)
        .sheet(isPresented: $showCategories) {
            NavigationStack { CategoryPickerView(kind: type, showsDone: true) }
                .tint(Theme.accent)
        }
        .onAppear(perform: settle)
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
        .onChange(of: noteFocused) { _, focused in
            // 第一次點備註欄才整理以前寫過的備註；之後每打一個字只在整理好的清單裡找。
            if focused, notes == nil { notes = NoteBook(model.transactions) }
        }
    }

    /// 由上到下：白卡（金額、備註）、打備註時的建議、分類、日期和連續記帳、數字鍵盤。
    private var content: some View {
        let bidLeft: Int? = self.bidLeft
        let materials: Int = self.materials
        let isFull: Bool = self.isFull
        return VStack(spacing: 0) {
            EntryTopCard(
                category: model.book.find(categoryId), amount: pad.value, note: $note,
                noteFocused: $noteFocused, justSaved: justSaved, onUndo: { model.undo($0) },
                bidLeft: bidLeft, materials: materials, goal: goal, isFull: isFull, isSnug: isSnug
            )
            .padding(.horizontal, Gap.screenMargin)
            .padding(.top, Gap.item)
            if showsSuggestions {
                NoteSuggestionBar(items: suggestions, onPick: pick)
                    .padding(.top, Gap.item)
                    .transition(.opacity)
            }
            CategoryHeader {
                noteFocused = false
                showCategories = true
            }
            if isLarge {
                categoryArea
            } else if MuseumLayer.isOn {
                // 水族館開著：照材料分五區，在卡片裡上下捲。多的高度給這張卡，數字鍵盤照樣在最下面。
                MaterialCategoryGrid(
                    categories: choices, selection: $categoryId, resetKey: "\(savedCount)-\(type)",
                    showsMaterials: materials > 0, isShort: isShort
                )
                .padding(.horizontal, Gap.screenMargin)
                // 系統鍵盤蓋著一部分格子，一捲格子就收鍵盤。
                .scrollDismissesKeyboard(.immediately)
            } else {
                // 一般字級：分類一頁兩排，多的往右滑（多米 2026-12-15）。卡片高度固定，剩下的給數字鍵盤。
                CategoryPager(
                    categories: choices,
                    selection: $categoryId,
                    resetKey: "\(savedCount)-\(type)",
                    rows: isShort ? 1 : 2
                )
                .padding(.horizontal, Gap.screenMargin)
                // 系統鍵盤蓋著一部分格子，一滑格子就收鍵盤。
                .scrollDismissesKeyboard(.immediately)
                // 手機高、鍵盤已經到 60 還有多的，空在分類和日期中間，數字鍵盤留在最下面好按。
                Spacer(minLength: 0)
            }
            // 分類再多，日期都固定在數字鍵盤上面看得到。大字時位置不夠，日期跟著分類一起捲。
            if !isLarge {
                details
                    .padding(.horizontal, Gap.screenMargin)
                    .padding(.top, Gap.item)
            }
            Keypad(pad: $pad, canSave: canSave, onSave: save)
                .padding(.horizontal, Gap.screenMargin)
                .padding(.vertical, isSnug && (bidLeft != nil || materials > 0 || isFull) ? Gap.item : Gap.group)
                // 先分給數字鍵盤（最高一鍵 60），剩下的才給中間的空白。
                .layoutPriority(1)
        }
        .animation(reduceMotion ? nil : Motion.change, value: showsSuggestions)
        .animation(reduceMotion ? nil : Motion.change, value: bidLeft != nil)
        .animation(reduceMotion ? nil : Motion.change, value: materials > 0)
        .animation(reduceMotion ? nil : Motion.change, value: isFull)
    }

    /// 選得到的分類，照常用分類排的順序。
    private var choices: [TxCategory] { model.book.choices(type, keeping: original?.categoryId) }

    /// 系統鍵盤不推版面，直接蓋住下半部（數字鍵盤、日期、一部分分類格）；備註欄在最上面，蓋不到。
    /// 以前打備註要先把數字鍵盤收掉、把日期備註推到鍵盤上面，一點一收版面一直跳（多米 2026-12-15）。
    ///
    /// 不用 .ignoresSafeArea(.keyboard)：iOS 26 的彈出視窗裡，它讓內容往上長了 37 點、整塊滑到導覽列底下
    /// （CI 49405377166 的錄影：分類卡下緣不動、上緣往上跑）。
    /// 改成記住沒開鍵盤時的高度，打備註時照那個高度排、從上面對齊，多出來的往下沉到鍵盤後面。
    /// 上緣只看導覽列，跟鍵盤無關，所以一個點都不會動。
    /// 內容放在 overlay 從上緣對齊：比可用空間高時多的往下沉，不會被置中往上推
    /// （CI 49432260149：直接給固定高度，系統把超出的那段置中，金額往上跑了 151 點）。
    private var pinnedContent: some View {
        Color.clear
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                // 量的是外面的空間。打備註時鍵盤佔掉下面，這時量到的不算；還沒量過就先記著。
                if !noteFocused || layoutHeight == nil { layoutHeight = height }
            }
            .overlay(alignment: .top) {
                if isShort, original != nil, !isLarge {
                    // 又矮、又多一排收據照片：一排分類也放不下，整頁可以捲，才按得到「記下」。
                    ScrollView { content }
                        .frame(height: layoutHeight, alignment: .top)
                } else {
                    content.frame(height: layoutHeight, alignment: .top)
                }
            }
    }

    private var categoryArea: some View {
        ScrollViewReader { proxy in
            ScrollView { scrolled }
                // 平常字級：白卡固定，格子在卡片裡捲。大字：卡片跟著日期一起捲。
                .background(isLarge ? Color.clear : Theme.card)
                .clipShape(RoundedRectangle(cornerRadius: isLarge ? 0 : Theme.cardRadius, style: .continuous))
                .padding(.horizontal, isLarge ? 0 : Gap.screenMargin)
                .onAppear {
                    // 改一筆：打開就看得到選好的那一格。記新的還沒有選好的格子，不用捲。
                    guard original != nil, let id = categoryId else { return }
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
                // 系統鍵盤蓋著一部分格子，一捲格子就收鍵盤，整塊看得到。
                .scrollDismissesKeyboard(.immediately)
                // 分類超過一個畫面時閃一下捲軸，看得出下面還有。
                .scrollIndicatorsFlash(onAppear: true)
                .scrollIndicatorsFlash(trigger: type)
        }
    }

    @ViewBuilder
    private var scrolled: some View {
        if isLarge {
            VStack(spacing: Gap.section) {
                categoryGrid
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
                // 字放到很大時位置不夠，日期跟著一起捲。備註在最上面的白卡，不在這裡。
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
                // 收鍵盤要有自己的按鈕：有些輸入法很高，也沒有鍵盤上面那一條工具列。
                Button(Words.done) { noteFocused = false }
            } else if original != nil {
                Button(Words.Entry.delete, role: .destructive) { confirmDelete = true }
                    .tint(Theme.destructive)
                    .accessibilityIdentifier("entryDelete")
            } else if model.travel(of: ledgerId ?? model.currentLedgerId) == nil {
                // 可有可無的捷徑：放在頂部列右邊的小圖示，不跟「記下」搶。
                // 旅行帳本不放：台灣發票是台幣，在外幣帳本裡掃會把數字記錯。
                Button { scanGate.run { scan() } } label: {
                    Image(systemName: "qrcode.viewfinder")
                        .frame(minWidth: Metric.touch, minHeight: Metric.touch)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(Words.Invoice.scan)
                .accessibilityIdentifier("scanInvoice")
            }
        }
    }

    /// 字放到無障礙大小時的分類格：上下捲、日期跟著一起捲。一般字級用 MaterialCategoryGrid 或 CategoryPager。
    @ViewBuilder
    private var categoryGrid: some View {
        if MuseumLayer.isOn {
            MaterialCategorySections(categories: choices, selection: $categoryId, showsMaterials: materials > 0)
        } else {
            plainGrid
        }
    }

    private var plainGrid: some View {
        LazyVGrid(columns: columns, spacing: Theme.Part.cellRowGap) {
            ForEach(choices) { category in
                CategoryCell(
                    category: category, isSelected: category.id == categoryId,
                    // 水族館開著時，選中的分類亮出對應那一缸的顏色，跟 CategoryPager 一樣。
                    isLit: category.id == categoryId && model.lightsTank(category)
                ) {
                    if categoryId != category.id { Haptics.selected() }
                    categoryId = category.id
                }
                .accessibilityAddTraits(category.id == categoryId ? .isSelected : [])
                .accessibilityIdentifier("category_\(category.name)")
                .accessibilityLabel(category.name)
            }
        }
        .padding(Gap.group)
    }

    /// 數字鍵盤上面那一列：左邊日期，右邊連續記帳。改一筆沒有連續記帳，下面多一排收據照片。
    private var details: some View {
        VStack(spacing: Gap.group) {
            // 字放大到一排放不下時，改成上下兩排。
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Gap.group) {
                    datePicker
                    Spacer(minLength: 0)
                    continuousToggle
                }
                // 改一筆沒有右邊那顆，高度也不變，日期才不會跳。
                .frame(minHeight: Metric.touch)
                VStack(alignment: .leading, spacing: Gap.group) {
                    datePicker
                    continuousToggle
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            // 收據照片記完再補，所以只在改一筆出現。
            if let original {
                ReceiptStrip(txnId: original.id)
            }
        }
    }

    private var datePicker: some View {
        DatePicker(Words.Entry.date, selection: $date, in: ...latestDate, displayedComponents: .date)
            .labelsHidden()
            .environment(\.locale, Locale(identifier: "zh_TW"))
            .environment(\.timeZone, model.days.timeZone)
            .accessibilityIdentifier("entryDate")
    }

    @ViewBuilder
    private var continuousToggle: some View {
        if original == nil {
            ContinuousToggle(isOn: $continuous)
        }
    }
}

// MARK: - 每週喊價、水族館材料那一行

extension EntrySheet {
    /// 記下這一筆會拿到幾份水族館材料。改一筆、今天拿滿了、水族館關著都是 0，那一行不出現。
    private var materials: Int {
        guard original == nil else { return 0 }
        return savedMaterials ?? model.nextMuseumGain
    }

    /// 記下這一筆之後，離下一個目標還差多少。跟這一類拿的材料無關是 nil。
    private var goal: MuseumEntryGoal? {
        if savedMaterials != nil { return savedGoal }
        return model.museumEntryGoal(after: materials, category: model.book.find(categoryId))
    }

    /// 今天的材料拿滿了，這一筆拿不到。
    private var isFull: Bool { original == nil && materials == 0 && model.isMuseumEntryFull }

    /// 記下這一筆之後，喊價的那一組這週還剩多少。跟喊價無關就是 nil。
    private var bidLeft: Int? {
        model.bidLeft(
            adding: pad.value, to: categoryId, on: model.days.day(of: date), ledger: ledgerId, editing: original
        )
    }

    /// 矮到兩排分類加數字鍵盤放不下。還沒量到高度時先當作放得下。
    private var isShort: Bool {
        guard let layoutHeight else { return false }
        return layoutHeight < Theme.Part.entryShort
    }

    /// 高度不夠多放一行。改一筆多一排收據照片，一律算不夠；字放大一號以上也是。
    private var isSnug: Bool {
        original != nil || typeSize > .large || (layoutHeight ?? 0) < Theme.Part.entrySnug
    }
}

// MARK: - 動作

extension EntrySheet {
    /// 出現後跟 model 對一次。init 拿不到 model，有兩件事是先猜的：
    /// 改一筆的分類先照紀錄上的放（那個分類已經選不到的話，這裡改成還沒選）；
    /// 日期用手機現在的時區算（跟 model 的不一樣的話，這裡照 model 的）。
    /// 絕大多數時候兩邊一樣，這裡什麼都不改，畫面不用重畫。
    private func settle() {
        guard !settled else { return }
        settled = true
        ledgerId = model.currentLedgerId
        let start = original.map { EntryForm(editing: $0, book: model.book) }
            ?? EntryForm(day: opened.occurredOn, today: model.today)
        if start != opened {
            opened = start
            categoryId = start.categoryId
        }
        if model.days.day(of: date) != start.occurredOn {
            date = model.days.date(of: start.occurredOn) ?? latestDate
        }
    }

    /// 點了一句以前寫過的備註：填進備註。還沒選分類的話，順便選成那句上次記的分類
    /// （那個分類現在要選得到才選）；已經選了就不動。金額不動。點完收鍵盤，數字鍵盤本來就在原位。
    private func pick(_ suggestion: NoteSuggestion) {
        note = suggestion.note
        if categoryId == nil {
            categoryId = model.book.selection(suggestion.categoryId, kind: type, keeping: original?.categoryId)
        }
        Haptics.selected()
        noteFocused = false
    }

    private func save() {
        guard let fields = form.fields else { return }
        // 先算目標：savedMaterials 一有值，goal 就改讀存下來的。
        savedGoal = goal
        savedMaterials = materials
        let done = original.map { model.update($0, with: fields) } ?? model.add(fields, to: ledgerId)
        guard done else {
            savedMaterials = nil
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
        savedMaterials = nil
        savedToast = model.toast?.id
        invoice = nil
        noteFocused = false
        pad = AmountPad()
        categoryId = next.categoryId
        note = next.note
        isOneOff = next.isOneOff
        // 清好的樣子當成新的起點：還沒動就可以往下滑掉。
        opened = next
        // 剛記的那句備註下一筆就要選得到：丟掉整理好的，下次點備註欄重新整理。
        notes = nil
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
