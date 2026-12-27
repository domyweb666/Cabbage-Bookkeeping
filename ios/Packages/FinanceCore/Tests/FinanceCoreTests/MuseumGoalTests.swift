@testable import FinanceCore
import XCTest

/// 自選材料不自動補的付法，和下一個目標。
final class MuseumGoalTests: XCTestCase {
    /// 設計稿今天卡上的那個情境。
    private func sample() -> MuseumState {
        var state = MuseumState(openedOn: "2026-12-23")
        state.mats = MuseumMats(food: 4, ride: 3, fun: 1, shop: 2)
        state.free = 2
        state.tickets = 240
        return state
    }

    /// 開了 halls 個館，每個缸位都修好了。
    private func full(halls: Int) -> MuseumState {
        var state = MuseumState(openedOn: "2026-12-23")
        state.halls = halls
        state.sites = (0..<halls * 6).map { MuseumTank(kind: .food, hall: $0 / 6) }
        return state
    }

    // MARK: 付材料

    func testPaymentWithoutFillingUsesOnlyTheSameKind() {
        let plan = MuseumRules.payment(6, of: .food, from: sample(), fills: false)
        XCTAssertEqual(plan.use, MuseumMats(food: 4), "別種不拿去換")
        XCTAssertEqual(plan.free, 0, "自選不自動扣")
        XCTAssertEqual(plan.short, 2, "缺的都算差的")
        XCTAssertEqual(MuseumRules.payment(4, of: .food, from: sample(), fills: false).short, 0, "同一種夠就付得起")
    }

    func testPaymentFillsByDefault() {
        let plan = MuseumRules.payment(6, of: .food, from: sample())
        XCTAssertEqual(plan, MuseumRules.payment(6, of: .food, from: sample(), fills: true), "沒說就跟以前一樣會補")
        XCTAssertEqual(plan.use, MuseumMats(food: 4))
        XCTAssertEqual(plan.free, 2)
        XCTAssertEqual(plan.short, 0)
    }

    func testOpeningHallTakesAnythingEitherWay() {
        let plan = MuseumRules.payment(12, of: nil, from: sample(), fills: false)
        XCTAssertEqual(plan, MuseumRules.payment(12, of: nil, from: sample()))
        XCTAssertEqual(plan.free, 2)
        XCTAssertEqual(plan.short, 0)
    }

    func testBuildWithoutFilling() {
        var state = sample()
        XCTAssertFalse(MuseumRules.build(.food, at: 1, state: &state, fills: false))
        XCTAssertEqual(state, sample(), "蓋不成什麼都不動")
        XCTAssertTrue(MuseumRules.build(.food, at: 1, state: &state), "玩家選了要補才蓋得起")
        XCTAssertEqual(state.free, 0)

        state = sample()
        state.mats.food = 6
        XCTAssertTrue(MuseumRules.build(.food, at: 1, state: &state, fills: false))
        XCTAssertEqual(state.mats.food, 0)
        XCTAssertEqual(state.free, 2, "自選還在")
        XCTAssertEqual(state.tickets, 230)
    }

    func testUpgradeWithoutFilling() {
        var state = sample()
        state.mats.food = 7
        let saved = state
        XCTAssertFalse(MuseumRules.upgrade(at: 0, state: &state, fills: false))
        XCTAssertEqual(state, saved, "差一份就不動")
        XCTAssertTrue(MuseumRules.upgrade(at: 0, state: &state))
        XCTAssertEqual(state.free, 1, "補了一份")

        state = saved
        state.mats.food = 8
        XCTAssertTrue(MuseumRules.upgrade(at: 0, state: &state, fills: false))
        XCTAssertEqual(state.free, 2)
        XCTAssertEqual(state.tank(at: 0)?.level, 1)
    }

    // MARK: 下一個目標

    func testGoalIsTheTankMissingLeast() {
        let goal = MuseumGoal.next(sample())
        XCTAssertEqual(goal, .build(kind: .food, site: 1, shortMaterials: 2, shortTickets: 0), "有 2 份自選也不算進去")
        XCTAssertFalse(goal.isReady)
    }

    func testGoalTieTakesTheFirstKind() {
        var state = sample()
        state.mats = MuseumMats(food: 1, ride: 3, fun: 3, shop: 0)
        XCTAssertEqual(MuseumGoal.next(state), .build(kind: .ride, site: 1, shortMaterials: 3, shortTickets: 0))
    }

    func testGoalReadyCountsWaitingTickets() {
        var state = sample()
        state.mats.food = 6
        XCTAssertTrue(MuseumGoal.next(state).isReady)
        state.tickets = 3
        XCTAssertEqual(MuseumGoal.next(state), .build(kind: .food, site: 1, shortMaterials: 0, shortTickets: 7))
        XCTAssertFalse(MuseumGoal.next(state).isReady, "門票不夠也不算好了")
        state.sites[0]?.due = 7
        XCTAssertTrue(MuseumGoal.next(state).isReady, "等著收的門票也算有")
    }

    func testGoalOpensNextHallWhenFull() {
        var state = full(halls: 1)
        state.tickets = 100
        XCTAssertEqual(
            MuseumGoal.next(state), .openHall(hall: 1, shortStars: 2, shortTickets: 200), "開館看星等和門票，不看材料"
        )
        XCTAssertFalse(MuseumGoal.next(state).isReady)
        state.sites[2]?.due = 200
        XCTAssertEqual(MuseumGoal.next(state), .openHall(hall: 1, shortStars: 2, shortTickets: 0), "等著收的門票也算有")
        XCTAssertFalse(MuseumGoal.next(state).isReady, "星等不夠還是不能開")
        // 3 星：6 缸、人氣 100、還 4 期。
        for site in 0..<6 {
            state.sites[site]?.level = 2
            state.sites[site]?.fish = ["D04", "D04"]
        }
        state.paid = 4
        XCTAssertEqual(MuseumTakeover.stars(state), 3)
        XCTAssertEqual(MuseumGoal.next(state), .openHall(hall: 1, shortStars: 0, shortTickets: 0))
        XCTAssertTrue(MuseumGoal.next(state).isReady)
    }

    func testGoalIsDoneWhenEverythingIsBuilt() {
        var state = full(halls: 5)
        XCTAssertEqual(MuseumGoal.next(state), .done)
        XCTAssertFalse(MuseumGoal.next(state).isReady, "沒有目標就沒有東西可以按")
        state.sites[29] = nil
        XCTAssertEqual(
            MuseumGoal.next(state), .build(kind: .food, site: 29, shortMaterials: 6, shortTickets: 2480),
            "還有壞掉的缸就先修缸"
        )
    }
}
