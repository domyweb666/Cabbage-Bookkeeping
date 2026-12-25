import Foundation

// 存錢存到了送一條魚（多米 2026-12-25）。免費版也拿得到，魚不賣。
// 送的是深海館的三種：平常要開到最後一館才買得到，圖和名字都是現成的。
// 送進「收起來的魚」，放進缸不用門票，跟買來的一模一樣（照算人氣、照占格子）。

extension MuseumRules {
    /// 第 1、2、3 次存到各送哪一種：皇帶魚、鮟鱇魚、燈籠魚。之後每次都是燈籠魚。
    /// 大的只送一次：訂很小的金額一直存到，也只多拿小魚。
    public static let savingsFish = ["S03", "S02", "S01"]

    /// 已經送過 given 次，下一次送哪一種。
    public static func savingsFish(after given: Int) -> String {
        savingsFish[min(max(given, 0), savingsFish.count - 1)]
    }

    /// reached 是現在存到了的目標。沒送過的各送一條，回傳這次送的魚（照 reached 的順序）。
    /// 送過的記在 state.gifted：同一個目標改金額、掉下去又存回來，都不會再送。
    @discardableResult
    public static func giveSavingsFish(_ state: inout MuseumState, reached: [UUID]) -> [String] {
        var fish: [String] = []
        for goal in reached where !state.gifted.contains(goal.uuidString) {
            let next = savingsFish(after: state.gifted.count)
            state.gifted.append(goal.uuidString)
            state.store.append(next)
            fish.append(next)
        }
        return fish
    }

    /// 這些存到了的目標裡，還有沒有沒送過的。先問這個，沒有就不用動存檔。
    public static func owesSavingsFish(_ state: MuseumState, reached: [UUID]) -> Bool {
        reached.contains { !state.gifted.contains($0.uuidString) }
    }
}
