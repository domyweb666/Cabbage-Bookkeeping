import FinanceCore
import SwiftUI

/// 造型表：18 種魚、8 種造景各是哪幾個色塊。改長相只改這個檔。
/// 魚一律朝右。數字是跟整張圖的比例（見 ArtPart），不是點數。
/// 每一種分開寫成一個常數：全部寫在同一個大字典裡，編譯器會算很久。
enum AquariumLooks {
    private typealias Aqua = Theme.Aqua

    static func parts(of fish: Fish) -> [ArtPart] { fishes[fish.id] ?? plain }
    static func parts(of decor: Decor) -> [ArtPart] { decors[decor.id] ?? stone }

    private static let fishes: [String: [ArtPart]] = [
        "D01": guppy,
        "D02": clownfish,
        "D03": butterflyfish,
        "D04": turtle,
        "D05": shrimp,
        "D06": parrotfish,
        "D07": ray,
        "D08": tang,
        "D09": angelfish,
        "D10": damselfish,
        "D11": lionfish,
        "D12": flyingfish,
        "F01": anemone,
        "F02": hermitCrab,
        "F03": starfish,
        "S01": lanternfish,
        "S02": anglerfish,
        "S03": oarfish,
    ]

    private static let decors: [String: [ArtPart]] = [
        "G01": seagrass,
        "G02": stone,
        "G03": shell,
        "G04": coral,
        "G05": bubbleStone,
        "G06": kelpForest,
        "G07": shipwreck,
        "G08": lighthouse,
    ]

    /// 不認得的代號（比這一版新的）：一條普通的魚。
    private static let plain: [ArtPart] = [
        ArtPart(.wedge, Aqua.silver, x: 0.16, y: 0.5, w: 0.34, h: 0.22, turn: 90),
        ArtPart(.oval, Aqua.silver, x: 0.56, y: 0.5, w: 0.66, h: 0.4),
        ArtPart.eye(x: 0.76, y: 0.45, size: 0.1),
    ]

    // MARK: - 日常缸

    /// 孔雀魚：身體細小，尾巴像一把大扇子。
    private static let guppy: [ArtPart] = [
        ArtPart(.wedge, Aqua.purple, x: 0.27, y: 0.5, w: 0.72, h: 0.44, turn: 270),
        ArtPart(.wedge, Aqua.purple, x: 0.27, y: 0.5, w: 0.76, h: 0.46, turn: 90),
        ArtPart(.wedge, Aqua.pink, x: 0.31, y: 0.5, w: 0.44, h: 0.34, turn: 90),
        ArtPart(.oval, Aqua.yellow, x: 0.12, y: 0.32, w: 0.08, h: 0.08),
        ArtPart(.oval, Aqua.yellow, x: 0.12, y: 0.68, w: 0.08, h: 0.08),
        ArtPart(.wedge, Aqua.pink, x: 0.62, y: 0.36, w: 0.2, h: 0.18, turn: -25),
        ArtPart(.oval, Aqua.blue, x: 0.68, y: 0.5, w: 0.5, h: 0.24),
        ArtPart.eye(x: 0.84, y: 0.47, size: 0.09),
    ]

    /// 小丑魚：橘色，三道白。
    private static let clownfish: [ArtPart] = [
        ArtPart(.wedge, Aqua.orange, x: 0.14, y: 0.5, w: 0.38, h: 0.24, turn: 90),
        ArtPart(.dome, Aqua.orange, x: 0.5, y: 0.26, w: 0.36, h: 0.16),
        ArtPart(.oval, Aqua.orange, x: 0.56, y: 0.5, w: 0.72, h: 0.48),
        ArtPart(.pill, Aqua.pale, x: 0.69, y: 0.5, w: 0.08, h: 0.42),
        ArtPart(.pill, Aqua.pale, x: 0.46, y: 0.5, w: 0.09, h: 0.44),
        ArtPart(.pill, Aqua.pale, x: 0.26, y: 0.5, w: 0.06, h: 0.2),
        ArtPart.eye(x: 0.81, y: 0.45, size: 0.1),
    ]

    /// 蝴蝶魚：圓圓的黃身體、尖嘴、眼睛上一道黑、尾巴旁一個假眼睛。
    private static let butterflyfish: [ArtPart] = [
        ArtPart(.wedge, Aqua.yellow, x: 0.12, y: 0.5, w: 0.3, h: 0.2, turn: 90),
        ArtPart(.wedge, Aqua.yellow, x: 0.87, y: 0.54, w: 0.18, h: 0.2, turn: 90),
        ArtPart(.oval, Aqua.yellow, x: 0.5, y: 0.5, w: 0.64, h: 0.72),
        ArtPart(.pill, Aqua.ink, x: 0.68, y: 0.5, w: 0.09, h: 0.52),
        ArtPart(.pill, Aqua.pale, x: 0.58, y: 0.5, w: 0.05, h: 0.6),
        ArtPart(.oval, Aqua.ink, x: 0.32, y: 0.38, w: 0.13, h: 0.13),
        ArtPart.eye(x: 0.68, y: 0.44, size: 0.1),
    ]

    /// 海龜：圓殼加四隻鰭。
    private static let turtle: [ArtPart] = [
        ArtPart(.oval, Aqua.lime, x: 0.2, y: 0.7, w: 0.13, h: 0.26, turn: 45),
        ArtPart(.oval, Aqua.lime, x: 0.62, y: 0.76, w: 0.15, h: 0.4, turn: 30),
        ArtPart(.oval, Aqua.lime, x: 0.86, y: 0.5, w: 0.24, h: 0.2),
        ArtPart(.pill, Aqua.sand, x: 0.46, y: 0.6, w: 0.64, h: 0.12),
        ArtPart(.dome, Aqua.green, x: 0.46, y: 0.4, w: 0.66, h: 0.4),
        ArtPart(.oval, Aqua.lime, x: 0.46, y: 0.36, w: 0.16, h: 0.16),
        ArtPart(.oval, Aqua.lime, x: 0.28, y: 0.47, w: 0.12, h: 0.12),
        ArtPart(.oval, Aqua.lime, x: 0.64, y: 0.47, w: 0.12, h: 0.12),
        ArtPart.eye(x: 0.9, y: 0.47, size: 0.07),
    ]

    /// 清潔蝦：彎著的紅身體、背上一條白、長鬚。
    private static let shrimp: [ArtPart] = [
        ArtPart(.pill, Aqua.coral, x: 0.87, y: 0.22, w: 0.34, h: 0.03, turn: -50),
        ArtPart(.pill, Aqua.coral, x: 0.89, y: 0.36, w: 0.22, h: 0.03, turn: -20),
        ArtPart(.pill, Aqua.coral, x: 0.5, y: 0.66, w: 0.04, h: 0.22, turn: 15),
        ArtPart(.pill, Aqua.coral, x: 0.62, y: 0.64, w: 0.04, h: 0.24, turn: 8),
        ArtPart(.pill, Aqua.coral, x: 0.73, y: 0.6, w: 0.04, h: 0.22),
        ArtPart(.wedge, Aqua.orange, x: 0.2, y: 0.83, w: 0.28, h: 0.2, turn: 15),
        ArtPart(.oval, Aqua.coral, x: 0.25, y: 0.67, w: 0.22, h: 0.26, turn: 20),
        ArtPart(.oval, Aqua.coral, x: 0.4, y: 0.52, w: 0.32, h: 0.26, turn: -40),
        ArtPart(.oval, Aqua.coral, x: 0.63, y: 0.43, w: 0.42, h: 0.24),
        ArtPart(.pill, Aqua.pale, x: 0.6, y: 0.38, w: 0.36, h: 0.05),
        ArtPart(.pill, Aqua.pale, x: 0.35, y: 0.5, w: 0.24, h: 0.05, turn: -48),
        ArtPart.eye(x: 0.77, y: 0.41, size: 0.08),
    ]

    /// 鸚哥魚：藍綠的大身體、粉紅的鰭、像鳥的嘴。
    private static let parrotfish: [ArtPart] = [
        ArtPart(.wedge, Aqua.pink, x: 0.13, y: 0.5, w: 0.42, h: 0.22, turn: 90),
        ArtPart(.pill, Aqua.pink, x: 0.48, y: 0.27, w: 0.46, h: 0.12),
        ArtPart(.pill, Aqua.pink, x: 0.46, y: 0.73, w: 0.34, h: 0.1),
        ArtPart(.wedge, Aqua.sand, x: 0.91, y: 0.53, w: 0.18, h: 0.14, turn: 90),
        ArtPart(.oval, Aqua.teal, x: 0.53, y: 0.5, w: 0.74, h: 0.48),
        ArtPart(.pill, Aqua.pink, x: 0.75, y: 0.6, w: 0.18, h: 0.06),
        ArtPart(.oval, Aqua.lime, x: 0.5, y: 0.52, w: 0.2, h: 0.12),
        ArtPart.eye(x: 0.76, y: 0.43, size: 0.11),
    ]

    /// 魟魚：從上面看，菱形的大翅膀、長尾巴。
    private static let ray: [ArtPart] = [
        ArtPart(.pill, Aqua.purple, x: 0.5, y: 0.8, w: 0.05, h: 0.38),
        ArtPart(.wedge, Aqua.purple, x: 0.5, y: 0.26, w: 0.96, h: 0.36),
        ArtPart(.wedge, Aqua.purple, x: 0.5, y: 0.58, w: 0.96, h: 0.28, turn: 180),
        ArtPart(.oval, Aqua.purple, x: 0.5, y: 0.36, w: 0.46, h: 0.52),
        ArtPart(.oval, Aqua.pale, x: 0.3, y: 0.44, w: 0.07, h: 0.07),
        ArtPart(.oval, Aqua.pale, x: 0.7, y: 0.44, w: 0.07, h: 0.07),
        ArtPart(.oval, Aqua.pale, x: 0.5, y: 0.54, w: 0.07, h: 0.07),
        ArtPart.eye(x: 0.42, y: 0.24, size: 0.09),
        ArtPart.eye(x: 0.58, y: 0.24, size: 0.09),
    ]

    /// 藍倒吊：藍身體、黑色花紋、黃尾巴。
    private static let tang: [ArtPart] = [
        ArtPart(.wedge, Aqua.yellow, x: 0.13, y: 0.5, w: 0.38, h: 0.24, turn: 90),
        ArtPart(.pill, Aqua.ink, x: 0.52, y: 0.27, w: 0.5, h: 0.1),
        ArtPart(.oval, Aqua.blue, x: 0.56, y: 0.5, w: 0.72, h: 0.5),
        ArtPart(.oval, Aqua.ink, x: 0.46, y: 0.45, w: 0.44, h: 0.24),
        ArtPart(.oval, Aqua.blue, x: 0.5, y: 0.47, w: 0.22, h: 0.1),
        ArtPart.eye(x: 0.79, y: 0.45, size: 0.1),
    ]

    /// 神仙魚：上下兩片很長的鰭，直條紋。
    private static let angelfish: [ArtPart] = [
        ArtPart(.wedge, Aqua.silver, x: 0.4, y: 0.23, w: 0.24, h: 0.46, turn: -18),
        ArtPart(.wedge, Aqua.silver, x: 0.4, y: 0.77, w: 0.24, h: 0.46, turn: 198),
        ArtPart(.wedge, Aqua.silver, x: 0.2, y: 0.5, w: 0.28, h: 0.2, turn: 90),
        ArtPart(.oval, Aqua.silver, x: 0.56, y: 0.5, w: 0.54, h: 0.46),
        ArtPart(.pill, Aqua.ink, x: 0.42, y: 0.5, w: 0.06, h: 0.46),
        ArtPart(.pill, Aqua.ink, x: 0.58, y: 0.5, w: 0.06, h: 0.42),
        ArtPart(.oval, Aqua.yellow, x: 0.7, y: 0.36, w: 0.14, h: 0.08, turn: 25),
        ArtPart.eye(x: 0.72, y: 0.47, size: 0.1),
    ]

    /// 雀鯛：小小一條，藍身體黃尾巴。
    private static let damselfish: [ArtPart] = [
        ArtPart(.wedge, Aqua.yellow, x: 0.2, y: 0.52, w: 0.34, h: 0.24, turn: 90),
        ArtPart(.dome, Aqua.yellow, x: 0.5, y: 0.34, w: 0.36, h: 0.14),
        ArtPart(.oval, Aqua.sky, x: 0.55, y: 0.52, w: 0.58, h: 0.38),
        ArtPart(.oval, Aqua.yellow, x: 0.5, y: 0.64, w: 0.26, h: 0.1),
        ArtPart.eye(x: 0.71, y: 0.48, size: 0.1),
    ]

    /// 獅子魚：背上一排長刺，身上直條紋。
    private static let lionfish: [ArtPart] = [
        ArtPart(.pill, Aqua.coral, x: 0.28, y: 0.28, w: 0.04, h: 0.4, turn: -35),
        ArtPart(.pill, Aqua.coral, x: 0.4, y: 0.22, w: 0.04, h: 0.42, turn: -18),
        ArtPart(.pill, Aqua.coral, x: 0.53, y: 0.2, w: 0.04, h: 0.4, turn: -4),
        ArtPart(.pill, Aqua.coral, x: 0.66, y: 0.24, w: 0.04, h: 0.36, turn: 12),
        ArtPart(.wedge, Aqua.coral, x: 0.13, y: 0.54, w: 0.34, h: 0.22, turn: 90),
        ArtPart(.wedge, Aqua.orange, x: 0.5, y: 0.79, w: 0.36, h: 0.32, turn: -15),
        ArtPart(.oval, Aqua.brown, x: 0.56, y: 0.54, w: 0.68, h: 0.36),
        ArtPart(.pill, Aqua.pale, x: 0.36, y: 0.54, w: 0.05, h: 0.26),
        ArtPart(.pill, Aqua.pale, x: 0.49, y: 0.54, w: 0.05, h: 0.33),
        ArtPart(.pill, Aqua.pale, x: 0.63, y: 0.54, w: 0.05, h: 0.32),
        ArtPart.eye(x: 0.78, y: 0.5, size: 0.1),
    ]

    /// 飛魚：細長的身體，一對大翅膀，分叉的尾巴。
    private static let flyingfish: [ArtPart] = [
        ArtPart(.wedge, Aqua.sky, x: 0.1, y: 0.48, w: 0.12, h: 0.26, turn: -40),
        ArtPart(.wedge, Aqua.sky, x: 0.1, y: 0.7, w: 0.12, h: 0.26, turn: 220),
        ArtPart(.wedge, Aqua.silver, x: 0.36, y: 0.32, w: 0.24, h: 0.54, turn: -35),
        ArtPart(.wedge, Aqua.sky, x: 0.54, y: 0.3, w: 0.24, h: 0.54, turn: -18),
        ArtPart(.pill, Aqua.navy, x: 0.56, y: 0.59, w: 0.8, h: 0.2),
        ArtPart(.pill, Aqua.silver, x: 0.58, y: 0.65, w: 0.66, h: 0.07),
        ArtPart.eye(x: 0.85, y: 0.57, size: 0.09),
    ]

    // MARK: - 固定缸

    /// 海葵：一根一根的觸手，黏在石頭上。
    private static let anemone: [ArtPart] = [
        ArtPart(.pill, Aqua.pink, x: 0.2, y: 0.46, w: 0.12, h: 0.5, turn: -28),
        ArtPart(.pill, Aqua.pink, x: 0.8, y: 0.46, w: 0.12, h: 0.5, turn: 28),
        ArtPart(.pill, Aqua.pink, x: 0.35, y: 0.38, w: 0.12, h: 0.56, turn: -12),
        ArtPart(.pill, Aqua.pink, x: 0.65, y: 0.38, w: 0.12, h: 0.56, turn: 12),
        ArtPart(.pill, Aqua.pink, x: 0.5, y: 0.35, w: 0.12, h: 0.58),
        ArtPart(.oval, Aqua.purple, x: 0.1, y: 0.27, w: 0.12, h: 0.12),
        ArtPart(.oval, Aqua.purple, x: 0.9, y: 0.27, w: 0.12, h: 0.12),
        ArtPart(.oval, Aqua.purple, x: 0.3, y: 0.15, w: 0.12, h: 0.12),
        ArtPart(.oval, Aqua.purple, x: 0.7, y: 0.15, w: 0.12, h: 0.12),
        ArtPart(.oval, Aqua.purple, x: 0.5, y: 0.11, w: 0.12, h: 0.12),
        ArtPart(.block, Aqua.coral, x: 0.5, y: 0.74, w: 0.46, h: 0.28),
        ArtPart(.dome, Aqua.stone, x: 0.5, y: 0.9, w: 0.72, h: 0.16),
    ]

    /// 寄居蟹：背著螺旋的殼，前面一隻大螯。
    private static let hermitCrab: [ArtPart] = [
        ArtPart(.pill, Aqua.coral, x: 0.56, y: 0.84, w: 0.06, h: 0.24, turn: 20),
        ArtPart(.pill, Aqua.coral, x: 0.68, y: 0.84, w: 0.06, h: 0.24, turn: 5),
        ArtPart(.pill, Aqua.coral, x: 0.78, y: 0.83, w: 0.06, h: 0.24, turn: -15),
        ArtPart(.pill, Aqua.coral, x: 0.72, y: 0.46, w: 0.04, h: 0.2),
        ArtPart(.pill, Aqua.coral, x: 0.82, y: 0.46, w: 0.04, h: 0.2, turn: 10),
        ArtPart(.oval, Aqua.coral, x: 0.7, y: 0.67, w: 0.4, h: 0.28),
        ArtPart(.oval, Aqua.coral, x: 0.89, y: 0.74, w: 0.2, h: 0.26, turn: -20),
        ArtPart(.oval, Aqua.sand, x: 0.36, y: 0.5, w: 0.62, h: 0.62),
        ArtPart(.oval, Aqua.brown, x: 0.36, y: 0.5, w: 0.44, h: 0.44),
        ArtPart(.oval, Aqua.sand, x: 0.38, y: 0.5, w: 0.32, h: 0.32),
        ArtPart(.oval, Aqua.brown, x: 0.39, y: 0.5, w: 0.16, h: 0.16),
        ArtPart.eye(x: 0.72, y: 0.36, size: 0.1),
        ArtPart.eye(x: 0.84, y: 0.36, size: 0.1),
    ]

    /// 海星：五隻腳，身上有點點。
    private static let starfish: [ArtPart] = [
        ArtPart(.star, Aqua.orange, x: 0.5, y: 0.53, w: 0.98, h: 0.98),
        ArtPart(.oval, Aqua.yellow, x: 0.5, y: 0.2, w: 0.07, h: 0.07),
        ArtPart(.oval, Aqua.yellow, x: 0.2, y: 0.43, w: 0.07, h: 0.07),
        ArtPart(.oval, Aqua.yellow, x: 0.8, y: 0.43, w: 0.07, h: 0.07),
        ArtPart(.oval, Aqua.yellow, x: 0.32, y: 0.78, w: 0.07, h: 0.07),
        ArtPart(.oval, Aqua.yellow, x: 0.68, y: 0.78, w: 0.07, h: 0.07),
        ArtPart.eye(x: 0.42, y: 0.5, size: 0.1),
        ArtPart.eye(x: 0.58, y: 0.5, size: 0.1),
    ]

    // MARK: - 儲蓄深海

    /// 燈籠魚：大眼睛，肚子上一排會亮的點。
    private static let lanternfish: [ArtPart] = [
        ArtPart(.wedge, Aqua.navy, x: 0.14, y: 0.5, w: 0.36, h: 0.22, turn: 90),
        ArtPart(.oval, Aqua.navy, x: 0.56, y: 0.5, w: 0.72, h: 0.4),
        ArtPart(.oval, Aqua.glow, x: 0.34, y: 0.58, w: 0.07, h: 0.07),
        ArtPart(.oval, Aqua.glow, x: 0.46, y: 0.62, w: 0.07, h: 0.07),
        ArtPart(.oval, Aqua.glow, x: 0.58, y: 0.63, w: 0.07, h: 0.07),
        ArtPart(.oval, Aqua.glow, x: 0.7, y: 0.61, w: 0.07, h: 0.07),
        ArtPart.eye(x: 0.76, y: 0.44, size: 0.18),
    ]

    /// 鮟鱇魚：頭上一盞燈，大嘴巴和尖牙。
    private static let anglerfish: [ArtPart] = [
        ArtPart(.pill, Aqua.brown, x: 0.64, y: 0.22, w: 0.04, h: 0.26, turn: 20),
        ArtPart(.pill, Aqua.brown, x: 0.77, y: 0.12, w: 0.2, h: 0.04, turn: 15),
        ArtPart(.oval, Aqua.glow, x: 0.88, y: 0.17, w: 0.15, h: 0.15),
        ArtPart(.wedge, Aqua.brown, x: 0.11, y: 0.58, w: 0.34, h: 0.2, turn: 90),
        ArtPart(.oval, Aqua.brown, x: 0.54, y: 0.6, w: 0.76, h: 0.62),
        ArtPart(.oval, Aqua.ink, x: 0.74, y: 0.69, w: 0.36, h: 0.24),
        ArtPart(.wedge, Aqua.pale, x: 0.65, y: 0.64, w: 0.07, h: 0.1, turn: 180),
        ArtPart(.wedge, Aqua.pale, x: 0.75, y: 0.63, w: 0.07, h: 0.1, turn: 180),
        ArtPart(.wedge, Aqua.pale, x: 0.7, y: 0.75, w: 0.07, h: 0.1),
        ArtPart(.wedge, Aqua.pale, x: 0.8, y: 0.74, w: 0.07, h: 0.1),
        ArtPart.eye(x: 0.62, y: 0.46, size: 0.13),
    ]

    /// 皇帶魚：很長的銀色帶子，背上一整條紅鰭，頭上紅色的冠。
    private static let oarfish: [ArtPart] = [
        ArtPart(.pill, Aqua.coral, x: 0.2, y: 0.5, w: 0.34, h: 0.12, turn: 18),
        ArtPart(.pill, Aqua.coral, x: 0.48, y: 0.5, w: 0.38, h: 0.12, turn: -18),
        ArtPart(.pill, Aqua.coral, x: 0.77, y: 0.45, w: 0.38, h: 0.12, turn: 8),
        ArtPart(.pill, Aqua.coral, x: 0.86, y: 0.28, w: 0.04, h: 0.34, turn: -22),
        ArtPart(.pill, Aqua.coral, x: 0.78, y: 0.29, w: 0.04, h: 0.3, turn: -38),
        ArtPart(.pill, Aqua.silver, x: 0.2, y: 0.56, w: 0.36, h: 0.13, turn: 18),
        ArtPart(.pill, Aqua.silver, x: 0.48, y: 0.56, w: 0.4, h: 0.14, turn: -18),
        ArtPart(.pill, Aqua.silver, x: 0.77, y: 0.51, w: 0.42, h: 0.15, turn: 8),
        ArtPart.eye(x: 0.89, y: 0.51, size: 0.08),
    ]

    // MARK: - 造景（貼齊下緣）

    private static let seagrass: [ArtPart] = [
        ArtPart(.pill, Aqua.green, x: 0.3, y: 0.68, w: 0.1, h: 0.6, turn: -14),
        ArtPart(.pill, Aqua.lime, x: 0.44, y: 0.56, w: 0.1, h: 0.84, turn: -4),
        ArtPart(.pill, Aqua.green, x: 0.58, y: 0.61, w: 0.1, h: 0.74, turn: 6),
        ArtPart(.pill, Aqua.lime, x: 0.72, y: 0.7, w: 0.1, h: 0.56, turn: 16),
    ]

    private static let stone: [ArtPart] = [
        ArtPart(.dome, Aqua.stone, x: 0.4, y: 0.75, w: 0.68, h: 0.48),
        ArtPart(.dome, Aqua.silver, x: 0.75, y: 0.85, w: 0.42, h: 0.28),
        ArtPart(.oval, Aqua.silver, x: 0.32, y: 0.66, w: 0.16, h: 0.08, turn: -20),
    ]

    private static let shell: [ArtPart] = [
        ArtPart(.block, Aqua.coral, x: 0.5, y: 0.9, w: 0.32, h: 0.18),
        ArtPart(.dome, Aqua.pink, x: 0.5, y: 0.6, w: 0.84, h: 0.56),
        ArtPart(.pill, Aqua.pale, x: 0.3, y: 0.68, w: 0.035, h: 0.36, turn: -32),
        ArtPart(.pill, Aqua.pale, x: 0.4, y: 0.64, w: 0.035, h: 0.42, turn: -14),
        ArtPart(.pill, Aqua.pale, x: 0.5, y: 0.63, w: 0.035, h: 0.44),
        ArtPart(.pill, Aqua.pale, x: 0.6, y: 0.64, w: 0.035, h: 0.42, turn: 14),
        ArtPart(.pill, Aqua.pale, x: 0.7, y: 0.68, w: 0.035, h: 0.36, turn: 32),
    ]

    private static let coral: [ArtPart] = [
        ArtPart(.pill, Aqua.coral, x: 0.5, y: 0.62, w: 0.13, h: 0.74),
        ArtPart(.pill, Aqua.coral, x: 0.34, y: 0.54, w: 0.11, h: 0.46, turn: -42),
        ArtPart(.pill, Aqua.coral, x: 0.67, y: 0.46, w: 0.11, h: 0.46, turn: 42),
        ArtPart(.pill, Aqua.coral, x: 0.2, y: 0.32, w: 0.1, h: 0.28),
        ArtPart(.pill, Aqua.coral, x: 0.82, y: 0.24, w: 0.1, h: 0.28),
        ArtPart(.dome, Aqua.stone, x: 0.5, y: 0.93, w: 0.56, h: 0.14),
    ]

    private static let bubbleStone: [ArtPart] = [
        ArtPart(.oval, Aqua.sky, x: 0.42, y: 0.5, w: 0.16, h: 0.16),
        ArtPart(.oval, Aqua.sky, x: 0.6, y: 0.36, w: 0.13, h: 0.13),
        ArtPart(.oval, Aqua.sky, x: 0.46, y: 0.2, w: 0.1, h: 0.1),
        ArtPart(.oval, Aqua.sky, x: 0.62, y: 0.08, w: 0.08, h: 0.08),
        ArtPart(.dome, Aqua.stone, x: 0.5, y: 0.81, w: 0.7, h: 0.36),
        ArtPart(.oval, Aqua.ink, x: 0.4, y: 0.8, w: 0.07, h: 0.07),
        ArtPart(.oval, Aqua.ink, x: 0.54, y: 0.75, w: 0.07, h: 0.07),
        ArtPart(.oval, Aqua.ink, x: 0.64, y: 0.87, w: 0.07, h: 0.07),
    ]

    private static let kelpForest: [ArtPart] = [
        ArtPart(.pill, Aqua.kelp, x: 0.22, y: 0.56, w: 0.07, h: 0.88),
        ArtPart(.pill, Aqua.kelp, x: 0.5, y: 0.51, w: 0.07, h: 0.98),
        ArtPart(.pill, Aqua.kelp, x: 0.78, y: 0.6, w: 0.07, h: 0.8),
        ArtPart(.oval, Aqua.kelp, x: 0.32, y: 0.3, w: 0.24, h: 0.1, turn: -30),
        ArtPart(.oval, Aqua.kelp, x: 0.12, y: 0.5, w: 0.24, h: 0.1, turn: 30),
        ArtPart(.oval, Aqua.kelp, x: 0.32, y: 0.72, w: 0.24, h: 0.1, turn: -30),
        ArtPart(.oval, Aqua.kelp, x: 0.61, y: 0.2, w: 0.24, h: 0.1, turn: -30),
        ArtPart(.oval, Aqua.kelp, x: 0.61, y: 0.56, w: 0.24, h: 0.1, turn: -30),
        ArtPart(.oval, Aqua.kelp, x: 0.68, y: 0.4, w: 0.24, h: 0.1, turn: 30),
        ArtPart(.oval, Aqua.kelp, x: 0.88, y: 0.66, w: 0.24, h: 0.1, turn: -30),
    ]

    private static let shipwreck: [ArtPart] = [
        ArtPart(.pill, Aqua.brown, x: 0.47, y: 0.36, w: 0.05, h: 0.66, turn: 10),
        ArtPart(.wedge, Aqua.sand, x: 0.67, y: 0.36, w: 0.26, h: 0.34, turn: 14),
        ArtPart(.dome, Aqua.brown, x: 0.5, y: 0.78, w: 0.94, h: 0.38, turn: 172),
        ArtPart(.pill, Aqua.sand, x: 0.5, y: 0.61, w: 0.92, h: 0.06, turn: -8),
        ArtPart(.oval, Aqua.ink, x: 0.34, y: 0.77, w: 0.1, h: 0.1),
        ArtPart(.oval, Aqua.ink, x: 0.54, y: 0.75, w: 0.1, h: 0.1),
        ArtPart(.oval, Aqua.sand, x: 0.5, y: 0.97, w: 0.8, h: 0.06),
    ]

    private static let lighthouse: [ArtPart] = [
        ArtPart(.wedge, Aqua.glow, x: 0.78, y: 0.23, w: 0.24, h: 0.34, turn: -90),
        ArtPart(.wedge, Aqua.coral, x: 0.5, y: 0.08, w: 0.32, h: 0.16),
        ArtPart(.block, Aqua.glow, x: 0.5, y: 0.23, w: 0.2, h: 0.14),
        ArtPart(.block, Aqua.coral, x: 0.5, y: 0.38, w: 0.28, h: 0.17),
        ArtPart(.block, Aqua.silver, x: 0.5, y: 0.54, w: 0.32, h: 0.17),
        ArtPart(.block, Aqua.coral, x: 0.5, y: 0.7, w: 0.36, h: 0.17),
        ArtPart(.block, Aqua.silver, x: 0.5, y: 0.85, w: 0.4, h: 0.16),
        ArtPart(.dome, Aqua.stone, x: 0.5, y: 0.93, w: 0.76, h: 0.14),
    ]
}
