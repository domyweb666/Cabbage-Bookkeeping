import FinanceCore
import SwiftUI
import UIKit

// 記帳小魚看得到的地方（多米 2026-12-22）：
// 1. 圖鑑頁最下面那一區（SmallFishSection）：照分類的分組一段一段排，67 格。
// 2. 第一次記某個分類時跳的小卡（SmallFishMetCard；新的水族館是 SmallFishMuseumCard），由掛在最外層的 smallFishHost() 決定什麼時候出。
// 遇到哪幾種、哪幾種遇過稀有色、每一種記了幾筆由 SmallFishDex 算好，這裡只讀，不掃紀錄。
// 圖鑑的格子多寫那一類記過幾筆；遇過稀有色的那一格換成稀有色的圖，右上角多一個小記號。

extension Theme.Part {
    /// 圖鑑格子裡的記帳小魚：16×16 的圖放大 3 倍。
    static let smallFishCell: CGFloat = 48
    /// 小卡上的記帳小魚：16×16 的圖放大 6 倍。
    static let smallFishCard: CGFloat = 96
    /// 小卡升起來的高度（字放很大時改用半頁）。照內容算：上留白 20、魚 96、間隔 12、標題 28、間隔 8、小字 18、
    /// 下留白 12，按鈕那一條 12＋52＋12，共 270；多的一點點上下平分。
    static let smallFishCardHeight: CGFloat = 288
    /// 圖鑑格子右上角稀有色的小記號。
    static let smallFishRareMark: CGFloat = 16
    /// 圖鑑那一區一排幾格；字放很大時幾格。
    static let smallFishColumns: Int = 4
    static let smallFishColumnsLarge: Int = 2
    /// 格子裡「記過 18 筆」那一行放不下時，字最多縮到原本的幾成。
    static let smallFishNoteShrink: CGFloat = 0.7
}

/// 一條記帳小魚的側面圖，放大時保持一顆一顆的，不抹平。
/// 還沒遇到的把同一張圖整張壓成一個顏色（剪影）。圖不給讀螢幕念，外面那一層會念。
struct SmallFishArt: View {
    let number: Int
    var size: CGFloat = Theme.Part.smallFishCell
    var isSilhouette: Bool = false
    /// 用稀有色那張圖（Fish-Small-編號-Rare）。Assets 裡還沒有那張就用一般的。
    var isRare: Bool = false

    /// 這一格要用哪張圖。
    private var name: String {
        let plain: String = SmallFishCatalog.art(number: number)
        guard isRare, !isSilhouette else { return plain }
        let rare: String = plain + SmallFishRules.rareSuffix
        return UIImage(named: rare) != nil ? rare : plain
    }

    var body: some View {
        Group {
            if isSilhouette {
                Image(name)
                    .renderingMode(.template)
                    .interpolation(.none)
                    .resizable()
                    .foregroundStyle(Theme.disabled)
            } else {
                Image(name)
                    .interpolation(.none)
                    .resizable()
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// 圖鑑頁的「記帳小魚」那一區：標題、遇到幾種，下面照分組一張卡一組。
/// 遇到的是全彩圖、魚名、分類名；還沒遇到的是剪影、「？」、「記一筆〇〇」。
struct SmallFishSection: View {
    @Environment(LedgerModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize

    private var dex: SmallFishDex { .shared }

    private var columns: [GridItem] {
        let count: Int = typeSize.isAccessibilitySize
            ? Theme.Part.smallFishColumnsLarge : Theme.Part.smallFishColumns
        return Array(repeating: GridItem(.flexible(), spacing: Gap.item, alignment: .top), count: count)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Gap.group) {
            header
            ForEach(SmallFishCatalog.groups) { group in
                section(group)
            }
        }
        // 從別的入口直接進圖鑑時也算過一次（主畫面出來時通常已經算好，這裡再對一次）。
        .onAppear { dex.start(model) }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            HStack(alignment: .firstTextBaseline, spacing: Gap.item) {
                Text(Words.SmallFish.title)
                    .font(Typo.title3.font)
                    .foregroundStyle(Theme.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("smallFishSection")
                Spacer(minLength: Gap.item)
                VStack(alignment: .trailing, spacing: Gap.tight) {
                    Text(Words.SmallFish.score(dex.metCount))
                        .accessibilityIdentifier("smallFishScore")
                    Text(Words.SmallFish.rareScore(dex.rareCount))
                        .accessibilityIdentifier("smallFishRareScore")
                }
                .font(Typo.footnote.font.monospacedDigit())
                .foregroundStyle(Theme.secondaryText)
            }
            Text(Words.SmallFish.hint)
                .font(Typo.footnote.font)
                .foregroundStyle(Theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// 一組：組名、這一組遇到幾種，下面一張卡放格子。
    private func section(_ group: SmallFishCatalog.Group) -> some View {
        let metCount: Int = group.items.filter { isMet($0) }.count
        return VStack(alignment: .leading, spacing: Gap.item) {
            HStack(alignment: .firstTextBaseline, spacing: Gap.item) {
                Text(group.name)
                    .font(Typo.subheadline.font)
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: Gap.item)
                Text(Words.SmallFish.groupScore(metCount, of: group.items.count))
                    .font(Typo.footnote.font.monospacedDigit())
                    .foregroundStyle(Theme.secondaryText)
            }
            LazyVGrid(columns: columns, spacing: Gap.cardPad) {
                ForEach(group.items) { category in
                    cell(category)
                }
            }
            .frame(maxWidth: .infinity)
            .card()
        }
    }

    private func isMet(_ category: TxCategory) -> Bool {
        guard let number = category.number else { return false }
        return dex.hasMet(number)
    }

    /// 一格：魚、魚名（還沒遇到是「？」）、一行小字（分類名，還沒遇到是「記一筆〇〇」）。
    /// 遇到的再多一行：那一類記過幾筆。遇過稀有色的換成稀有色的圖，右上角一個小記號。
    @ViewBuilder
    private func cell(_ category: TxCategory) -> some View {
        if let number = category.number {
            let met: Bool = dex.hasMet(number)
            let hasRare: Bool = met && dex.hasMetRare(number)
            let count: Int = dex.count(number)
            // 分類名用使用者改過的；找不到就用原本的。
            let categoryName: String = model.book.find(category.id)?.name ?? category.name
            let fishName: String = Words.SmallFish.name(number: number) ?? categoryName
            let spoken: String = met
                ? Words.SmallFish.spokenMet(fishName, category: categoryName, count: count, hasRare: hasRare)
                : Words.SmallFish.spokenUnmet(category: categoryName)
            VStack(spacing: Gap.tight) {
                SmallFishArt(number: number, isSilhouette: !met, isRare: hasRare)
                    .overlay(alignment: .topTrailing) {
                        if hasRare { SmallFishRareMark() }
                    }
                Text(met ? fishName : Words.SmallFish.unknown)
                    .font(Typo.footnote.font)
                    .foregroundStyle(met ? Theme.primaryText : Theme.secondaryText)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Text(met ? categoryName : Words.SmallFish.howTo(categoryName))
                    .font(Typo.caption.font)
                    .foregroundStyle(Theme.secondaryText)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                if met {
                    // 一排四格，一格只有七十幾點寬：放不下時字縮一點，不折成兩行。
                    Text(Words.SmallFish.countLine(count))
                        .font(Typo.caption.font.monospacedDigit())
                        .foregroundStyle(Theme.accentStrong)
                        .lineLimit(1)
                        .minimumScaleFactor(Theme.Part.smallFishNoteShrink)
                }
            }
            .frame(maxWidth: .infinity, minHeight: Metric.touch, alignment: .top)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spoken)
            .accessibilityIdentifier("smallFish_\(number)")
        }
    }
}

/// 稀有色的小標：資訊卡的魚名旁邊、小卡的魚下面。
struct SmallFishRareBadge: View {
    var body: some View {
        Text(Words.SmallFish.rareTag)
            .font(Typo.caption.font)
            .foregroundStyle(Theme.onAccentSoft)
            .padding(.horizontal, Gap.item)
            .padding(.vertical, Gap.tight)
            .background(Theme.accentSoft, in: Capsule())
            .fixedSize()
    }
}

/// 圖鑑格子右上角稀有色的小記號：一顆小圓，裡面一個閃亮的符號。格子自己會念「遇過稀有色」，這裡不給讀螢幕念。
private struct SmallFishRareMark: View {
    var body: some View {
        Image(systemName: "sparkles")
            .font(Typo.caption.font)
            .imageScale(.small)
            .foregroundStyle(Theme.onAccentSoft)
            .frame(width: Theme.Part.smallFishRareMark, height: Theme.Part.smallFishRareMark)
            .background(Theme.accentSoft, in: Circle())
            .accessibilityHidden(true)
    }
}

/// 第一次記某個分類時跳的小卡：魚放大、「遇到〇〇」、一行小字「第一次記〇〇」、一顆「好」。
/// 第一次遇到某一種的稀有色也是這張（isRare）：魚換成稀有色的圖，標題「遇到稀有色的〇〇」，小字寫大約幾條有一條。
/// 用系統的視窗、只升到一小段高：往下拉或點外面也收得掉，讀螢幕和大字系統都會處理。
/// 高度照內容剛好；多出來的一點上下平分（字和「好」中間不會空一大段）。字放大到放不下時改成可以捲。
struct SmallFishMetCard: View {
    /// 分類編號。
    let number: Int
    /// 是不是第一次遇到稀有色的那一張。
    var isRare: Bool = false

    @Environment(LedgerModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    private var fishName: String {
        Words.SmallFish.name(number: number) ?? Words.SmallFish.title
    }

    private var categoryName: String {
        guard let category = SmallFishCatalog.category(number: number) else { return "" }
        return model.book.find(category.id)?.name ?? category.name
    }

    /// 字放很大時小卡的高度不夠，改成半頁、可以拉到全頁。
    private var detents: Set<PresentationDetent> {
        if typeSize.isAccessibilitySize { return [.medium, .large] }
        return [.height(Theme.Part.smallFishCardHeight)]
    }

    /// 魚、標題、小字。魚和標題隔 12，標題和小字隔 8；上面留 20（拉桿在這一段），下面留 12 接按鈕那一條。
    private var words: some View {
        VStack(spacing: Gap.group) {
            SmallFishArt(number: number, size: Theme.Part.smallFishCard, isRare: isRare)
            VStack(spacing: Gap.item) {
                Text(isRare ? Words.SmallFish.rareMetTitle(fishName) : Words.SmallFish.metTitle(fishName))
                    .font(Typo.title2.font)
                    .foregroundStyle(Theme.primaryText)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("smallFishMetTitle")
                Text(isRare ? Words.SmallFish.rareNote(categoryName) : Words.SmallFish.firstTime(categoryName))
                    .font(Typo.footnote.font)
                    .foregroundStyle(Theme.secondaryText)
                    .accessibilityIdentifier("smallFishMetNote")
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, Gap.screenMargin)
        .padding(.top, Gap.screenMargin)
        .padding(.bottom, Gap.group)
    }

    var body: some View {
        // 放得下就上下置中；放不下（字放大）才改成可以捲。
        ViewThatFits(in: .vertical) {
            words
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            ScrollView {
                words
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(Theme.background.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button {
                dismiss()
            } label: {
                ReconcileButtonLabel(title: Words.ok)
            }
            .buttonStyle(.press)
            .accessibilityIdentifier("smallFishMetOK")
            .padding(.horizontal, Gap.screenMargin)
            .padding(.vertical, Gap.group)
            .background(Theme.background)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("smallFishMetCard")
        .presentationDetents(detents)
        .presentationDragIndicator(.visible)
    }
}

/// 小卡要給哪一種看（.sheet(item:) 要一個有編號的東西）。
private struct SmallFishMeet: Identifiable, Hashable {
    let number: Int
    /// 是不是第一次遇到稀有色。
    let isRare: Bool

    var id: String { "\(number)-\(isRare)" }
}

extension View {
    /// 掛在最外層（跟 achievementsHost 同一層）：主畫面出來時算一次遇到哪幾種記帳小魚、紀錄變了再算，
    /// 第一次記某個分類就等視窗都收了，升起一張小卡。要包在 .environment(model) 裡面。
    func smallFishHost() -> some View {
        SmallFishHost(content: self)
    }
}

/// 多久看一次視窗收了沒（十億分之一秒）。不是動畫，所以不放 Motion。
/// 放在外面：泛型的型別裡不能有 static let。
private let smallFishPollNanoseconds: UInt64 = 400_000_000

/// 小卡什麼時候出來。排隊的方法跟成就橫幅同一套：
/// - 有視窗開著（記一筆、對帳、預算、新功能頁、確認框）就等它收了才出，不疊在別人上面。
///   連續記帳時視窗一直開著，就等到回主畫面才出。
/// - 成就橫幅正要出來、或還掛在上面，就等它收了才出。剛拿到的材料還在飛，也等它飛完。
/// - 小卡自己是系統的視窗：它開著的時候，自動彈的記一筆、成就橫幅、新功能頁看到有視窗開著，自己會等或不開。
private struct SmallFishHost<Content: View>: View {
    let content: Content

    @Environment(LedgerModel.self) private var model

    @State private var shown: SmallFishMeet?
    /// 成就橫幅最後一次滑下來的時間。還掛著的那幾秒小卡先不出。
    @State private var bannerShownAt: Date?

    private var dex: SmallFishDex { .shared }

    var body: some View {
        content
            // 剛拿到的材料飛進資源列（ResourceBar.swift）。
            .overlay { MuseumDropLayer() }
            .onAppear {
                dex.start(model)
            }
            // 有新的要跳（pendingSerial 變了）才重新跑；正在等的那一次會被取消，換新的接手。
            .task(id: dex.pendingSerial) {
                await showPending()
            }
            // 橫幅把等著的成就拿走的那一刻，就是它滑下來的時候。
            .onChange(of: AchievementCenter.shared.pending.isEmpty) { _, isEmpty in
                if isEmpty { bannerShownAt = Date() }
            }
            .sheet(item: $shown) { meet in
                card(meet)
            }
    }

    /// 新的水族館一張（買得到了），舊的一張。
    @ViewBuilder
    private func card(_ meet: SmallFishMeet) -> some View {
        if MuseumLayer.isOn, let category = SmallFishCatalog.category(number: meet.number),
           let fish = MuseumFish.littleID(of: category) {
            // 小卡是掛在最外層的視窗，分類名先在這裡查好再給。
            SmallFishMuseumCard(fish: fish, category: model.book.find(category.id)?.name ?? category.name)
        } else {
            SmallFishMetCard(number: meet.number, isRare: meet.isRare)
        }
    }

    private func showPending() async {
        // 畫面測試沒帶 -smallFishCard 就丟掉：留著的話，存錢送魚那張小卡會一直等它。
        guard AppConfig.current.smallFishCard else {
            _ = dex.takePending()
            return
        }
        guard dex.pending != nil else { return }
        // 先等一下再看：按「記下」的那一刻視窗才正要收，等它收完。
        repeat {
            try? await Task.sleep(nanoseconds: smallFishPollNanoseconds)
            if Task.isCancelled { return }
        } while Self.hasPresentedScreen || bannerIsBusy || MuseumDrop.shared.isBusy
        // 等的時候水族館被關掉了就不跳（圖鑑照樣記著）。
        guard let news = dex.takePending(), GameLayer.isOn else { return }
        shown = SmallFishMeet(number: news.number, isRare: news.isRare)
    }

    /// 成就橫幅正要出來，或還掛在上面（停留的時間跟底部提示條一樣）。
    private var bannerIsBusy: Bool {
        if !AchievementCenter.shared.pending.isEmpty { return true }
        guard let at = bannerShownAt else { return false }
        return Date().timeIntervalSince(at) < Double(AppConfig.current.toastSeconds)
    }

    /// 現在有沒有彈出來的畫面（跟 RootView 開記一筆前、成就橫幅出來前看的是同一件事）。
    private static var hasPresentedScreen: Bool {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .contains { $0.rootViewController?.presentedViewController != nil }
    }
}
