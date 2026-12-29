import FinanceCore
import SwiftUI

// 經營水族館的平面圖：材料和門票的圖示、一隻一張的魚、造景、四種缸。
// 圖在 Assets 的 Museum 資料夾，由 design/aquarium/museum-app/tools/dex-cut.py 切出來，透明底。
// 圖都不給讀螢幕念，名字由外面那一層念。

/// 圖在 Assets 裡的名字。
enum MuseumArt {
    static let ticket = "Museum-ticket"
    static func material(_ kind: MuseumKind?) -> String { "Museum-" + (kind?.rawValue ?? "any") }
    static func fish(_ id: String) -> String { "Museum-fish-" + id }
    static func decor(_ id: String) -> String { "Museum-decor-" + id }
    static func tank(_ kind: MuseumKind) -> String { "Museum-tank-" + kind.rawValue }
    /// 館外觀，裝好幾樣（0 到 6）。
    static func building(_ lit: Int) -> String { "Museum-building-\(lit)" }
}

/// 材料的圓形圖示，深色模式會自己換。nil 是自選。
struct MuseumMaterialIcon: View {
    private let kind: MuseumKind?
    private let size: CGFloat

    init(_ kind: MuseumKind?, size: CGFloat = 26) {
        self.kind = kind
        self.size = size
    }

    var body: some View { MuseumPicture(name: MuseumArt.material(kind), size: size) }
}

struct MuseumTicketIcon: View {
    private let size: CGFloat

    init(size: CGFloat = 26) { self.size = size }

    var body: some View { MuseumPicture(name: MuseumArt.ticket, size: size) }
}

/// 一隻魚，用 MuseumFish.id。認不得的（比這一版新的存檔）畫系統的小魚符號。
struct MuseumFishImage: View {
    private let id: String
    private let size: CGFloat

    init(_ id: String, size: CGFloat) {
        self.id = id
        self.size = size
    }

    var body: some View {
        if MuseumFish.named(id) == nil {
            Image(systemName: "fish.fill")
                .resizable()
                .scaledToFit()
                .foregroundStyle(Theme.secondaryText)
                .padding(size / 5)
                .frame(width: size, height: size)
                .accessibilityHidden(true)
        } else {
            MuseumPicture(name: MuseumArt.fish(id), size: size)
        }
    }
}

/// 造景，用 Decor.id。沉船是 G07。
struct MuseumDecorImage: View {
    private let id: String
    private let size: CGFloat

    init(_ id: String, size: CGFloat) {
        self.id = id
        self.size = size
    }

    var body: some View { MuseumPicture(name: MuseumArt.decor(id), size: size) }
}

/// 一整缸，蓋缸清單用。
struct MuseumTankImage: View {
    private let kind: MuseumKind
    private let size: CGFloat

    init(_ kind: MuseumKind, size: CGFloat) {
        self.kind = kind
        self.size = size
    }

    var body: some View { MuseumPicture(name: MuseumArt.tank(kind), size: size) }
}

private struct MuseumPicture: View {
    let name: String
    let size: CGFloat

    var body: some View {
        Image(name)
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

// MARK: - 圖鑑的一格

extension Theme {
    /// 圖鑑格子的藍綠底，照草稿 dex.css：左上亮、右下深，腳邊一點影子。
    enum DexWater {
        static let light = Color(domyLight: 0xEAF7F6, domyDark: 0x3B7F8B)
        static let middle = Color(domyLight: 0xA9D3D8, domyDark: 0x1F5966)
        static let deep = Color(domyLight: 0x6FB0BA, domyDark: 0x123C48)
        static let shade = Color(domyLight: 0x164A56, domyDark: 0x03171D)
        /// 還沒見過的剪影，疊在 Theme.disabled 上。深色 3.2，看得出是什麼魚。
        static let silhouette = Color(domyLight: 0xA4B1B3, domyDark: 0x879FA5)
    }
}

extension Theme.Part {
    /// 介紹卡上的大圖，和它的圓角。
    static let museumDexLarge: CGFloat = 216
    static let museumDexLargeRadius: CGFloat = 32
    /// 以前來過、現在館裡沒有的魚淡一點（不透明度）。
    static let museumDexFaded: Double = 0.72
    /// 圖鑑上面「記帳小魚」那一列的三隻。
    static let museumDexPeek: CGFloat = 44
}

/// 圖鑑的一格圖：方的，寬度照外面給的。
struct MuseumDexTile: View {
    enum Look: Hashable {
        /// 還沒見過：灰底剪影。
        case unmet
        /// 以前來過，現在館裡沒有：淡一點。
        case met
        /// 館裡有，或造景。
        case full
    }

    /// Assets 裡的名字，從 MuseumArt 拿。
    let name: String
    var look: Look = .full
    var radius: CGFloat = Theme.keyRadius

    var body: some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if look == .unmet { Theme.disabled } else { water }
            }
            .overlay { picture }
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var picture: some View {
        if look == .unmet {
            Image(name)
                .renderingMode(.template)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .foregroundStyle(Theme.DexWater.silhouette)
        } else {
            Image(name)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .opacity(look == .met ? Theme.Part.museumDexFaded : 1)
        }
    }

    private var water: some View {
        ZStack {
            EllipticalGradient(
                stops: [
                    .init(color: Theme.DexWater.light, location: 0),
                    .init(color: Theme.DexWater.middle, location: 0.58),
                    .init(color: Theme.DexWater.deep, location: 1),
                ],
                center: UnitPoint(x: 0.26, y: 0.12), startRadiusFraction: 0, endRadiusFraction: 0.9
            )
            GeometryReader { box in
                Ellipse()
                    .fill(EllipticalGradient(colors: [Theme.DexWater.shade.opacity(0.42), .clear]))
                    .frame(width: box.size.width * 0.92, height: box.size.height * 0.18)
                    .position(x: box.size.width * 0.52, y: box.size.height * 0.88)
            }
        }
    }
}
