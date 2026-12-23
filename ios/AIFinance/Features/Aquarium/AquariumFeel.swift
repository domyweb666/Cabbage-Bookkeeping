import FinanceCore
import SwiftUI

// 手感表「遊戲層開著」那一欄的零件（docs/handoff/gamified-changes.md「手感」一節，多米 2026-12-20）。
// - 分類糖果鍵：選中的分類亮出那一缸的顏色（StripGlow）。
// - 掉進今天：改成一條魚游進主畫面小魚缸裡對應的那一缸（SwimIn）。
// - 溫和的水位線：改成那一缸變擠、輕晃一下（StripTank 裡的 Slosh），總額卡的線只換顏色。
// - 揉掉紙條：紙條照揉，缸裡一條魚游走（SwimAway）。
// 都只是過場，不擋點擊、不加震動；減少動態時直接是結果。水族館關著時這裡的東西一個都不會用到。

extension Motion {
    /// 剛記下的那條魚從缸底下面多遠的地方游上來。時間點用 drop（已經等記一筆的視窗收掉）。
    static let swimRise: CGFloat = 40
    /// 刪掉的那條魚往旁邊游多遠淡掉。時間用 crumple，跟紙條揉掉一樣長。
    static let swimAway: CGFloat = 28
    /// 變擠那一下，小缸最多斜幾度。缸比總額卡那條線窄很多，同樣的度數看不出來，所以大一點。
    static let swimRockDegrees: Double = 4
}

extension Theme.Part {
    /// 選中的分類亮起來的底，比分類格上下各多出這麼多。
    static let stripGlowOut: CGFloat = 6
    static let stripGlowLine: CGFloat = 2
}

// MARK: - 哪一筆住哪一缸

extension LedgerModel {
    /// 主畫面要畫的缸：這個月有訂預算的，最多四缸。
    /// 水族館關著、換成經營水族館了、一缸預算都沒訂，就是空的，那一條整個不出現，手感也照關掉的樣子。
    func stripTanks(on aquariumOn: Bool) -> [TankStatus] {
        guard GameLayer.shows(aquariumOn), !MuseumLayer.isOn, !loadFailed else { return [] }
        return Tanks.daily(report: report(month: today)).filter { $0.hasBudget }
    }

    /// 這一筆的魚住哪一缸。收入、別的月份的、那一類沒有缸，都是 nil。
    /// 只訂了整個月的預算時只有「這個月」那一缸，支出都住那裡。
    func stripTank(of item: Txn, in tanks: [TankStatus]) -> TankStatus? {
        guard !tanks.isEmpty, item.type == .expense, item.occurredOn.hasPrefix(String(today.prefix(7))) else { return nil }
        let itemCategory = category(of: item)
        return tanks.first { $0.category == nil || $0.category?.id == itemCategory.id }
    }

    /// 剛記下、要游進缸裡的那一筆。時間跟「掉進今天」一樣只算剛記下的那幾秒。
    var stripNewcomer: Txn? {
        guard let row = toast?.addedRow, Date().timeIntervalSince(row.createdAt) < Motion.dropWindow else { return nil }
        return row
    }

    /// 剛剛記下或改過的那一筆住哪一缸。剛超出預算時看它：有缸就晃那一缸，沒有就照舊晃總額卡的線。
    /// 不是因為記一筆才超出的（改預算），這裡是 nil。
    func stripTouched(in tanks: [TankStatus]) -> TankStatus? {
        guard !tanks.isEmpty else { return nil }
        let now = Date()
        let recent = transactions.filter {
            $0.deletedAt == nil && now.timeIntervalSince($0.stripTouchedAt) < Motion.dropWindow
        }
        guard let last = recent.max(by: { $0.stripTouchedAt < $1.stripTouchedAt }) else { return nil }
        return stripTank(of: last, in: tanks)
    }

    /// 記一筆的分類格：這一類有沒有自己的缸，有的話選中時亮出缸的顏色。
    func lightsTank(_ category: TxCategory) -> Bool {
        guard GameLayer.isOn, category.kind == .expense else { return false }
        return stripTanks(on: true).contains { $0.category?.id == category.id }
    }
}

extension Toast {
    /// 這則提示是「剛記下一筆」的話，那一筆的內容。
    var addedRow: Txn? {
        if case .added(let row) = undo { return row }
        return nil
    }
}

private extension Txn {
    /// 最後一次動到數字是什麼時候。
    var stripTouchedAt: Date { revisions.last?.replacedAt ?? createdAt }
}

// MARK: - 分類糖果鍵

/// 選中的分類亮起來的底：那一缸的淡色，外面一圈那一缸的顏色。
/// 比格子上下各多出一點，不佔位置，旁邊的格子不會動。
struct StripGlow: View {
    let tint: CategoryTint

    var body: some View {
        RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
            .fill(Theme.tintSoft(tint))
            .overlay {
                RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                    .strokeBorder(Theme.tint(tint), lineWidth: Theme.Part.stripGlowLine)
            }
            .padding(.vertical, -Theme.Part.stripGlowOut)
            .accessibilityHidden(true)
    }
}

// MARK: - 魚游進來、游走

/// 剛記下的那條魚：從缸底下面游上來，停在自己的位置。寫法跟「掉進今天」（Landing）一樣。
struct SwimIn: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var arrived = false

    func body(content: Content) -> some View {
        let waiting = !arrived && !reduceMotion
        content
            .offset(y: waiting ? Motion.swimRise : 0)
            .opacity(waiting ? 0 : 1)
            .onAppear {
                guard !arrived else { return }
                withAnimation(Motion.drop) { arrived = true }
            }
    }
}

/// 刪掉的那條魚：往旁邊游開、淡掉。跟紙條揉掉同一段時間，之後清單會把它拿掉。
struct SwimAway: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var gone = false

    func body(content: Content) -> some View {
        let hidden = gone || reduceMotion
        content
            .offset(x: hidden ? Motion.swimAway : 0)
            .opacity(hidden ? 0 : 1)
            .onAppear {
                guard !gone else { return }
                withAnimation(Motion.crumple) { gone = true }
            }
    }
}
