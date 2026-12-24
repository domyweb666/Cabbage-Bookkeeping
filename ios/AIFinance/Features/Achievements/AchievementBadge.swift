import FinanceCore
import SwiftUI
import UIKit

extension Achievement.Category {
    /// 圖章的底色沿用分類色（對比在 Theme 那邊算過）：記帳是吃喝的磚紅、日子是交通的藍、打理是購物的紫、規劃是收入的綠。
    var tint: CategoryTint {
        switch self {
        case .records: .food
        case .days: .transport
        case .setup: .shopping
        case .plan: .income
        }
    }
}

/// 一個成就的圖章（多米 2026-12-15）。成就頁的格子、詳情、橫幅共用，大小用 size 給。
/// 平面貼紙（多米 2026-12-24 選的）：拿到的是彩色那張，沒拿到的是灰色虛線那張，累積型外面一圈進度環。
/// 秘密的沒拿到時一律用問號那張，不先露出圖。圖由 design/stickers 產生。
/// 之後新加的成就還沒有圖時自己畫：拿到的是分類色的圓章，沒拿到的是灰色剪影。
/// 圖不給讀螢幕念，名稱和狀態由外面那一層念。
struct AchievementBadge: View {
    let achievement: Achievement
    let earned: Bool
    /// 進度環畫多少（0 到 1）。nil 不畫。
    var ring: Double?
    var size: CGFloat = Theme.Part.stamp

    // 下面都是跟圖章大小的比例，不是固定的點數，三種大小共用。
    private static let symbolRatio: CGFloat = 0.42
    private static let ringRatio: CGFloat = 0.06
    /// 灰色剪影往內縮多少，讓出進度環的位置。沒有進度環的也一樣縮，同一排才會一樣大。
    private static let silhouetteInsetRatio: CGFloat = 0.11
    private static let stickerInsetRatio: CGFloat = 0.14
    private static let edgeRatio: CGFloat = 0.03
    private static let edgeInsetRatio: CGFloat = 0.07
    private static let edgeOpacity: Double = 0.7

    private var color: Color { Theme.tint(achievement.category.tint) }

    private var stickerName: String { achievement.stickerName(earned: earned) }
    private var hasSticker: Bool { UIImage(named: stickerName) != nil }

    var body: some View {
        ZStack {
            if hasSticker {
                sticker
            } else if earned {
                stamp
            } else {
                silhouette
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    /// 沒拿到的往內縮，讓出進度環的位置；貼紙有四個角，比圓章多縮一點才不會碰到環。
    @ViewBuilder private var sticker: some View {
        Image(stickerName)
            .resizable()
            .scaledToFit()
            .padding(earned ? 0 : size * Self.stickerInsetRatio)
        if !earned, let ring {
            progressRing(ring)
        }
    }

    private var stamp: some View {
        ZStack {
            Circle()
                .fill(color)
            Circle()
                .strokeBorder(Theme.onTint.opacity(Self.edgeOpacity), lineWidth: size * Self.edgeRatio)
                .padding(size * Self.edgeInsetRatio)
            symbol(achievement.symbol, color: Theme.onTint)
        }
    }

    private var silhouette: some View {
        ZStack {
            Circle()
                .fill(Theme.disabled)
                .padding(size * Self.silhouetteInsetRatio)
            symbol(achievement.secret ? "questionmark" : achievement.symbol, color: Theme.tertiaryText)
            if let ring {
                progressRing(ring)
            }
        }
    }

    private func progressRing(_ fraction: Double) -> some View {
        let width = size * Self.ringRatio
        let filled = CGFloat(min(1, max(0, fraction)))
        return ZStack {
            Circle()
                .stroke(Theme.separator, lineWidth: width)
            Circle()
                .trim(from: 0, to: filled)
                .stroke(color, style: StrokeStyle(lineWidth: width, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .padding(width / 2)
    }

    private func symbol(_ name: String, color: Color) -> some View {
        let side = size * Self.symbolRatio
        return Image(systemName: name)
            .resizable()
            .scaledToFit()
            .font(Typo.headline.font)
            .foregroundStyle(color)
            .frame(width: side, height: side)
    }
}

/// 新拿到、還沒看過的小紅點。
struct AchievementDot: View {
    var body: some View {
        Circle()
            .fill(Theme.destructive)
            .frame(width: Theme.Part.dot, height: Theme.Part.dot)
            .accessibilityHidden(true)
    }
}
