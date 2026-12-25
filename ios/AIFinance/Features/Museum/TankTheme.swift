import Foundation
import Observation

/// 魚缸主題：整個館的魚缸一起換一種樣子。原本那一種誰都能用，其他的要完整版。
enum TankTheme: String, CaseIterable, Identifiable {
    case original
    case glow

    var id: String { rawValue }

    var name: String {
        switch self {
        case .original: Words.TankTheme.original
        case .glow: Words.TankTheme.glow
        }
    }

    var needsFull: Bool { self != .original }

    /// 畫的人要的那組數字。原本是 nil：畫法什麼都不改。
    var skin: MuseumSkin? {
        switch self {
        case .original: nil
        case .glow: MuseumSkin.glow
        }
    }
}

/// 現在選哪一個主題。整個 App 只有這一份，畫面讀 `active` 會跟著變。
///
/// 選過的存在手機上。退款後 `active` 回到原本，但選過哪個還記得，買回來就自己恢復。
/// 畫面測試不存；Debug 版帶 `-tankTheme glow` 一打開就是選了夜光（還是要 `-fullVersion` 才看得到）。
@MainActor
@Observable
final class TankThemeChoice {
    static let shared = TankThemeChoice()

    private static let memoryKey = "tankTheme.picked"

    /// 選過哪一個，不管現在有沒有完整版。
    private(set) var picked: TankTheme

    @ObservationIgnored private let memory: UserDefaults?

    /// 現在真的用哪一個。
    var active: TankTheme {
        picked.needsFull && !FullVersion.shared.isUnlocked ? .original : picked
    }

    private init() {
        #if DEBUG
        let isTest = AppConfig.current.inMemory || AppConfig.current.wipe
        let memory: UserDefaults? = isTest ? nil : .standard
        #else
        let memory: UserDefaults? = .standard
        #endif
        self.memory = memory
        let stored = memory?.string(forKey: Self.memoryKey).flatMap(TankTheme.init(rawValue:)) ?? .original
        #if DEBUG
        picked = Self.asked(ProcessInfo.processInfo.arguments) ?? stored
        #else
        picked = stored
        #endif
    }

    #if DEBUG
    private static func asked(_ arguments: [String]) -> TankTheme? {
        guard let i = arguments.firstIndex(of: "-tankTheme"), i + 1 < arguments.count else { return nil }
        return TankTheme(rawValue: arguments[i + 1])
    }
    #endif

    func pick(_ theme: TankTheme) {
        picked = theme
        memory?.set(theme.rawValue, forKey: Self.memoryKey)
    }
}
