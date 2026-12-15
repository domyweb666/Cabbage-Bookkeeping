import FinanceCore
import SwiftUI

/// 常用分類頁的一格（多米 2026-12-15 選「A：圖示格子，放鬆」）：上面 48 的圓角方塊，下面名字。
/// 放進記一筆的：方塊填大組的深色、圖示白、字粗。沒放的：方塊填淡色、圖示用大組色、字一般。
/// 跟記一筆的 CategoryCell 分開做：記一筆的格子尺寸還在選，這裡不跟著動。
struct CategoryPickCell: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let category: TxCategory
    let isOn: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(spacing: Theme.Part.cellGap) {
                Image(systemName: category.icon)
                    .font(Typo.title3.font)
                    // 方塊大小固定，圖示放大到這裡為止，不撐出去。
                    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                    .foregroundStyle(isOn ? Theme.onTint : Theme.tint(category.tint))
                    .frame(width: Theme.Part.pickTile, height: Theme.Part.pickTile)
                    .background(
                        isOn ? Theme.tint(category.tint) : Theme.tintSoft(category.tint),
                        in: RoundedRectangle(cornerRadius: Theme.Part.pickTileRadius, style: .continuous)
                    )
                // 不限行數：名字長或字放大就折行、格子跟著長高，不截掉。
                Text(category.name)
                    .font(Typo.footnote.font.weight(isOn ? .semibold : .regular))
                    .foregroundStyle(Theme.primaryText)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: Theme.Part.pickCell, alignment: .top)
            .contentShape(Rectangle())
            .animation(reduceMotion ? Motion.changeReduced : Motion.change, value: isOn)
        }
        .buttonStyle(.press)
    }
}
