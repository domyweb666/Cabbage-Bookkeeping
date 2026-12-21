import FinanceCore
import SwiftUI
import UIKit

// 每月訪客（白菜水族館第三段，多米 2026-12-20）：水族館頁上那張淡橘卡、訪客的圖、訪客簿的一列。
// 示意圖：docs/handoff/boards/V2BaicaiHome.png 最下面那張。

extension Theme.Part {
    /// 訪客的圖：卡片上的、訪客簿和月結視窗一列裡的。
    static let visitorArt: CGFloat = 72
    static let visitorArtSmall: CGFloat = 44
}

/// 這個月的訪客：是誰、做到什麼會留下來、目前的進度。只是給人看，不能點。
struct VisitorCard: View {
    @Environment(\.dynamicTypeSize) private var typeSize

    let visitor: MonthVisitor

    private var progress: VisitorProgress { visitor.progress }

    /// 數字下面補的一句：河豚還沒對過帳、看的是另一本帳。沒有要講的就是空的。
    private var notes: [String] {
        var lines: [String] = []
        if !progress.counted { lines.append(Words.AquariumMonth.needsReconcile) }
        if let name = visitor.otherLedgerName { lines.append(Words.AquariumMonth.otherLedger(name)) }
        return lines
    }

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                // 字很大時旁邊放不下圖，圖排到上面。
                VStack(alignment: .leading, spacing: Gap.group) {
                    VisitorArt(kind: progress.kind)
                    words
                }
            } else {
                HStack(alignment: .center, spacing: Gap.group) {
                    words
                    VisitorArt(kind: progress.kind)
                }
            }
        }
        .padding(Gap.cardPad)
        .background(Theme.crowdSoft, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Words.AquariumMonth.visitorSpoken(visitor, notes: notes))
        .accessibilityIdentifier("visitorCard")
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            Text(Words.AquariumMonth.visitorTitle(progress.kind))
                .font(Typo.headline.font)
                .foregroundStyle(Theme.primaryText)
            Text(Words.AquariumMonth.condition(progress.kind, category: visitor.categoryName))
                .font(Typo.subheadline.font)
                .foregroundStyle(Theme.primaryText)
            VStack(alignment: .leading, spacing: Gap.tight) {
                Text(Words.AquariumMonth.progress(progress, category: visitor.categoryName))
                ForEach(notes, id: \.self) { note in
                    Text(note)
                }
            }
            .font(Typo.footnote.font.monospacedDigit())
            .foregroundStyle(Theme.secondaryText)
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 訪客簿的一列：小圖、名字、哪個月留下來的。
struct GuestRow: View {
    let kind: Visitor.Kind
    /// 「2026 年 11 月」
    let month: String
    let id: String

    var body: some View {
        HStack(spacing: Gap.group) {
            VisitorArt(kind: kind, size: Theme.Part.visitorArtSmall)
            VStack(alignment: .leading, spacing: Gap.tight) {
                Text(Words.AquariumMonth.name(kind))
                    .font(Typo.body.font)
                    .foregroundStyle(Theme.primaryText)
                Text(month)
                    .font(Typo.footnote.font.monospacedDigit())
                    .foregroundStyle(Theme.secondaryText)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, Gap.rowPadV)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Words.AquariumMonth.guestSpoken(kind, month: month))
        .accessibilityIdentifier(id)
    }
}

// MARK: - 訪客的圖

/// 一隻訪客。Assets 有 Visitor-puffer、Visitor-seahorse、Visitor-sunfish 這種圖就用圖；沒有就程式畫簡單的輪廓。
/// 圖不給讀螢幕念，名字由外面那一層念。
struct VisitorArt: View {
    let kind: Visitor.Kind
    var size: CGFloat = Theme.Part.visitorArt

    private var imageName: String { "Visitor-\(kind.rawValue)" }

    private var hasImage: Bool { UIImage(named: imageName) != nil }

    var body: some View {
        Group {
            if hasImage {
                Image(imageName)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
            } else {
                drawing
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    @ViewBuilder private var drawing: some View {
        switch kind {
        case .puffer:
            PufferArt(size: size)
        case .seahorse:
            SeahorseArt(size: size)
        case .sunfish:
            SunfishArt(size: size)
        }
    }
}

// 下面三隻都面向右邊。數字都是跟圖大小的比例（左上角是 0、右下角是 1），多大都是一樣的形狀。

/// 一塊橢圓：中心在哪、多寬多高。
private struct VisitorBlob: View {
    let color: Color
    let size: CGFloat
    let center: CGPoint
    let width: CGFloat
    let height: CGFloat

    var body: some View {
        Ellipse()
            .fill(color)
            .frame(width: size * width, height: size * height)
            .position(x: size * center.x, y: size * center.y)
    }
}

/// 幾個點連起來的一塊：尾巴、鰭。
private struct VisitorPolygon: Shape {
    let points: [CGPoint]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        for (index, point) in points.enumerated() {
            let place = CGPoint(x: rect.minX + rect.width * point.x, y: rect.minY + rect.height * point.y)
            if index == 0 {
                path.move(to: place)
            } else {
                path.addLine(to: place)
            }
        }
        path.closeSubpath()
        return path
    }
}

/// 河豚身上一圈刺。
private struct PufferSpikes: Shape {
    private static let count = 14
    private static let innerRatio: CGFloat = 0.78

    func path(in rect: CGRect) -> Path {
        let outer: CGFloat = min(rect.width, rect.height) / 2
        let inner: CGFloat = outer * Self.innerRatio
        let total = Self.count * 2
        var path = Path()
        for index in 0..<total {
            let radius = index % 2 == 0 ? outer : inner
            let angle = Double(index) / Double(total) * 2 * Double.pi
            let dx = CGFloat(cos(angle)) * radius
            let dy = CGFloat(sin(angle)) * radius
            let place = CGPoint(x: rect.midX + dx, y: rect.midY + dy)
            if index == 0 {
                path.move(to: place)
            } else {
                path.addLine(to: place)
            }
        }
        path.closeSubpath()
        return path
    }
}

/// 海馬的身體：從脖子彎到肚子下面的一條線，畫得很粗。
private struct SeahorseBody: Shape {
    func path(in rect: CGRect) -> Path {
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + rect.width * x, y: rect.minY + rect.height * y)
        }
        var path = Path()
        path.move(to: at(0.46, 0.26))
        path.addCurve(to: at(0.46, 0.66), control1: at(0.34, 0.40), control2: at(0.60, 0.50))
        return path
    }
}

/// 海馬的尾巴：往下捲回來的一條線，畫得比較細。
private struct SeahorseTail: Shape {
    func path(in rect: CGRect) -> Path {
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + rect.width * x, y: rect.minY + rect.height * y)
        }
        var path = Path()
        path.move(to: at(0.45, 0.64))
        path.addCurve(to: at(0.52, 0.93), control1: at(0.36, 0.78), control2: at(0.36, 0.93))
        path.addCurve(to: at(0.55, 0.80), control1: at(0.68, 0.93), control2: at(0.68, 0.78))
        return path
    }
}

/// 節制河豚：圓圓的身體、一圈刺。
private struct PufferArt: View {
    let size: CGFloat

    var body: some View {
        ZStack {
            VisitorPolygon(points: [CGPoint(x: 0, y: 0.32), CGPoint(x: 0.26, y: 0.5), CGPoint(x: 0, y: 0.68)])
                .fill(Theme.Aqua.orange)
            PufferSpikes()
                .fill(Theme.Aqua.orange)
                .frame(width: size * 0.86, height: size * 0.86)
                .position(x: size * 0.56, y: size * 0.5)
            VisitorBlob(
                color: Theme.Aqua.yellow, size: size, center: CGPoint(x: 0.56, y: 0.5), width: 0.66, height: 0.66
            )
            VisitorBlob(
                color: Theme.Aqua.pale, size: size, center: CGPoint(x: 0.57, y: 0.68), width: 0.44, height: 0.24
            )
            VisitorBlob(
                color: Theme.Aqua.orange, size: size, center: CGPoint(x: 0.42, y: 0.5), width: 0.18, height: 0.12
            )
            VisitorBlob(
                color: Theme.Aqua.pale, size: size, center: CGPoint(x: 0.7, y: 0.4), width: 0.17, height: 0.17
            )
            VisitorBlob(
                color: Theme.Aqua.ink, size: size, center: CGPoint(x: 0.72, y: 0.4), width: 0.09, height: 0.09
            )
            VisitorBlob(
                color: Theme.Aqua.coral, size: size, center: CGPoint(x: 0.86, y: 0.53), width: 0.08, height: 0.07
            )
        }
    }
}

/// 準時海馬：直立、尾巴捲起來。
private struct SeahorseArt: View {
    let size: CGFloat

    private var bodyLine: StrokeStyle { StrokeStyle(lineWidth: size * 0.24, lineCap: .round) }
    private var tailLine: StrokeStyle { StrokeStyle(lineWidth: size * 0.09, lineCap: .round) }

    var body: some View {
        ZStack {
            VisitorBlob(
                color: Theme.Aqua.yellow, size: size, center: CGPoint(x: 0.32, y: 0.46), width: 0.18, height: 0.22
            )
            VisitorPolygon(points: [CGPoint(x: 0.36, y: 0.16), CGPoint(x: 0.42, y: 0), CGPoint(x: 0.54, y: 0.12)])
                .fill(Theme.Aqua.yellow)
            SeahorseTail()
                .stroke(Theme.Aqua.coral, style: tailLine)
            SeahorseBody()
                .stroke(Theme.Aqua.coral, style: bodyLine)
            VisitorBlob(
                color: Theme.Aqua.coral, size: size, center: CGPoint(x: 0.69, y: 0.25), width: 0.28, height: 0.09
            )
            VisitorBlob(
                color: Theme.Aqua.coral, size: size, center: CGPoint(x: 0.48, y: 0.21), width: 0.28, height: 0.26
            )
            VisitorBlob(
                color: Theme.Aqua.ink, size: size, center: CGPoint(x: 0.53, y: 0.19), width: 0.07, height: 0.07
            )
        }
    }
}

/// 勤快翻車魚：圓圓扁扁，上下各一片高高的鰭。
private struct SunfishArt: View {
    let size: CGFloat

    var body: some View {
        ZStack {
            VisitorPolygon(points: [CGPoint(x: 0.22, y: 0.36), CGPoint(x: 0.24, y: 0.02), CGPoint(x: 0.48, y: 0.3)])
                .fill(Theme.Aqua.blue)
            VisitorPolygon(points: [CGPoint(x: 0.22, y: 0.64), CGPoint(x: 0.24, y: 0.98), CGPoint(x: 0.48, y: 0.7)])
                .fill(Theme.Aqua.blue)
            VisitorBlob(
                color: Theme.Aqua.blue, size: size, center: CGPoint(x: 0.2, y: 0.5), width: 0.18, height: 0.44
            )
            VisitorBlob(
                color: Theme.Aqua.sky, size: size, center: CGPoint(x: 0.55, y: 0.5), width: 0.76, height: 0.58
            )
            VisitorBlob(
                color: Theme.Aqua.blue, size: size, center: CGPoint(x: 0.5, y: 0.54), width: 0.16, height: 0.11
            )
            VisitorBlob(
                color: Theme.Aqua.pale, size: size, center: CGPoint(x: 0.75, y: 0.42), width: 0.13, height: 0.13
            )
            VisitorBlob(
                color: Theme.Aqua.ink, size: size, center: CGPoint(x: 0.77, y: 0.42), width: 0.07, height: 0.07
            )
        }
    }
}
