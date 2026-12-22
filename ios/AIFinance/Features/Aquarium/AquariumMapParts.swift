import FinanceCore
import SwiftUI
import UIKit

// 水族館地圖上的零件（多米 2026-12-22，往下潛的海）：像素圖怎麼放、橫的一條怎麼鋪、
// 白色小牌子、一座玻璃缸、空礁石、海面上的兩個入口、擺裝飾的沙台。
// 圖是 design/aquarium/make_map_assets.py 算出來的，Assets 裡叫 Map-什麼，一倍圖，一顆像素放大成整數倍。
// Assets 裡沒有某張圖的時候那個裝飾就不畫，畫面其他東西照舊。

extension Theme.Part {
    /// 地圖上的像素圖放大幾倍。
    static let mapScale: CGFloat = 2
    /// 岩石、缸內頁的沙底放大幾倍。
    static let mapScaleLarge: CGFloat = 3
    /// 橫的一條（海浪、沙）最多鋪幾張。一張最窄 64 點，8 張比任何一支 iPhone 都寬。
    static let mapStripTiles = 8
    /// 玻璃缸的外框多粗。缸裡的圓角有 12 點，框要 4 點以上才蓋得住四個角。
    static let mapTankFrame: CGFloat = 4
    /// 東西坐在沙或海浪上時，往下沉多少（一顆像素），底下那一列才不會露出來。
    static let mapSink: CGFloat = 4
    /// 小船、燈塔的底泡在海浪裡多深。
    static let mapWaveDip: CGFloat = 6
    /// 兩段海水中間漸層的那一段多高。
    static let mapFade: CGFloat = 48
    /// 儲蓄深海下面「潛到哪亮到哪」那一塊多高。
    static let mapDepthWell: CGFloat = 200
    /// 點一座缸升起來的小卡多高：上留白 32、名字 25、兩行數字 50、間隔 24、按鈕 52、下留白 12，再留一點。
    static let mapPeekHeight: CGFloat = 220
    /// 缸內頁把缸放大幾倍。
    static let mapInsideZoom: CGFloat = 2
}

/// 地圖用的像素圖。名字和尺寸照素材表，不要改。
enum MapPiece: String {
    case lighthouse = "Map-Lighthouse"
    case boat = "Map-Boat"
    case reef = "Map-Reef"
    case rock = "Map-Rock"
    case coral = "Map-Coral"
    case seaweed = "Map-Seaweed"
    case wave = "Map-Wave"
    case sand = "Map-Sand"
    case bubble = "Map-Bubble"
    case anglerlight = "Map-Anglerlight"

    /// 原圖幾顆像素。
    var pixels: CGSize {
        switch self {
        case .lighthouse: return CGSize(width: 48, height: 64)
        case .boat: return CGSize(width: 48, height: 32)
        case .reef: return CGSize(width: 64, height: 40)
        case .rock: return CGSize(width: 96, height: 32)
        case .coral: return CGSize(width: 32, height: 24)
        case .seaweed: return CGSize(width: 16, height: 32)
        case .wave: return CGSize(width: 32, height: 8)
        case .sand: return CGSize(width: 32, height: 8)
        case .bubble: return CGSize(width: 8, height: 8)
        case .anglerlight: return CGSize(width: 16, height: 16)
        }
    }

    /// Assets 裡有沒有這張圖。
    var exists: Bool { UIImage(named: rawValue) != nil }

    /// 放大之後多高。沒有圖就是 0。
    func height(scale: CGFloat = Theme.Part.mapScale) -> CGFloat {
        exists ? pixels.height * scale : 0
    }
}

/// 一張像素圖，放大整數倍、不抹平。沒有圖就什麼都不畫。純裝飾，讀螢幕不念。
struct MapSprite: View {
    let piece: MapPiece
    var scale: CGFloat = Theme.Part.mapScale

    var body: some View {
        if piece.exists {
            Image(decorative: piece.rawValue)
                .interpolation(.none)
                .resizable()
                .frame(width: piece.pixels.width * scale, height: piece.pixels.height * scale)
                .accessibilityHidden(true)
        }
    }
}

/// 橫的一條（海浪、沙）：同一張圖從左邊一張一張排過去，多的切掉。
/// 不用系統的重複鋪法，那個放大時會把像素抹平。
struct MapStrip: View {
    let piece: MapPiece
    var scale: CGFloat = Theme.Part.mapScale

    var body: some View {
        if piece.exists {
            Color.clear
                .frame(height: piece.pixels.height * scale)
                .overlay(alignment: .leading) {
                    HStack(spacing: 0) {
                        ForEach(0..<Theme.Part.mapStripTiles, id: \.self) { _ in
                            MapSprite(piece: piece, scale: scale)
                        }
                    }
                    .fixedSize()
                }
                .clipped()
                .accessibilityHidden(true)
        }
    }
}

/// 白色小牌子：地圖上的字都寫在這上面，不直接寫在海上。ring 是水淺了、退潮時外面那一圈淡橘。
struct MapPlate: ViewModifier {
    var ring = false

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: Theme.badgeRadius, style: .continuous)
    }

    func body(content: Content) -> some View {
        content
            .padding(Gap.item)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: shape)
            .overlay {
                if ring {
                    shape.strokeBorder(Theme.overBudget, lineWidth: Theme.Part.tankRing)
                }
            }
    }
}

/// 坐在沙上的東西：東西在上、沙在下，東西往下沉一顆像素。沒有沙的圖就只有東西。
struct MapSeat<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        VStack(spacing: 0) {
            content
                .padding(.bottom, MapPiece.sand.exists ? -Theme.Part.mapSink : 0)
            MapStrip(piece: .sand)
        }
    }
}

/// 一座日常缸。訂了預算的是側面的玻璃缸，點了升起小卡；
/// 還沒訂預算的是空礁石，寫「訂了預算，缸裡才有水位」，點了打開預算視窗。
/// 讀螢幕念的跟以前的卡片一樣，一座缸一個元素。
struct MapTank: View {
    let status: TankStatus
    let residents: [Fish]
    let decor: [Decor]
    /// 昨晚來過、還沒看是誰的那一條，畫成黑影。沒有是 nil。
    let guest: Fish?
    let onTap: () -> Void

    private var identifier: String { "tank_\(status.category?.name ?? "month")" }

    private var isOver: Bool { status.hasBudget && status.left < 0 }

    private var spoken: String {
        let tank: String = Words.Aquarium.tankSpoken(status)
        return guest == nil ? tank : "\(tank)，\(Words.NightFeed.someoneCame)"
    }

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: Gap.item) {
                MapSeat {
                    if status.hasBudget {
                        glass
                    } else {
                        MapSprite(piece: .reef)
                            .frame(maxWidth: .infinity)
                    }
                }
                plate
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(identifier)
    }

    /// 玻璃缸：直角、粗的深色外框，裡面是原本的缸（水位、小魚、住下來的魚、造景）。
    private var glass: some View {
        TankView(status: status, residents: residents, decor: decor, animated: true)
            .frame(height: Theme.Part.tankHeight)
            .background(Theme.mapFrame)
            .overlay {
                Rectangle()
                    .strokeBorder(Theme.mapFrame, lineWidth: Theme.Part.mapTankFrame)
            }
            .overlay(alignment: .bottomTrailing) {
                // 影子在水裡，水面以上不會有魚。
                if let guest {
                    FishShadow(fish: guest, size: Theme.Part.tankResident)
                        .padding(Gap.item)
                }
            }
    }

    private var plate: some View {
        VStack(alignment: .leading, spacing: Gap.tight) {
            title
            Text(status.hasBudget ? Words.Aquarium.tankLeft(status) : Words.Aquarium.noBudget)
                .font(Typo.subheadline.font.monospacedDigit())
                .foregroundStyle(isOver ? Theme.overBudgetText : Theme.secondaryText)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .modifier(MapPlate(ring: status.level != .roomy))
    }

    /// 名字和小標。一行放不下時小標換到下一行。
    private var title: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Gap.item) {
                name
                Spacer(minLength: 0)
                tag
            }
            VStack(alignment: .leading, spacing: Gap.tight) {
                name
                tag
            }
        }
    }

    private var name: some View {
        Text(Words.Aquarium.tankName(status))
            .font(Typo.headline.font)
            .foregroundStyle(Theme.primaryText)
            .multilineTextAlignment(.leading)
    }

    @ViewBuilder private var tag: some View {
        if let text = Words.Aquarium.levelTag(status.level) {
            Text(text)
                .font(Typo.caption.font)
                .foregroundStyle(Theme.crowdText)
                .lineLimit(1)
                .padding(.horizontal, Gap.item)
                .padding(.vertical, Gap.tight)
                .background(Theme.crowdSoft, in: Capsule())
        }
    }
}

/// 海面上一個入口的樣子：圖在上，下面一行名字。按得到的範圍至少 44。
/// 沒有圖的時候只剩名字那一顆，一樣按得到。
struct MapEntranceLabel: View {
    let piece: MapPiece
    let title: String
    /// 圖那一格留多高。兩個入口給一樣的，底才會對齊在海面上。
    let artHeight: CGFloat

    var body: some View {
        VStack(spacing: Gap.item) {
            if artHeight > 0 {
                MapSprite(piece: piece)
                    .frame(height: artHeight, alignment: .bottom)
            }
            Text(title)
                .font(Typo.footnote.font.weight(.semibold))
                .foregroundStyle(Theme.primaryText)
                .lineLimit(1)
                .padding(.horizontal, Gap.group)
                .padding(.vertical, Gap.tight)
                .background(Theme.card, in: Capsule())
        }
        .frame(minWidth: Metric.touch, minHeight: Metric.touch)
        .contentShape(Rectangle())
    }
}

/// 擺裝飾的一小塊沙台：海草和珊瑚。放在兩欄錯開多出來的空位，不會跟缸疊在一起。
/// mirrored：珊瑚在左還是在右，兩邊長得不一樣。
struct MapDecorLedge: View {
    var mirrored = false

    var body: some View {
        MapSeat {
            HStack(alignment: .bottom, spacing: Gap.group) {
                if mirrored {
                    Spacer(minLength: 0)
                    MapSprite(piece: .coral)
                    MapSprite(piece: .seaweed)
                } else {
                    MapSprite(piece: .seaweed)
                    MapSprite(piece: .coral)
                    Spacer(minLength: 0)
                }
            }
            .padding(.horizontal, Gap.group)
            .frame(maxWidth: .infinity)
        }
        .accessibilityHidden(true)
    }
}

/// 還沒開的固定缸、儲蓄深海：一塊空礁石坐在沙上。怎麼開寫在它下面。
struct MapEmptyReef: View {
    var body: some View {
        MapSeat {
            MapSprite(piece: .reef)
                .frame(maxWidth: .infinity)
        }
        .accessibilityHidden(true)
    }
}
