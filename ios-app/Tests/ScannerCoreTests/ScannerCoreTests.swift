import XCTest
@testable import ScannerCore

final class ScannerCoreTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    func testReceiverPairingURL() throws {
        let pair = try XCTUnwrap(PairingInfo.parse("http://192.168.1.8:17891/pair?code=ABCD2345"))
        XCTAssertEqual(pair.socketURL.absoluteString, "ws://192.168.1.8:17891/scan?code=ABCD2345")
    }
    func testManualNormalization() {
        let pair = PairingInfo.manual(host: " PC.local ", port: "17891", code: " abcd2345 ")
        XCTAssertEqual(pair?.host, "pc.local")
        XCTAssertEqual(pair?.code, "ABCD2345")
    }
    func testCustomSchemeAndDefaultPort() {
        XCTAssertEqual(PairingInfo.parse("phonescanner://pair?host=10.0.0.2&code=ABCD2345")?.port, 17891)
        XCTAssertEqual(PairingInfo.parse("https://pc.local/api?code=ABCD2345")?.socketURL.scheme, "wss")
    }
    func testMalformedPairingRejected() {
        let values = [
            "https://example.com/pair?code=ABCD2345", "http://8.8.8.8/pair?code=ABCD2345",
            "http://user@192.168.1.8/pair?code=ABCD2345", "http://192.168.1.8/scan?code=ABCD2345",
            "http://192.168.1.8:65536/pair?code=ABCD2345", "http://192.168.1.8:0/pair?code=ABCD2345",
            "http://192.168.1.8/pair?code=ABCD2345&code=EFGH2345", "http://192.168.1.8/pair?code=00000000",
            "phonescanner://pair?host=10.0.0.2&port=no&code=ABCD2345", "javascript:alert(1)",
            "http://192.168.001.8/pair?code=ABCD2345", "http://192.168.1.8/pair?code=ABCD2345#fragment"
        ]
        for value in values { XCTAssertNil(PairingInfo.parse(value), value) }
    }
    func testLocalHostBoundaries() {
        for host in ["10.0.0.1", "172.16.0.1", "172.31.255.254", "192.168.1.8", "169.254.1.2", "laptop", "laptop.local"] {
            XCTAssertTrue(PairingInfo.isLocalHost(host), host)
        }
        for host in ["172.15.1.1", "172.32.1.1", "127.0.0.1", "10.500.0.1", "10.0.0.01", "pc.local.example.com", "localhost"] {
            XCTAssertFalse(PairingInfo.isLocalHost(host), host)
        }
    }
    func testOnlyOnePendingScan() {
        var ledger = ScanLedger()
        XCTAssertNotNil(ledger.begin(barcode: "A", format: "code128", now: now, id: "one"))
        XCTAssertNil(ledger.begin(barcode: "B", format: "code128", now: now))
        XCTAssertEqual(ledger.records.count, 1)
    }
    func testPayloadMatchesReceiver() throws {
        var ledger = ScanLedger()
        let record = try XCTUnwrap(ledger.begin(barcode: "8901234567890", format: "ean13", now: now, id: "test-id"))
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(ScanLedger.encode(record).utf8)) as? [String: String])
        XCTAssertEqual(Set(object.keys), Set(["barcode", "format", "timestamp", "messageId"]))
        XCTAssertEqual(object["barcode"], record.barcode)
        XCTAssertEqual(object["messageId"], "test-id")
        XCTAssertEqual(object["timestamp"], "2023-11-14T22:13:20.000Z")
    }
    func testAcknowledgementUsesID() {
        var ledger = ScanLedger()
        _ = ledger.begin(barcode: "A", format: "qr", now: now, id: "one")
        XCTAssertFalse(ledger.receive(ReceiverReply(type: "ack", barcode: "A", messageId: "wrong", message: nil), now: now))
        XCTAssertTrue(ledger.receive(ReceiverReply(type: "ack", barcode: "normalized", messageId: "one", message: nil), now: now))
        XCTAssertEqual(ledger.records[0].status, .received)
        XCTAssertNil(ledger.pendingID)
    }
    func testLegacyAcknowledgementMatchesBarcode() {
        var ledger = ScanLedger()
        _ = ledger.begin(barcode: "A", format: "qr", now: now)
        XCTAssertFalse(ledger.receive(ReceiverReply(type: "ack", barcode: "B", messageId: nil, message: nil), now: now))
        XCTAssertTrue(ledger.receive(ReceiverReply(type: "ack", barcode: "A", messageId: nil, message: nil), now: now))
    }
    func testTimeoutAndLateReceipt() {
        var ledger = ScanLedger()
        _ = ledger.begin(barcode: "A", format: "qr", now: now, id: "one")
        XCTAssertFalse(ledger.expire(now: now.addingTimeInterval(4.9)))
        XCTAssertTrue(ledger.expire(now: now.addingTimeInterval(5)))
        XCTAssertFalse(ledger.receive(ReceiverReply(type: "ack", barcode: "A", messageId: "one", message: nil), now: now.addingTimeInterval(6)))
        XCTAssertEqual(ledger.records[0].status, .unconfirmed)
    }
    func testDeadlineAppliesEvenIfTimerIsDelayed() {
        var ledger = ScanLedger()
        _ = ledger.begin(barcode: "A", format: "qr", now: now, id: "one")
        _ = ledger.receive(ReceiverReply(type: "ack", barcode: "A", messageId: "one", message: nil), now: now.addingTimeInterval(5.1))
        XCTAssertEqual(ledger.records[0].status, .unconfirmed)
    }
    func testDisconnectAndRestoredHistoryDoNotReplay() {
        var ledger = ScanLedger()
        _ = ledger.begin(barcode: "A", format: "qr", now: now)
        let restored = ScanLedger(records: ledger.records)
        XCTAssertNil(restored.pendingID)
        XCTAssertEqual(restored.records[0].status, .unconfirmed)
        ledger.interrupt()
        XCTAssertNil(ledger.pendingID)
        XCTAssertEqual(ledger.records[0].status, .unconfirmed)
    }
    func testReceiverRejection() {
        var ledger = ScanLedger()
        _ = ledger.begin(barcode: "A", format: "qr", now: now, id: "one")
        _ = ledger.receive(ReceiverReply(type: "error", barcode: nil, messageId: "one", message: "Open Windows Settings"), now: now)
        XCTAssertEqual(ledger.records[0].status, .rejected)
        XCTAssertEqual(ledger.records[0].detail, "Open Windows Settings")
    }
    func testBarcodeLimits() {
        for barcode in ["", "   ", "A\nB", String(repeating: "x", count: 4097), String(repeating: "😀", count: 2049)] {
            var ledger = ScanLedger()
            XCTAssertNil(ledger.begin(barcode: barcode, format: "qr"))
        }
        var ledger = ScanLedger()
        XCTAssertNotNil(ledger.begin(barcode: String(repeating: "x", count: 4096), format: "qr"))
    }
    func testHistoryLimitAndClearWhileWaiting() {
        var ledger = ScanLedger()
        for index in 0..<205 {
            _ = ledger.begin(barcode: "\(index)", format: "code128", now: now)
            ledger.interrupt()
        }
        XCTAssertEqual(ledger.records.count, 200)
        _ = ledger.begin(barcode: "pending", format: "qr", now: now)
        ledger.clear()
        XCTAssertEqual(ledger.records.count, 1)
        XCTAssertEqual(ledger.records[0].barcode, "pending")
    }
    func testCSVQuotesAndFormulaProtection() {
        XCTAssertEqual(CSVExport.cell("a,\"b\""), "\"a,\"\"b\"\"\"")
        XCTAssertEqual(CSVExport.cell("=1+1"), "\"'=1+1\"")
        XCTAssertEqual(CSVExport.cell("  @SUM(A1)"), "\"'  @SUM(A1)\"")
        XCTAssertEqual(CSVExport.render([]), "timestamp,barcode,format,status,detail,messageId\r\n")
    }
}
