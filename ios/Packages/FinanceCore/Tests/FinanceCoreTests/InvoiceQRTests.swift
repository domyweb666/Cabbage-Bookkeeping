@testable import FinanceCore
import XCTest

final class InvoiceQRTests: XCTestCase {
    /// 自己編的左邊 QR 碼：民國 115 年 11 月 20 日，銷售額 100（0x64）、總計額 110（0x6E）。
    private let fixed = "AB12345678" + "1151120" + "1234" + "00000064" + "0000006E"
        + "00000000" + "12345678" + "ABCDEFGHIJKLMNOPQRSTUVWX"

    func testFixedPartIs77Long() {
        XCTAssertEqual(fixed.count, 77)
    }

    func testReadsFixedFields() throws {
        let invoice = try XCTUnwrap(InvoiceQR.parse(fixed))
        XCTAssertEqual(invoice.number, "AB12345678")
        XCTAssertEqual(invoice.day, "2026-11-20", "民國 115 年是 2026 年")
        XCTAssertEqual(invoice.randomCode, "1234")
        XCTAssertEqual(invoice.salesAmount, 100)
        XCTAssertEqual(invoice.total, 110, "總計額是十六進位")
        XCTAssertEqual(invoice.buyerId, "00000000")
        XCTAssertEqual(invoice.sellerId, "12345678")
        XCTAssertTrue(invoice.items.isEmpty, "沒有冒號後面那段就沒有品項")
        XCTAssertNil(invoice.firstItemName)
    }

    func testReadsItemsInUTF8() throws {
        let text = fixed + ":**********:2:2:1:拿鐵:1:65:可頌:1:45"
        let invoice = try XCTUnwrap(InvoiceQR.parse(text))
        XCTAssertEqual(invoice.items.count, 2)
        XCTAssertEqual(invoice.firstItemName, "拿鐵")
        XCTAssertEqual(invoice.items[1], InvoiceQR.Item(name: "可頌", quantity: "1", unitPrice: "45"))
    }

    func testReadsItemsInBase64() throws {
        let encoded = Data("便當:1:120".utf8).base64EncodedString()
        let invoice = try XCTUnwrap(InvoiceQR.parse(fixed + ":**********:1:1:2:" + encoded))
        XCTAssertEqual(invoice.firstItemName, "便當")
        XCTAssertEqual(invoice.items.first?.unitPrice, "120")
    }

    func testItemsAreOptional() throws {
        let invoice = try XCTUnwrap(InvoiceQR.parse(fixed + ":**********:0:0:1"))
        XCTAssertTrue(invoice.items.isEmpty)
        XCTAssertEqual(invoice.total, 110, "品項讀不出來，金額照樣有")
        XCTAssertEqual(InvoiceQR.parse(fixed + ":亂碼")?.total, 110)
    }

    func testIgnoresTheRightCode() {
        XCTAssertNil(InvoiceQR.parse("**:拿鐵:1:65:可頌:1:45"), "右邊那個只有品名")
    }

    func testRejectsBrokenCodes() {
        XCTAssertNil(InvoiceQR.parse(""))
        XCTAssertNil(InvoiceQR.parse("https://example.com"))
        XCTAssertNil(InvoiceQR.parse(String(fixed.dropLast())), "少一碼")
        XCTAssertNil(InvoiceQR.parse("ab" + fixed.dropFirst(2)), "字軌要大寫英文")
        XCTAssertNil(InvoiceQR.parse("AB1234567X" + fixed.dropFirst(10)), "號碼要數字")
        XCTAssertNil(InvoiceQR.parse(fixed.replacingOccurrences(of: "00000064", with: "0000006G")), "金額不是十六進位")
    }

    func testRejectsDaysThatDoNotExist() {
        XCTAssertNil(InvoiceQR.parse(fixed.replacingOccurrences(of: "1151120", with: "1151131")), "11 月沒有 31 日")
        XCTAssertNil(InvoiceQR.parse(fixed.replacingOccurrences(of: "1151120", with: "1151320")), "沒有 13 月")
        XCTAssertEqual(InvoiceQR.westernDay("1130229"), "2024-02-29", "閏年")
        XCTAssertNil(InvoiceQR.westernDay("1140229"))
    }

    func testTrimsWhitespace() {
        XCTAssertEqual(InvoiceQR.parse(" \(fixed)\n")?.number, "AB12345678")
    }

    // MARK: - 讀不出來的原因

    private func failure(_ text: String) -> InvoiceQR.ReadError? {
        if case .failure(let error) = InvoiceQR.read(text) { return error }
        return nil
    }

    func testReadGivesTheSameAsParse() throws {
        XCTAssertEqual(try InvoiceQR.read(fixed).get(), InvoiceQR.parse(fixed))
    }

    func testRightCodeSaysSo() {
        XCTAssertEqual(failure("**口罩:1:210:牛奶:1:25"), .rightCode)
        XCTAssertEqual(failure(" **\n"), .rightCode, "前後空白不影響")
        XCTAssertTrue(InvoiceQR.isRightCode("**口罩:1:210"))
        XCTAssertFalse(InvoiceQR.isRightCode(fixed))
    }

    func testOtherCodesAreNotInvoices() {
        XCTAssertEqual(failure(""), .notInvoice)
        XCTAssertEqual(failure("https://example.com/a-very-long-path/that-goes-on-and-on-and-on-and-on-and-on-and-on"), .notInvoice)
        XCTAssertEqual(failure("ab" + fixed.dropFirst(2)), .notInvoice)
        XCTAssertEqual(failure("AB1234567X" + fixed.dropFirst(10)), .notInvoice)
        XCTAssertEqual(failure("ＡＢ" + fixed.dropFirst(2)), .notInvoice, "全形字母不算")
    }

    func testShortInvoiceIsTooShort() {
        XCTAssertEqual(failure(String(fixed.dropLast())), .tooShort)
        XCTAssertEqual(failure("AB12345678"), .tooShort)
        XCTAssertEqual(failure("AB1234567"), .notInvoice, "十碼都不到，看不出是不是發票")
    }

    func testBrokenHexIsBadAmount() {
        XCTAssertEqual(failure(fixed.replacingOccurrences(of: "00000064", with: "0000006G")), .badAmount)
        XCTAssertEqual(failure(fixed.replacingOccurrences(of: "0000006E", with: "000000 E")), .badAmount)
        XCTAssertEqual(failure(fixed.replacingOccurrences(of: "0000006E", with: "+000006E")), .badAmount, "不收正負號")
        XCTAssertEqual(failure(fixed.replacingOccurrences(of: "0000006E", with: "-000006E")), .badAmount)
    }

    func testLowercaseHexIsFine() {
        XCTAssertEqual(InvoiceQR.parse(fixed.replacingOccurrences(of: "0000006E", with: "0000006e"))?.total, 110)
    }

    func testBadDayIsBadDay() {
        XCTAssertEqual(failure(fixed.replacingOccurrences(of: "1151120", with: "1151131")), .badDay)
        XCTAssertEqual(failure(fixed.replacingOccurrences(of: "1151120", with: "1150020")), .badDay)
        XCTAssertEqual(failure(fixed.replacingOccurrences(of: "1151120", with: "115112A")), .badDay)
        XCTAssertEqual(failure(fixed.replacingOccurrences(of: "1151120", with: "0941120")), .badDay, "那時候還沒有電子發票")
        XCTAssertEqual(failure(fixed.replacingOccurrences(of: "1151120", with: "2026112")), .badDay, "寫成西元年")
    }

    func testBadRandomCodeOrSellerIsBadField() {
        XCTAssertEqual(failure(fixed.replacingOccurrences(of: "1234" + "00000064", with: "12X4" + "00000064")), .badField)
        XCTAssertEqual(failure(fixed.replacingOccurrences(of: "12345678" + "ABCD", with: "1234567X" + "ABCD")), .badField)
    }

    // MARK: - 規格書上的範例（財政部 Ver 1.9 貳、四）

    private let specFixed = "AB11223344" + "1020523" + "9999" + "00000144" + "00000154"
        + "00000000" + "01234567" + "ydXZt4LAN1UHN/j1juVcRA=="

    func testSpecExampleInUTF8() throws {
        XCTAssertEqual(specFixed.count, 77)
        let invoice = try InvoiceQR.read(specFixed + ":**********:3:3:1:乾電池:1:105:").get()
        XCTAssertEqual(invoice.number, "AB11223344")
        XCTAssertEqual(invoice.day, "2013-05-23")
        XCTAssertEqual(invoice.salesAmount, 324)
        XCTAssertEqual(invoice.total, 340)
        XCTAssertEqual(invoice.sellerId, "01234567")
        XCTAssertEqual(invoice.items, [InvoiceQR.Item(name: "乾電池", quantity: "1", unitPrice: "105")], "最後那個冒號後面是空的")
    }

    func testSpecExampleInBase64StopsAfterTheName() throws {
        // 左邊只裝得下品名，數量和單價在右邊那個。
        let invoice = try InvoiceQR.read(specFixed + ":**********:3:3:2:5Lm+6Zu75rGg").get()
        XCTAssertEqual(invoice.items, [InvoiceQR.Item(name: "乾電池", quantity: "", unitPrice: "")])
        XCTAssertEqual(invoice.total, 340)
    }

    func testBase64CutInTheMiddleKeepsWhatItCan() throws {
        let encoded = Data("便當:1:120:紅茶:1:30".utf8).base64EncodedString()
        // 少掉最後兩碼，整段不是四的倍數。
        let invoice = try InvoiceQR.read(fixed + ":**********:2:2:2:" + encoded.dropLast(2)).get()
        XCTAssertEqual(invoice.firstItemName, "便當")
        XCTAssertEqual(invoice.total, 110)
    }

    func testBrokenBase64MeansNoItems() throws {
        let invoice = try InvoiceQR.read(fixed + ":**********:1:1:2:!!!!").get()
        XCTAssertTrue(invoice.items.isEmpty)
        XCTAssertEqual(invoice.total, 110)
    }

    func testBig5KeepsOnlyPlainNames() throws {
        // 編碼 0：中文品名到這裡已經認不回來，略過；英數的照收。Linux 和 iOS 都一樣，不靠系統的 Big5。
        let invoice = try InvoiceQR.read(fixed + ":**********:2:2:0:®³ÅK:1:65:COLA 600ml:1:45").get()
        XCTAssertEqual(invoice.items, [InvoiceQR.Item(name: "COLA 600ml", quantity: "1", unitPrice: "45")])
        XCTAssertEqual(invoice.total, 110)
    }

    func testNameWithoutPriceStillCounts() throws {
        let invoice = try InvoiceQR.read(fixed + ":**********:2:2:1:拿鐵:1:65:可頌").get()
        XCTAssertEqual(invoice.items.count, 2)
        XCTAssertEqual(invoice.items[1], InvoiceQR.Item(name: "可頌", quantity: "", unitPrice: ""))
    }
}
