import Foundation
import SwiftUI
import UIKit

enum ConnectionState: String {
    case disconnected = "Disconnected", connecting = "Connecting", connected = "Connected", retrying = "Reconnecting"
}

@MainActor
final class ScannerModel: ObservableObject {
    @Published private(set) var connection: ConnectionState = .disconnected
    @Published private(set) var pair: PairingInfo?
    @Published private(set) var ledger = ScanLedger()
    @Published private(set) var connectionDetail = "Open Scanner Studio on your PC to pair."
    @Published var notice: String?
    @Published var armed = false
    @Published var tab = 0

    private var session: URLSession?
    private var socket: URLSessionWebSocketTask?
    private var reader: Task<Void, Never>?
    private var handshakeTimer: Task<Void, Never>?
    private var receiptTimer: Task<Void, Never>?
    private var retryTimer: Task<Void, Never>?
    private var heartbeat: Task<Void, Never>?
    private var pingDeadline: Task<Void, Never>?
    private var generation = UUID()
    private var wantsConnection = false
    private var active = false
    private var retryCount = 0
    private var allowLegacyAck = true
    private var historyLoaded = false

    init() {
        do { pair = try LocalStore.loadPair() }
        catch { notice = error.localizedDescription }
        do {
            ledger = ScanLedger(records: try LocalStore.loadHistory())
            historyLoaded = true
        } catch { notice = "Saved history could not be read. It will not be overwritten. \(error.localizedDescription)" }
        wantsConnection = pair != nil
    }

    var canScan: Bool { connection == .connected && ledger.pendingID == nil }

    func connect(_ value: PairingInfo) {
        pair = value
        wantsConnection = true
        retryCount = 0
        openSocket()
    }

    func reconnect() {
        guard pair != nil else { return }
        wantsConnection = true
        retryCount = 0
        openSocket()
    }

    func disconnect() {
        wantsConnection = false
        closeSocket()
        connection = .disconnected
        connectionDetail = "Disconnected. Tap Reconnect when ready."
    }

    func forget() {
        disconnect()
        do {
            try LocalStore.forgetPair()
            pair = nil
            connectionDetail = "PC forgotten. Scan a pairing QR to connect."
        } catch { notice = error.localizedDescription }
    }

    func setActive(_ value: Bool) {
        guard value != active else { return }
        active = value
        armed = false
        if value {
            if wantsConnection && pair != nil { openSocket() }
        } else {
            closeSocket()
            connection = .disconnected
            connectionDetail = wantsConnection ? "Paused while the app is in the background." : "Disconnected."
            UIApplication.shared.isIdleTimerDisabled = false
        }
    }

    func arm() {
        guard canScan else { return }
        armed = true
    }

    func acceptBarcode(_ value: String, format: String) {
        guard armed, canScan, let socket else { return }
        armed = false
        guard let record = ledger.begin(barcode: value, format: format) else {
            notice = "This barcode is empty, contains control characters, or is longer than 4,096 UTF-16 characters."
            return
        }
        persistHistory()
        if UserDefaults.standard.object(forKey: "haptics") as? Bool ?? true {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
        let token = generation
        receiptTimer?.cancel()
        receiptTimer = Task { [weak self] in
            do { try await Task.sleep(nanoseconds: 5_000_000_000) } catch { return }
            guard let self, self.generation == token, self.ledger.pendingID == record.id else { return }
            if self.ledger.expire() {
                self.allowLegacyAck = false
                self.persistHistory()
            }
        }
        Task { [weak self] in
            do { try await socket.send(.string(try ScanLedger.encode(record))) }
            catch {
                guard let self, self.generation == token else { return }
                self.failed("Connection lost while sending. Check the PC before rescanning.", token: token)
            }
        }
    }

    func clearHistory() {
        ledger.clear()
        // Clearing is explicit permission to replace a previously unreadable history.
        historyLoaded = true
        persistHistory()
    }

    private func persistHistory() {
        guard historyLoaded else { return }
        do { try LocalStore.saveHistory(ledger.records) }
        catch { notice = "History could not be saved on this iPhone. \(error.localizedDescription)" }
    }

    private func closeSocket() {
        generation = UUID()
        armed = false
        reader?.cancel(); reader = nil
        handshakeTimer?.cancel(); handshakeTimer = nil
        receiptTimer?.cancel(); receiptTimer = nil
        retryTimer?.cancel(); retryTimer = nil
        heartbeat?.cancel(); heartbeat = nil
        pingDeadline?.cancel(); pingDeadline = nil
        socket?.cancel(with: .goingAway, reason: nil); socket = nil
        session?.invalidateAndCancel(); session = nil
        if ledger.pendingID != nil { ledger.interrupt(); persistHistory() }
    }

    private func openSocket() {
        guard active, wantsConnection, let pair else { return }
        closeSocket()
        let token = generation
        allowLegacyAck = true
        connection = .connecting
        connectionDetail = "Connecting to \(pair.address)…"
        let config = URLSessionConfiguration.ephemeral
        config.waitsForConnectivity = true
        // Keep the socket open between scans. The handshake and heartbeat have separate deadlines.
        let session = URLSession(configuration: config)
        self.session = session
        let socket = session.webSocketTask(with: pair.socketURL)
        socket.maximumMessageSize = 65_536
        self.socket = socket
        socket.resume()

        handshakeTimer = Task { [weak self] in
            do { try await Task.sleep(nanoseconds: 12_000_000_000) } catch { return }
            guard let self, self.generation == token, self.connection == .connecting else { return }
            self.failed("No response. Check Wi-Fi, Local Network permission and the PC pairing code.", token: token)
        }
        reader = Task { [weak self] in
            do {
                while !Task.isCancelled {
                    let message = try await socket.receive()
                    guard let self, self.generation == token else { return }
                    let data: Data
                    switch message {
                    case .string(let text): data = Data(text.utf8)
                    case .data(let bytes): data = bytes
                    @unknown default: continue
                    }
                    guard let reply = try? JSONDecoder().decode(ReceiverReply.self, from: data) else { continue }
                    self.handle(reply, token: token)
                }
            } catch {
                guard let self, self.generation == token else { return }
                self.failed("PC unavailable. Check the receiver, Wi-Fi and pairing code.", token: token)
            }
        }
    }

    private func handle(_ reply: ReceiverReply, token: UUID) {
        guard generation == token else { return }
        if reply.type == "welcome", connection == .connecting {
            handshakeTimer?.cancel(); handshakeTimer = nil
            connection = .connected
            connectionDetail = "Ready. Open Scan and press Scan once."
            retryCount = 0
            if let pair {
                do { try LocalStore.savePair(pair) }
                catch { notice = "Connected, but this PC could not be remembered. \(error.localizedDescription)" }
            }
            startHeartbeat(token: token)
            return
        }
        // After a timeout, uncorrelated legacy receipts cannot confirm a later identical scan.
        if ["ack", "error"].contains(reply.type), reply.messageId == nil, !allowLegacyAck { return }
        if ledger.receive(reply) {
            receiptTimer?.cancel(); receiptTimer = nil
            if ledger.records.first?.status == .unconfirmed { allowLegacyAck = false }
            persistHistory()
        }
    }

    private func startHeartbeat(token: UUID) {
        heartbeat?.cancel()
        heartbeat = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(nanoseconds: 15_000_000_000) } catch { return }
                guard let self, self.generation == token, let socket = self.socket else { return }
                self.pingDeadline = Task { [weak self] in
                    do { try await Task.sleep(nanoseconds: 10_000_000_000) } catch { return }
                    guard let self, self.generation == token else { return }
                    self.failed("The PC stopped responding.", token: token)
                }
                socket.sendPing { [weak self] error in
                    Task { @MainActor in
                        guard let self, self.generation == token else { return }
                        self.pingDeadline?.cancel(); self.pingDeadline = nil
                        if error != nil { self.failed("Connection interrupted.", token: token) }
                    }
                }
            }
        }
    }

    private func failed(_ detail: String, token: UUID) {
        guard generation == token else { return }
        closeSocket()
        guard active, wantsConnection else {
            connection = .disconnected
            connectionDetail = detail
            return
        }
        let delays: [UInt64] = [1, 2, 4, 8, 15, 30]
        let delay = delays[min(retryCount, delays.count - 1)]
        retryCount += 1
        connection = .retrying
        connectionDetail = "\(detail) Retrying in \(delay)s. Scan a new pairing QR if the PC restarted."
        let retryToken = generation
        retryTimer = Task { [weak self] in
            do { try await Task.sleep(nanoseconds: delay * 1_000_000_000) } catch { return }
            guard let self, self.generation == retryToken, self.active, self.wantsConnection else { return }
            self.openSocket()
        }
    }
}
