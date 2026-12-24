import Foundation

enum ReceiptStatus: String, Codable {
    case waiting = "Waiting for PC"
    case received = "Received by PC"
    case rejected = "Rejected"
    case unconfirmed = "Unconfirmed"
}

struct ScanRecord: Identifiable, Codable, Equatable {
    let id: String
    let barcode: String
    let format: String
    let timestamp: Date
    var status: ReceiptStatus
    var detail: String
}

struct ScanPayload: Encodable {
    let barcode: String
    let format: String
    let timestamp: String
    let messageId: String
}

struct ReceiverReply: Decodable {
    let type: String
    let barcode: String?
    let messageId: String?
    let message: String?
}

struct ScanLedger {
    private(set) var records: [ScanRecord]
    private(set) var pendingID: String?
    private var deadline: Date?

    init(records: [ScanRecord] = []) {
        self.records = Array(records.prefix(200)).map { record in
            var value = record
            if value.status == .waiting {
                value.status = .unconfirmed
                value.detail = "App closed before a receipt. Check the PC before rescanning."
            }
            return value
        }
    }

    mutating func begin(barcode: String, format: String, now: Date = Date(), id: String = UUID().uuidString) -> ScanRecord? {
        guard pendingID == nil, !barcode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              barcode.utf16.count <= 4096,
              !barcode.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else { return nil }
        let record = ScanRecord(id: id, barcode: barcode, format: format, timestamp: now,
                                status: .waiting, detail: "Waiting up to 5 seconds for a receiver receipt.")
        records.insert(record, at: 0)
        records = Array(records.prefix(200))
        pendingID = id
        deadline = now.addingTimeInterval(5)
        return record
    }

    static func encode(_ record: ScanRecord) throws -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let payload = ScanPayload(barcode: record.barcode, format: record.format,
                                  timestamp: formatter.string(from: record.timestamp), messageId: record.id)
        return String(decoding: try JSONEncoder().encode(payload), as: UTF8.self)
    }

    @discardableResult
    mutating func receive(_ reply: ReceiverReply, now: Date = Date()) -> Bool {
        guard let id = pendingID, let current = records.first(where: { $0.id == id }) else { return false }
        if let deadline, now >= deadline { return expire(now: now) }
        guard reply.type == "ack" || reply.type == "error" else { return false }
        // A legacy ack may omit the ID; only its exact barcode can identify it.
        if let messageID = reply.messageId {
            guard messageID == id else { return false }
        } else if reply.type == "ack" {
            guard reply.barcode == current.barcode else { return false }
        } // Legacy errors apply to the single pending scan.
        finish(reply.type == "ack" ? .received : .rejected,
               detail: reply.type == "ack" ? "Receiver arrival confirmed. Check the PC for keyboard or clipboard output." : String((reply.message ?? "Receiver rejected the scan.").prefix(500)))
        return true
    }

    @discardableResult
    mutating func expire(now: Date = Date()) -> Bool {
        guard pendingID != nil, let deadline, now >= deadline else { return false }
        finish(.unconfirmed, detail: "No receipt in 5 seconds. Check the PC before rescanning.")
        return true
    }

    mutating func interrupt() {
        if pendingID != nil { finish(.unconfirmed, detail: "Connection interrupted. Check the PC before rescanning.") }
    }

    mutating func clear() {
        // Never remove the record currently waiting for its receipt.
        records.removeAll { $0.id != pendingID }
    }

    private mutating func finish(_ status: ReceiptStatus, detail: String) {
        if let index = records.firstIndex(where: { $0.id == pendingID }) {
            records[index].status = status
            records[index].detail = detail
        }
        pendingID = nil
        deadline = nil
    }
}

enum CSVExport {
    static func cell(_ value: String) -> String {
        // Keep scans as data when the CSV is opened in spreadsheet software.
        let first = value.trimmingCharacters(in: .whitespacesAndNewlines).first
        let safe = first.map { "=+-@".contains($0) } == true ? "'" + value : value
        return "\"" + safe.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    static func render(_ records: [ScanRecord]) -> String {
        let formatter = ISO8601DateFormatter()
        let header = "timestamp,barcode,format,status,detail,messageId"
        let rows = records.map { record in
            [formatter.string(from: record.timestamp), record.barcode, record.format,
             record.status.rawValue, record.detail, record.id].map(cell).joined(separator: ",")
        }
        return ([header] + rows).joined(separator: "\r\n") + "\r\n"
    }
}
