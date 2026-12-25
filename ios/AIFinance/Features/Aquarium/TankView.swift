import FinanceCore
import SwiftUI

/// 一個魚缸（白菜水族館第二段，多米 2026-12-20）：水是還剩下的錢，花多少就少多少（多米 2026-12-22 翻過來的），
/// 這個月每記一筆一條小魚（分類的顏色），住下來的魚畫大一點，買了的造景放在缸底。
/// 自己不定高，外面要給 `.frame(height:)`。位置全部照固定表，不用亂數，同一份資料每次長得一樣。
/// residents、decor 給「分到這一缸的」（魚用 AquariumShare 分，造景看 LedgerModel.decor(in:tanks:)）。
/// animated：魚要不要慢慢左右游。減少動態時一律不游。
/// entries、touch、onFish 只有缸內頁會給（點魚）：entries 是每條記帳小魚對到的那一筆帳，第 i 條就是第 i 筆；
/// onFish 有給，魚才點得到，點了會轉一圈；touch 是一條魚點得到的範圍多大（缸被放大時外面要先除掉倍數）。
/// 記帳小魚照金額畫大小、偶爾是稀有色（SmallFishGrowth.swift）：花得多的那一筆畫大一點，游的範圍跟著縮，不會游出缸外。
struct TankView: View {
    let status: TankStatus
    let residents: [Fish]
    let decor: [Decor]
    let animated: Bool
    let entries: [Txn]
    let touch: CGFloat
    let onFish: ((TankFishTap) -> Void)?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(LedgerModel.self) private var model

    init(
        status: TankStatus, residents: [Fish], decor: [Decor], animated: Bool,
        entries: [Txn] = [], touch: CGFloat = Metric.touch, onFish: ((TankFishTap) -> Void)? = nil
    ) {
        self.status = status
        self.residents = residents
        self.decor = decor
        self.animated = animated
        self.entries = entries
        self.touch = touch
        self.onFish = onFish
    }

    /// 畫面測試（資料放記憶體）時也不游：停不下來的動畫會讓測試一直等畫面靜止。
    private var swims: Bool { animated && !reduceMotion && !AppConfig.current.inMemory }

    /// 水有多高：剩下的錢佔預算的比例。缸裡有小魚時至少留一灘，花超過了魚也在水裡。
    /// scale 是缸被放大幾倍（缸內頁）。
    static func waterHeight(_ status: TankStatus, in height: CGFloat, scale: CGFloat = 1) -> CGFloat {
        guard status.hasBudget else { return 0 }
        let least: CGFloat = status.fishCount > 0 ? Theme.Part.tankEbb * scale : 0
        return min(height, max(height * CGFloat(status.waterPercent) / 100, least))
    }

    private var tint: Color { Theme.tint(status.category?.tint ?? .other) }

    /// 記帳小魚最大畫到幾倍：缸內頁（魚點得到）照實畫，其他地方的缸小，壓在 1.5 倍。
    private var scaleCap: CGFloat {
        onFish == nil ? SmallFishRules.mapScaleCap : SmallFishRules.Size.huge.scale
    }

    /// 缸裡每一條記帳小魚是哪一種、多大。空的就用共用的小魚。
    /// 缸內頁有給每條魚對到的帳，就照那一筆挑，點到的魚和帳才對得上。
    /// 地圖上也照那幾筆帳排（跟缸內頁同一個順序），哪一條大、哪一條是稀有色兩邊才一樣。
    private var school: [TankSmallFish] {
        let rows: [Txn] = entries.isEmpty ? model.tankEntries(of: status) : entries
        return rows.map { (row: Txn) -> TankSmallFish in smallFish(row) }
    }

    /// 一筆帳的那一條魚：哪一張轉身圖（稀有色有圖才換，沒有就用一般的）、照那一筆的金額畫多大。
    private func smallFish(_ row: Txn) -> TankSmallFish {
        var sheet: String? = AquariumArtMode.species(of: model.category(of: row))
        if SmallFishRules.isRare(row), let plain = sheet, let rare = AquariumArtMode.rareSheet(of: plain) {
            sheet = rare
        }
        // 旅行帳本先換成台幣再比，不然 5,000 日圓會畫成特大的。
        let scale: CGFloat = min(SmallFishRules.size(amount: model.twdValue(of: row)).scale, scaleCap)
        return TankSmallFish(sheet: sheet, scale: scale)
    }

    /// 每條點得到的記帳小魚給讀螢幕（和畫面測試）念的那一句。
    private var entryLabels: [String] {
        entries.map { (row: Txn) -> String in model.fishSpoken(row) }
    }

    var body: some View {
        let fish: [TankSmallFish] = school
        return GeometryReader { geo in
            ZStack {
                Theme.tankAir
                TankWater(height: Self.waterHeight(status, in: geo.size.height))
                    .animation(reduceMotion ? nil : Motion.change, value: status.waterPercent)
                // 只有缸內頁有佈景，畫在魚後面。
                if onFish != nil {
                    TankInsideScenery(
                        layer: .props, size: geo.size,
                        waterHeight: Self.waterHeight(status, in: geo.size.height),
                        hasWaterLine: status.hasBudget, zoom: Theme.Part.mapInsideZoom
                    )
                }
                TankFloor(decor: decor, size: geo.size)
                TankSwimmers(
                    count: status.fishCount, tint: tint, school: fish,
                    residents: residents, size: geo.size,
                    depth: swimDepth(in: geo.size.height), swims: swims,
                    labels: entryLabels, touch: touch, onFish: onFish
                )
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .clipShape(RoundedRectangle(cornerRadius: Theme.badgeRadius, style: .continuous))
        .modifier(TankSpeech(status: status, isOpen: onFish != nil))
    }

    /// 魚待的地方從缸底往上多高：有水就在水裡；水太淺時至少留一段；沒訂預算（沒有水位）就整缸都能待。
    /// 只有小魚時留矮一點，貼著缸底，不會浮在水面上面一大截。
    private func swimDepth(in height: CGFloat) -> CGFloat {
        guard status.hasBudget else { return height }
        let least = residents.isEmpty ? Theme.Part.tankSwimShallow : Theme.Part.tankSwimMin
        return min(height, max(Self.waterHeight(status, in: height), least))
    }
}

/// 缸裡的水，上緣一條水面的線。沒訂預算時整個不畫。
private struct TankWater: View {
    let height: CGFloat

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            Theme.tankWater
                .overlay(alignment: .top) {
                    Theme.tankSurface
                        .frame(height: Theme.Part.tankSurfaceLine)
                }
                .frame(height: height)
        }
        .opacity(height > 0 ? 1 : 0)
    }
}

/// 缸底的造景，從左到右平均排開。
private struct TankFloor: View {
    let decor: [Decor]
    let size: CGSize

    var body: some View {
        ZStack {
            ForEach(decor.indices, id: \.self) { index in
                DecorArt(decor: decor[index], size: Theme.Part.tankDecor)
                    .position(x: x(of: index), y: size.height - Theme.Part.tankDecor / 2)
            }
        }
    }

    private func x(of index: Int) -> CGFloat {
        (CGFloat(index) + 0.5) / CGFloat(max(1, decor.count)) * size.width
    }
}

/// 缸裡的魚：記一筆一條的小膠囊，和住下來的魚。
private struct TankSwimmers: View {
    let count: Int
    let tint: Color
    /// 每一條記帳小魚是哪一種（各分類自己的全彩轉身圖）、畫多大，不夠長就從頭輪。
    /// 沒有圖、或整個是空的，就用共用的灰階小魚，乘上分類的顏色，畫 1 倍。
    let school: [TankSmallFish]
    let residents: [Fish]
    let size: CGSize
    /// 魚待的地方從缸底往上多高。
    let depth: CGFloat
    let swims: Bool
    /// 點得到的記帳小魚各念什麼（第 i 條對第 i 句）。排在這後面的小魚沒有對到帳，點不到。
    let labels: [String]
    /// 一條魚點得到的範圍多大。
    let touch: CGFloat
    /// 點了一條魚。nil 就整缸都點不到。
    let onFish: ((TankFishTap) -> Void)?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 魚游的時候往右偏還是往左偏。一開始是 false，出現之後才變 true，開始來回。
    @State private var drifting = false
    /// 點到的那一條正在轉一圈。轉完就清掉。
    @State private var spin: TankSpin?

    /// 小魚的位置（跟魚待的那一塊的比例，最多 12 條）。順序排過：前幾條就散在整缸。
    private static let spots: [CGPoint] = [
        CGPoint(x: 0.24, y: 0.3), CGPoint(x: 0.7, y: 0.56), CGPoint(x: 0.46, y: 0.76),
        CGPoint(x: 0.84, y: 0.24), CGPoint(x: 0.14, y: 0.6), CGPoint(x: 0.52, y: 0.4),
        CGPoint(x: 0.88, y: 0.78), CGPoint(x: 0.3, y: 0.88), CGPoint(x: 0.64, y: 0.18),
        CGPoint(x: 0.32, y: 0.55), CGPoint(x: 0.68, y: 0.86), CGPoint(x: 0.44, y: 0.18),
    ]

    /// 水很淺時小魚的位置：左右平均排開、一上一下，擠在缸底也各點得到。順序一樣排過，前幾條就散在整缸。
    private static let shallowSpots: [CGPoint] = [2, 8, 5, 10, 0, 6, 11, 3, 9, 1, 7, 4].map { (slot: Int) -> CGPoint in
        CGPoint(x: 0.06 + 0.08 * CGFloat(slot), y: slot.isMultiple(of: 2) ? 0.2 : 0.8)
    }

    /// 住下來的魚的位置。12 條都在同一缸時（只有一缸）也各有各的位子。
    private static let residentSpots: [CGPoint] = [
        CGPoint(x: 0.3, y: 0.42), CGPoint(x: 0.74, y: 0.64), CGPoint(x: 0.52, y: 0.3),
        CGPoint(x: 0.14, y: 0.72), CGPoint(x: 0.88, y: 0.36), CGPoint(x: 0.44, y: 0.7),
        CGPoint(x: 0.12, y: 0.32), CGPoint(x: 0.64, y: 0.46), CGPoint(x: 0.9, y: 0.72),
        CGPoint(x: 0.28, y: 0.74), CGPoint(x: 0.7, y: 0.28), CGPoint(x: 0.58, y: 0.74),
    ]

    var body: some View {
        Group {
            if pixel, swims || spin != nil {
                // 像素魚自己照時間算位置和朝哪，一秒十格；有魚在轉圈的那一秒換快一點。
                TimelineView(.periodic(from: .now, by: spin == nil ? Motion.pixelTick : Motion.spinTick)) { context in
                    school(now: swims ? context.date.timeIntervalSinceReferenceDate : nil, clock: context.date)
                }
            } else {
                school(now: nil, clock: nil)
            }
        }
        .onAppear { drifting = swims }
        .onDisappear { drifting = false }
        .onChange(of: swims) { _, now in drifting = now }
        .task(id: spin) {
            // 轉完一圈就停，不然畫面會一直用快的那個速度重畫。
            guard spin != nil else { return }
            try? await Task.sleep(for: .seconds(Motion.spinSeconds))
            guard !Task.isCancelled else { return }
            spin = nil
        }
    }

    /// 點了一條魚：轉一圈（減少動態、沒有像素圖時不轉），再告訴外面點了哪一條。
    private func touched(_ fish: TankFishTap) {
        if pixel, !reduceMotion {
            spin = TankSpin(fish: fish, start: Date())
        }
        onFish?(fish)
    }

    /// 這一條點了要做什麼。nil 是點不到。
    private func action(isOn: Bool) -> ((TankFishTap) -> Void)? {
        guard isOn, onFish != nil else { return nil }
        return { (fish: TankFishTap) in touched(fish) }
    }

    /// 這一條這一刻朝哪一格：正在轉圈就照轉到哪，不然就是游的方向。
    private func turn(_ base: Int, of fish: TankFishTap, at clock: Date?) -> Int {
        guard let spin else { return base }
        return spin.turn(from: base, for: fish, at: clock)
    }

    /// Assets 裡有像素小魚的轉身圖就整缸用像素魚；沒有就照舊畫色塊。
    private var pixel: Bool {
        PixelSheet.frames(AquariumArtMode.smallSheet, cell: Theme.Part.pixelCellSmall) != nil
    }

    /// 整缸的魚。now 是 nil 就停在原位。clock 是現在幾點，只有轉圈用得到。
    private func school(now: TimeInterval?, clock: Date?) -> some View {
        let points = smallPoints
        return ZStack {
            ForEach(0..<max(0, count), id: \.self) { index in
                smallFish(index, at: points[index % points.count], now: now, clock: clock)
                    // 大的排後面，小的才不會被蓋住點不到。
                    .zIndex(-Double(scale(of: index)))
            }
            ForEach(residents.indices, id: \.self) { index in
                resident(index, now: now, clock: clock)
            }
        }
    }

    /// 第幾條記帳小魚畫幾倍。
    private func scale(of index: Int) -> CGFloat {
        school.isEmpty ? 1 : school[index % school.count].scale
    }

    /// 小魚排在哪。住下來的魚比較大，先排離牠們遠的位子，不會疊在一起；不夠排了才排近的（在牠們後面）。
    private var smallPoints: [CGPoint] {
        let taken: [CGPoint] = residents.indices.map { residentPoint($0) }
        let spots: [CGPoint] = depth <= Theme.Part.tankSwimMin ? Self.shallowSpots : Self.spots
        let all: [CGPoint] = spots.map { place($0, half: Theme.Part.tankFishHeight / 2) }
        let free: [CGPoint] = all.filter { !isTaken($0, by: taken) }
        let close: [CGPoint] = all.filter { isTaken($0, by: taken) }
        return free + close
    }

    private func isTaken(_ point: CGPoint, by taken: [CGPoint]) -> Bool {
        // 兩條會往不同邊游，左右多留兩邊游的距離。
        let reachX: CGFloat = (Theme.Part.tankResident + Theme.Part.tankFishWidth) / 2 + Theme.Part.tankDrift * 2
        let reachY: CGFloat = (Theme.Part.tankResident + Theme.Part.tankFishHeight) / 2
        return taken.contains { abs($0.x - point.x) < reachX && abs($0.y - point.y) < reachY }
    }

    private func residentPoint(_ index: Int) -> CGPoint {
        place(Self.residentSpots[index % Self.residentSpots.count], half: Theme.Part.tankResident / 2)
    }

    /// 記一筆一條的小魚。像素圖是灰階的，乘上分類的顏色。
    /// 花得多的畫大一點（1.5、2、2.5 倍）：位置往缸裡收、游的範圍跟著縮，魚不會游出缸外。
    @ViewBuilder
    private func smallFish(_ index: Int, at spot: CGPoint, now: TimeInterval?, clock: Date?) -> some View {
        let look: TankSmallFish? = school.isEmpty ? nil : school[index % school.count]
        let own: String? = look?.sheet
        let scale: CGFloat = self.scale(of: index)
        let sheet: String = own ?? AquariumArtMode.smallSheet
        let width: CGFloat = Theme.Part.tankFishWidth * scale
        let point: CGPoint = kept(spot, width: width, height: Theme.Part.tankFishHeight * scale)
        let touching = TankFishTouch(
            fish: .entry(index), label: index < labels.count ? labels[index] : "",
            size: max(touch, width), action: action(isOn: index < labels.count)
        )
        if pixel, let frames = PixelSheet.frames(sheet, cell: Theme.Part.pixelCellSmall) {
            let reach: CGFloat = room(at: point.x, width: width, wanted: Theme.Part.tankSmallReach)
            let pose = SwimPose(now: now, index: index, reach: reach)
            let facing: Int = turn(pose.turn, of: .entry(index), at: clock)
            PixelFrame(image: frames[pose.row][facing], size: width)
                // 各分類自己的魚已經有顏色；共用的灰階小魚才乘上分類的顏色。
                .colorMultiply(own == nil ? tint : Color.white)
                .modifier(touching)
                .offset(x: pose.x)
                .position(point)
        } else {
            Capsule()
                .fill(tint)
                .frame(width: width, height: Theme.Part.tankFishHeight * scale)
                .modifier(touching)
                .offset(x: drift(index))
                // 只管左右游那一段；position 放在外面，版面變的時候不會跟著慢慢飄過去。
                .animation(swimming(index), value: drifting)
                .position(point)
        }
    }

    /// 把一條魚的位置收進缸裡：左右留半條魚加缸的外框，上下留半條魚（魚身的高），不會被缸邊切掉。
    /// 缸比魚還小的時候放中間（左右）、貼著缸底（上下）。
    private func kept(_ spot: CGPoint, width: CGFloat, height: CGFloat) -> CGPoint {
        let side: CGFloat = width / 2 + Theme.Part.tankFishEdge
        let x: CGFloat = size.width > side * 2 ? min(max(spot.x, side), size.width - side) : size.width / 2
        let top: CGFloat = size.height - depth + height / 2
        let bottom: CGFloat = size.height - height / 2
        let y: CGFloat = top < bottom ? min(max(spot.y, top), bottom) : bottom
        return CGPoint(x: x, y: y)
    }

    /// 這一條魚往兩邊最多能游多遠：照原本要游的距離，但不超過牠離缸邊（外框裡面）剩下的距離。
    private func room(at x: CGFloat, width: CGFloat, wanted: CGFloat) -> CGFloat {
        let side: CGFloat = width / 2 + Theme.Part.tankFishEdge
        let left: CGFloat = x - side
        let right: CGFloat = size.width - side - x
        return max(0, min(wanted, left, right))
    }

    /// 住下來的魚。有轉身圖就游到邊上會掉頭；沒有就照舊左右晃。排在小魚後面算，才不會跟小魚同時掉頭。
    @ViewBuilder
    private func resident(_ index: Int, now: TimeInterval?, clock: Date?) -> some View {
        let fish = residents[index]
        let touching = TankFishTouch(
            fish: .resident(fish.id), label: Words.Aquarium.residentSpoken(fish),
            size: max(touch, Theme.Part.tankResident), action: action(isOn: true)
        )
        if pixel, let frames = PixelSheet.frames(AquariumArtMode.sheet(of: fish), cell: Theme.Part.pixelCell) {
            let pose = SwimPose(now: now, index: index + count, reach: Theme.Part.tankReach)
            let facing: Int = turn(pose.turn, of: .resident(fish.id), at: clock)
            PixelFrame(image: frames[pose.row][facing], size: Theme.Part.tankResident)
                .modifier(touching)
                .offset(x: pose.x)
                .position(residentPoint(index))
        } else {
            FishArt(fish: fish, size: Theme.Part.tankResident)
                .modifier(touching)
                .offset(x: -drift(index))
                .animation(swimming(index), value: drifting)
                .position(residentPoint(index))
        }
    }

    /// 單數雙數往不同邊游。
    private func drift(_ index: Int) -> CGFloat {
        guard drifting, !pixel else { return 0 }
        return index % 2 == 0 ? Theme.Part.tankDrift : -Theme.Part.tankDrift
    }

    /// 停下來的時候（離開畫面、打開減少動態）不用動畫，直接回原位。
    private func swimming(_ index: Int) -> Animation? {
        guard drifting, !pixel else { return nil }
        return Motion.swim.delay(Double(index % 4) * Motion.swimStagger)
    }

    /// 比例換成缸裡的點。上下留半條魚，不會切到水面或缸底。
    private func place(_ spot: CGPoint, half: CGFloat) -> CGPoint {
        let top = size.height - depth
        let room = max(0, depth - half * 2)
        return CGPoint(x: spot.x * size.width, y: top + half + spot.y * room)
    }
}

/// 轉身圖在 Assets 裡叫什麼名字。
enum AquariumArtMode {
    /// 記帳小魚的轉身圖。
    static let smallSheet = "FishSheet-Small"

    /// 這個分類的記帳小魚是哪一種（多米 2026-12-22：一個分類圖示一種魚，圖是 FishSheet-Small-分類編號）。
    /// 自己加的分類沒有編號，跟著同一組的第一個大分類；還是對不到、或 Assets 裡沒有圖，回 nil 用共用的小魚。
    static func species(of category: TxCategory?) -> String? {
        guard let category else { return nil }
        var codes: [Int] = []
        if let number = category.number { codes.append(number) }
        if let head = groupHead[category.group] { codes.append(head) }
        for code in codes {
            let name = "FishSheet-Small-\(code)"
            if PixelSheet.frames(name, cell: Theme.Part.pixelCellSmall) != nil { return name }
        }
        return nil
    }

    /// 這個分類的記帳小魚的側面圖（16×16，頭朝右，名字是 Fish-Small-分類編號）。對不到就回 nil。
    static func still(of category: TxCategory?) -> String? {
        guard let sheet: String = species(of: category) else { return nil }
        return sheet.replacingOccurrences(of: "FishSheet-Small-", with: "Fish-Small-")
    }

    /// 每一組帶頭的大分類編號。
    private static let groupHead: [String: Int] = [
        "吃喝": 1, "交通": 2, "購物": 3, "住家": 5, "玩樂": 6,
        "身體": 7, "學習與工作": 8, "家人與人情": 11, "錢": 12
    ]

    /// 這張記帳小魚轉身圖的稀有色版（名字後面接 -Rare）。Assets 裡還沒有那張圖就回 nil，用一般的。
    static func rareSheet(of sheet: String) -> String? {
        let name: String = sheet + SmallFishRules.rareSuffix
        return PixelSheet.frames(name, cell: Theme.Part.pixelCellSmall) != nil ? name : nil
    }

    static func sheet(of fish: Fish) -> String { fish.sheetName }
}

/// 東西怎麼分到幾個缸：第 i 個放在第 i 除以缸數的餘數那一缸。水族館頁和調缸都用這個，同一條魚不會換缸。
enum AquariumShare {
    static func items<Item>(_ all: [Item], tank index: Int, of count: Int) -> [Item] {
        guard count > 0 else { return [] }
        var mine: [Item] = []
        for (offset, item) in all.enumerated() where offset % count == index {
            mine.append(item)
        }
        return mine
    }
}
