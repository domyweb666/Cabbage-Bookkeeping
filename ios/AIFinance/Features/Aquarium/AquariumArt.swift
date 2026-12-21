import FinanceCore
import SwiftUI
import UIKit

// 魚和造景的畫法：用幾個簡單的色塊拼出來（多米 2026-12-20：先用程式畫，留圖檔的位置）。
// Assets 裡有 Fish-D01、Decor-G01 這種名字的圖就換成圖，不用改程式。
// 每一種的輪廓和顏色在 AquariumLooks.swift 的造型表。全部透明底：圖鑑的灰色剪影拿它當遮罩。

/// 造型表裡的一個色塊。位置和大小都是跟整張圖的比例（0 到 1，左上角是 0，x、y 是中心點），不是點數。
struct ArtPart {
    enum Kind {
        /// 橢圓。
        case oval
        /// 兩頭圓的長條。
        case pill
        /// 圓角方塊。
        case block
        /// 三角形，尖的朝上。
        case wedge
        /// 上圓下平的半圓。
        case dome
        /// 五角星。
        case star
        /// 眼睛：白底加黑眼珠。
        case eye
    }

    let kind: Kind
    let color: Color
    let x: CGFloat
    let y: CGFloat
    let w: CGFloat
    let h: CGFloat
    /// 順時針轉幾度，寬高是轉之前的。
    let turn: Double

    init(_ kind: Kind, _ color: Color, x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat, turn: Double = 0) {
        self.kind = kind
        self.color = color
        self.x = x
        self.y = y
        self.w = w
        self.h = h
        self.turn = turn
    }

    /// 眼睛：只要位置和大小。
    static func eye(x: CGFloat, y: CGFloat, size: CGFloat) -> ArtPart {
        ArtPart(.eye, Theme.Aqua.pale, x: x, y: y, w: size, h: size)
    }
}

/// 色塊的形狀。眼睛的黑眼珠另外疊，這裡當成橢圓。
private struct ArtShape: Shape {
    let kind: ArtPart.Kind

    private static let blockCorner: CGFloat = 0.22
    private static let starInner: CGFloat = 0.5

    func path(in rect: CGRect) -> Path {
        let side = min(rect.width, rect.height)
        switch kind {
        case .oval, .eye: return Path(ellipseIn: rect)
        case .pill: return Path(roundedRect: rect, cornerRadius: side / 2)
        case .block: return Path(roundedRect: rect, cornerRadius: side * Self.blockCorner)
        case .wedge: return Self.wedge(rect)
        case .dome: return Self.dome(rect)
        case .star: return Self.star(rect)
        }
    }

    private static func wedge(_ rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }

    private static func dome(_ rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addQuadCurve(
            to: CGPoint(x: rect.midX, y: rect.minY), control: CGPoint(x: rect.minX, y: rect.minY)
        )
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.maxY), control: CGPoint(x: rect.maxX, y: rect.minY)
        )
        path.closeSubpath()
        return path
    }

    private static func star(_ rect: CGRect) -> Path {
        let tips = 5
        var path = Path()
        for index in 0..<(tips * 2) {
            let angle: Double = Double(index) * Double.pi / Double(tips) - Double.pi / 2
            let reach: CGFloat = index % 2 == 0 ? 1 : starInner
            let x: CGFloat = rect.midX + CGFloat(cos(angle)) * reach * rect.width / 2
            let y: CGFloat = rect.midY + CGFloat(sin(angle)) * reach * rect.height / 2
            if index == 0 {
                path.move(to: CGPoint(x: x, y: y))
            } else {
                path.addLine(to: CGPoint(x: x, y: y))
            }
        }
        path.closeSubpath()
        return path
    }
}

/// 一個色塊畫出來的樣子。size 是整張圖的邊長。
private struct ArtPartView: View {
    let part: ArtPart
    let size: CGFloat

    /// 黑眼珠是眼睛的多大、往前看多少。
    private static let pupil: CGFloat = 0.58
    private static let look: CGFloat = 0.12

    private var width: CGFloat { part.w * size }
    private var height: CGFloat { part.h * size }

    var body: some View {
        ZStack {
            ArtShape(kind: part.kind)
                .fill(part.color)
            if part.kind == .eye {
                Circle()
                    .fill(Theme.Aqua.ink)
                    .frame(width: width * Self.pupil, height: height * Self.pupil)
                    .offset(x: width * Self.look)
            }
        }
        .frame(width: width, height: height)
        .rotationEffect(.degrees(part.turn))
        .position(x: part.x * size, y: part.y * size)
    }
}

/// 一張圖：有圖檔用圖檔，沒有就照造型表一塊一塊疊上去（後面的在上面）。
private struct ArtPicture: View {
    let imageName: String
    let parts: [ArtPart]
    let size: CGFloat

    /// 有圖檔的名字。只查一次，畫面重畫時不用每次去找。
    private static let drawn: Set<String> = {
        let names: [String] = Fish.all.map { $0.imageName } + Decor.all.map { $0.imageName }
        return Set(names.filter { UIImage(named: $0) != nil })
    }()

    var body: some View {
        ZStack {
            if Self.drawn.contains(imageName) {
                // 像素圖：放大時保持一顆一顆的。
                Image(imageName)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
            } else {
                ForEach(parts.indices, id: \.self) { index in
                    ArtPartView(part: parts[index], size: size)
                }
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// 一條魚。size 是邊長。透明底，不給讀螢幕念，名字由外面那一層念。
struct FishArt: View {
    let fish: Fish
    let size: CGFloat

    init(fish: Fish, size: CGFloat) {
        self.fish = fish
        self.size = size
    }

    var body: some View {
        ArtPicture(imageName: fish.imageName, parts: AquariumLooks.parts(of: fish), size: size)
    }
}

/// 一種造景。size 是邊長，畫的東西貼齊下緣，放在缸底剛好。透明底，不給讀螢幕念。
struct DecorArt: View {
    let decor: Decor
    let size: CGFloat

    init(decor: Decor, size: CGFloat) {
        self.decor = decor
        self.size = size
    }

    var body: some View {
        ArtPicture(imageName: decor.imageName, parts: AquariumLooks.parts(of: decor), size: size)
    }
}
