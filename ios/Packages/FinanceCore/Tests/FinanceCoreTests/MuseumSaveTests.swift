import XCTest
@testable import FinanceCore

/// 經營水族館的進度放在 AquariumState 裡一起存。
final class MuseumSaveTests: XCTestCase {
    private func old() -> AquariumState {
        var state = AquariumState()
        state.startedOn = "2026-11-01"
        state.pearlsEarned = 35
        state.settled = ["D03": "2026-12-01"]
        return state
    }

    /// 把存檔 JSON 的 museum 換成別的東西再讀回來。
    private func reread(_ state: AquariumState, museum: Any?) throws -> AquariumState {
        let data = try JSONEncoder().encode(state)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        json["museum"] = museum
        return try JSONDecoder().decode(AquariumState.self, from: JSONSerialization.data(withJSONObject: json))
    }

    func testOldSaveHasNoMuseumYet() throws {
        let read = try reread(old(), museum: nil)
        XCTAssertNil(read.museum, "舊存檔還沒換過")
        XCTAssertEqual(read, old(), "其他進度一樣")
    }

    func testMuseumIsSavedAndNotConvertedTwice() throws {
        var state = old()
        state.museum = MuseumUpgrade.museum(state.museum, from: state, on: "2026-12-23")
        XCTAssertEqual(state.museum?.tickets, 55, "35 顆珍珠加開館送的 20 張")
        XCTAssertTrue(MuseumRules.build(.food, at: 1, state: &state.museum!), "開館就蓋得起第二缸")

        var read = try JSONDecoder().decode(AquariumState.self, from: JSONEncoder().encode(state))
        XCTAssertEqual(read, state, "存了再讀要一樣")
        read.museum = MuseumUpgrade.museum(read.museum, from: read, on: "2026-12-24")
        XCTAssertEqual(read.museum, state.museum, "第二天打開不會再換一次珍珠")
    }

    /// 造景還不能放的那一版存的館：沒有 decorStock，缸裡也沒有 decor。
    func testMuseumSavedBeforeDecor() throws {
        var state = old()
        state.decor = ["G02": "2026-12-01", "G07": "2026-12-02"]
        state.museum = MuseumUpgrade.convert(state, on: "2026-12-23")
        let data = try JSONEncoder().encode(state)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        var museum = try XCTUnwrap(json["museum"] as? [String: Any])
        XCTAssertNotNil(museum.removeValue(forKey: "decorStock"))
        var sites = try XCTUnwrap(museum["sites"] as? [Any])
        var tank = try XCTUnwrap(sites[0] as? [String: Any])
        XCTAssertNotNil(tank.removeValue(forKey: "decor"))
        sites[0] = tank
        museum["sites"] = sites

        var read = try reread(state, museum: museum)
        XCTAssertEqual(read, state, "讀出來跟新換的一樣")
        XCTAssertEqual(read.museum?.decorStock, ["G02": 1])
        XCTAssertEqual(read.museum?.freeShips, 1)

        // 放出去、存起來再讀，不會又多一個。
        XCTAssertTrue(MuseumRules.addDecor("G02", to: 0, state: &read.museum!))
        let again = try JSONDecoder().decode(AquariumState.self, from: JSONEncoder().encode(read))
        XCTAssertEqual(again, read)
        XCTAssertEqual(again.museum?.decorStock, [:])
    }

    func testBrokenMuseumKeepsOtherProgress() throws {
        var state = old()
        state.museum = MuseumUpgrade.convert(state, on: "2026-12-23")
        let read = try reread(state, museum: "壞掉")
        XCTAssertNil(read.museum, "讀壞了當作還沒換")
        XCTAssertEqual(read, old(), "珍珠和魚不能跟著不見")
    }
}
