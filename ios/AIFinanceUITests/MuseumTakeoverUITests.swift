import XCTest

/// 接手水族館：前館長的信、舊玩家的說明、欠款和還款、星等還差什麼、裝修、開館看星等。
/// 示範資料平常不出信（免得每條測試都要先按掉），要看信的帶 -museumIntro。
/// 從珍珠版換過來「先出改版說明、再出信」在 MuseumFlowTests.testWelcomeShowsOnce。
/// 共用的小工具在 MuseumUITestCase.swift，這裡只加星等視窗的開和關。
final class MuseumTakeoverUITests: MuseumUITestCase {
    private let intro = ["-museumIntro"]

    /// 按館上面那顆「幾星」，等視窗出來。
    private func openStars() {
        enterMuseum()
        tap("museum-stars", opens: "museum-stars-close")
    }

    /// 收掉星等的視窗，回到館。
    private func closeStars() {
        tapAway("museum-stars-close")
        XCTAssertTrue(any("museum-tickets").waitForExistence(timeout: patience))
    }

    // MARK: - 一打開

    /// 新玩家先看到信，按「我來接手」才開始；離開館再回來也不再出現。
    func testLetterShowsOnce() {
        launch("start", extra: intro, landmark: "museum-letter-title")
        XCTAssertTrue(any("museum-letter-title").waitForExistence(timeout: patience), "新玩家要先看到信")
        XCTAssertTrue(text("新館長你好").exists, "信的開頭")
        XCTAssertTrue(text("還欠 600 張門票").exists, "信裡要說欠多少")
        XCTAssertTrue(text("前館長 留").exists, "信的署名")
        XCTAssertFalse(any("museum-veteran-title").exists, "新玩家看的是信，不是舊玩家說明")
        XCTAssertTrue(any("museum-building").exists, "信上面有館的樣子")
        tapAway("museum-letter-go")
        XCTAssertTrue(any("museum-tickets").waitForExistence(timeout: patience), "按了就看得到館")

        backToHome()
        enterMuseum()
        XCTAssertFalse(any("museum-letter-title").waitForExistence(timeout: 10), "看過就不再出現")
    }

    /// 舊玩家看到的是簡短說明；關掉後珊瑚館還在，門票沒有因為說明變少，欠款從第 1 期開始。
    func testVeteranSeesNoteAndKeepsEverything() throws {
        launch("veteran", extra: intro, landmark: "museum-veteran-title")
        XCTAssertTrue(any("museum-veteran-title").waitForExistence(timeout: patience), "舊玩家要看到說明")
        XCTAssertFalse(any("museum-letter-title").exists, "舊玩家不看信")
        XCTAssertTrue(text("都還在").exists, "要說東西都還在")
        tapAway("museum-veteran-go")

        let tickets = try readNumber("museum-tickets")
        XCTAssertFalse(label("museum-hall-1").contains("還沒開"), "開過的珊瑚館照樣開著")
        tap("museum-hall-1", opens: "museum-site-6")
        backToHome()
        enterMuseum()
        XCTAssertFalse(any("museum-veteran-title").waitForExistence(timeout: 10), "看過就不再出現")
        expect("museum-tickets", tickets, "門票數字沒變")

        openStars()
        XCTAssertTrue(wait("museum-debt-progress", contains: "還了 0"), "欠款一期都還沒還")
    }

    // MARK: - 欠款

    /// 第 1 期 30 張：還了門票少 30、「招牌」亮、按鈕換成等下週。
    func testPayFirstTerm() throws {
        launch("veteran")
        enterMuseum()
        // 只認手上的門票，等著收的先收。
        collectIfDue()
        let before = try readNumber("museum-tickets")
        openStars()
        XCTAssertTrue(wait("museum-debt-progress", contains: "還了 0"), "從第 1 期開始")
        XCTAssertFalse(label("museum-piece-0").contains("亮了"), "招牌還沒亮")
        XCTAssertEqual(try readNumber("museum-debt-pay"), 30, "第 1 期 30 張")
        XCTAssertTrue(text("「招牌」就會亮").exists, "要說還了哪一塊會亮")
        XCTAssertTrue(any("museum-debt-pay").isEnabled, "門票夠就能還")
        tap("museum-debt-pay") { label("museum-debt-progress").contains("還了 1") }
        XCTAssertTrue(wait("museum-piece-0", contains: "亮了"), "還了第 1 期，招牌亮")
        XCTAssertFalse(label("museum-piece-1").contains("亮了"), "門口的燈還沒亮")
        XCTAssertTrue(any("museum-debt-wait").waitForExistence(timeout: patience), "這週的還過了，等下週")
        XCTAssertTrue(label("museum-debt-wait").contains("50"), "要說下一期幾張")
        XCTAssertFalse(any("museum-debt-pay").exists, "這週不能再還")
        closeStars()
        expect("museum-tickets", before - 30, "還款扣 30 張門票")
    }

    /// 門票不夠：按鈕不能按，寫還差幾張。
    func testCannotPayWhenShort() throws {
        launch("start")
        enterMuseum()
        let held = try readNumber("museum-tickets")
        openStars()
        XCTAssertLessThan(held, 30, "剛接手門票不到 30 張")
        XCTAssertFalse(any("museum-debt-pay").isEnabled, "門票不夠不能還")
        XCTAssertTrue(wait("museum-debt-pay", contains: "門票還差 \(30 - held) 張"), "按鈕寫還差幾張")
        XCTAssertTrue(text("不會被罰").exists, "要說晚還沒關係")
        XCTAssertFalse(any("museum-refit-carpet").exists, "欠款沒還完，沒有裝修")
        closeStars()
        expect("museum-tickets", held, "沒還成，門票不變")
    }

    // MARK: - 星等

    /// 星等卡列出升下一顆星的條件，每一條說夠了沒。
    func testStarNeedsAreListed() {
        launch("mid")
        openStars()
        reach("museum-need-paid")
        XCTAssertTrue(label("museum-needs-title").contains("星還差"), "要說升幾星還差什麼")
        for key in ["tanks", "popularity", "paid"] {
            let said = label("museum-need-\(key)")
            XCTAssertTrue(said.hasSuffix("夠了") || said.hasSuffix("還沒夠"), "\(key) 要說夠了沒，現在念「\(said)」")
        }
        XCTAssertTrue(label("museum-stars").contains("星水族館"), "館上面看得到幾星")
        closeStars()

        // 欠款還完的人：還款那一條打勾，升 5 星多一條裝修。
        launch("rich")
        openStars()
        reach("museum-need-refits")
        XCTAssertTrue(wait("museum-need-paid", contains: "，夠了"), "欠款還完，那一條要打勾")
        XCTAssertTrue(label("museum-need-refits").contains("裝修"), "升 5 星要做裝修")
        XCTAssertTrue(wait("museum-debt-progress", contains: "還了 6"), "六期都還了")
        XCTAssertTrue(wait("museum-piece-5", contains: "亮了"), "屋頂也亮了")
    }

    // MARK: - 裝修

    /// 欠款還完才有裝修：做新地毯門票少 200，那一項寫做好了。
    func testRefitCarpet() throws {
        launch("rich")
        enterMuseum()
        collectIfDue()
        let before = try readNumber("museum-tickets")
        openStars()
        reach("museum-refit-carpet")
        let price = try readNumber("museum-refit-carpet")
        XCTAssertEqual(price, 200, "新地毯 200 張")
        XCTAssertTrue(any("museum-refit-carpet").isEnabled, "門票夠就能做")
        tap("museum-refit-carpet") { any("museum-refit-carpet-done").exists }
        XCTAssertTrue(wait("museum-refit-carpet-done", contains: "做好了"))
        XCTAssertFalse(any("museum-refit-carpet").exists, "同一項只做一次")
        XCTAssertTrue(any("museum-refit-lamp").exists, "別的還能做")
        closeStars()
        expect("museum-tickets", before - price, "裝修扣門票")
    }

    // MARK: - 開館

    /// 1 星的舊玩家選洄游館：不能按，寫要 4 星。夠星的在 MuseumFlowTests.testOpenThirdHall。
    func testOpenHallNeedsStars() {
        launch("veteran")
        enterMuseum()
        tap("museum-hall-2", opens: "museum-open")
        XCTAssertFalse(any("museum-open").isEnabled, "星等不夠不能開")
        XCTAssertTrue(wait("museum-open", contains: "要 4 星"), "按鈕寫要幾星")
        XCTAssertTrue(wait("museum-open-stars", contains: "現在 1 星，要 4 星"), "要寫現在幾星、要幾星")
        XCTAssertEqual(numbers(in: label("museum-open-tickets")).last, 1000, "洄游館要 1000 張")
    }
}
