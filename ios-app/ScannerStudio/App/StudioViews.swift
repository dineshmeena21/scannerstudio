import SwiftUI
import UniformTypeIdentifiers
import UIKit

enum StudioTheme {
    static let teal = Color(red: 0.00, green: 0.44, blue: 0.39)
    static let ink = Color(red: 0.06, green: 0.12, blue: 0.19)
}

private struct StudioCard<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 14) { content }
            .padding(20).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 24))
    }
}

struct ConnectionCard: View {
    @ObservedObject var model: ScannerModel
    var body: some View {
        StudioCard {
            HStack(spacing: 10) {
                Image(systemName: model.connection == .connected ? "checkmark.circle.fill" : "wifi")
                    .foregroundStyle(model.connection == .connected ? StudioTheme.teal : Color.secondary)
                Text(model.connection.rawValue).font(.headline)
                Spacer()
                if model.connection == .connecting || model.connection == .retrying { ProgressView() }
            }
            if let pair = model.pair { Text(pair.address).font(.subheadline.monospaced()).textSelection(.enabled) }
            Text(model.connectionDetail).font(.footnote).foregroundStyle(.secondary)
        }
    }
}

struct ConnectView: View {
    @ObservedObject var model: ScannerModel
    @State private var showPairing = false
    @State private var host = ""
    @State private var port = "17891"
    @State private var code = ""
    @State private var pairingLink = ""
    @State private var manualExpanded = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Your iPhone.\nYour PC’s scanner.").font(.system(.largeTitle, design: .rounded, weight: .bold))
                        Text("Pair once. Send each barcode straight to your Windows workspace.")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }.padding(.vertical, 8)
                    ConnectionCard(model: model)
                    StudioCard {
                        Label("Connect in seconds", systemImage: "qrcode").font(.title3.bold())
                        Text("1. Open Scanner Studio → Connect on your PC.\n2. Put both devices on the same Wi-Fi.\n3. Scan the pairing QR shown on the PC.")
                            .font(.subheadline).lineSpacing(5)
                        Button { showPairing = true } label: {
                            Label("Scan PC pairing QR", systemImage: "qrcode.viewfinder").frame(maxWidth: .infinity)
                        }.buttonStyle(.borderedProminent).controlSize(.large)
                        if model.connection == .connected {
                            Button("Open scanner") { model.tab = 1 }.buttonStyle(.bordered).controlSize(.large)
                        } else if model.pair != nil {
                            Button("Reconnect to saved PC") { model.reconnect() }.buttonStyle(.bordered)
                        }
                    }
                    StudioCard {
                        DisclosureGroup("Connect manually", isExpanded: $manualExpanded) {
                            VStack(alignment: .leading, spacing: 14) {
                                TextField("PC IP address (e.g. 192.168.1.8)", text: $host)
                                    .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                                TextField("Port", text: $port).keyboardType(.numberPad)
                                SecureField("8-character pairing code", text: $code)
                                    .textInputAutocapitalization(.characters).autocorrectionDisabled()
                                Button("Connect to PC") {
                                    guard let pair = PairingInfo.manual(host: host, port: port, code: code) else {
                                        model.notice = "Enter the PC’s local IP address, a port from 1 to 65535, and its 8-character pairing code."
                                        return
                                    }
                                    model.connect(pair)
                                }.buttonStyle(.borderedProminent)
                                Divider()
                                Text("Or paste the pairing link copied from your PC.").font(.footnote).foregroundStyle(.secondary)
                                TextField("http://192.168.…/pair?code=…", text: $pairingLink)
                                    .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                                Button("Use pairing link") {
                                    guard let pair = PairingInfo.parse(pairingLink) else {
                                        model.notice = "This is not a Scanner Studio local pairing link. Copy a fresh link from the PC’s Connect screen."
                                        return
                                    }
                                    model.connect(pair)
                                }.buttonStyle(.bordered)
                            }.textFieldStyle(.roundedBorder).padding(.top, 12)
                        }.font(.headline)
                    }
                    Label("Uses your local Wi-Fi. The existing receiver sends data without encryption, so use a trusted private network.", systemImage: "network")
                        .font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 4)
                }.padding(20)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Scanner Studio").navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showPairing) { PairingView(model: model) }
            .onAppear { if let pair = model.pair { host = pair.host; port = String(pair.port) } }
        }
    }
}

struct PairingView: View {
    @ObservedObject var model: ScannerModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var armed = true
    @State private var error: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Text("Scan the QR on your PC’s Connect screen.").font(.headline).multilineTextAlignment(.center)
                CameraViewport(active: phase == .active, armed: armed, square: true, filter: .qr, torch: false) { value, _ in
                    armed = false
                    if let pair = PairingInfo.parse(value) { model.connect(pair); dismiss() }
                    else { error = "That QR is not a Scanner Studio pairing code. Use the QR on your PC’s Connect screen." }
                }.frame(maxHeight: 420)
                if let error {
                    Text(error).font(.subheadline).foregroundStyle(.secondary)
                    Button("Scan another QR") { self.error = nil; armed = true }.buttonStyle(.borderedProminent)
                }
                Text("Allow Camera and Local Network access when asked.").font(.footnote).foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }
            .padding(20).navigationTitle("Pair your PC").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }
}

struct ScanView: View {
    @ObservedObject var model: ScannerModel
    @Environment(\.scenePhase) private var phase
    @AppStorage("filter") private var filterValue = BarcodeFilter.all.rawValue
    @AppStorage("squareTarget") private var square = false
    @State private var torch = false
    private var filter: BarcodeFilter { BarcodeFilter(rawValue: filterValue) ?? .all }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    ConnectionCard(model: model)
                    if model.tab == 1 {
                        CameraViewport(active: phase == .active, armed: model.armed, square: square, filter: filter, torch: torch) {
                            model.acceptBarcode($0, format: $1)
                        }.frame(height: 300)
                    }
                    HStack {
                        Picker("Format", selection: $filterValue) {
                            ForEach(BarcodeFilter.allCases) { Text($0.rawValue).tag($0.rawValue) }
                        }.pickerStyle(.menu).accessibilityLabel("Barcode format")
                        Spacer()
                        Button { torch.toggle() } label: {
                            Label(torch ? "Light off" : "Light on", systemImage: torch ? "flashlight.on.fill" : "flashlight.off.fill")
                        }.buttonStyle(.bordered)
                    }
                    Button {
                        if model.armed { model.armed = false } else { model.arm() }
                    } label: {
                        Label(model.armed ? "Pause scanner" : (model.ledger.pendingID != nil ? "Waiting for PC…" : "Scan once"),
                              systemImage: model.armed ? "pause.fill" : "barcode.viewfinder")
                        .font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
                    }.buttonStyle(.borderedProminent).controlSize(.large).disabled(!model.canScan)
                    Text(model.armed ? "Place one barcode inside the frame." : "Press Scan once for each barcode. Scanning pauses after every send.")
                        .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    if let record = model.ledger.records.first {
                        StudioCard {
                            Text("LATEST SCAN").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                            Text(record.barcode).font(.title3.monospaced()).textSelection(.enabled)
                            ReceiptBadge(status: record.status)
                            Text(record.detail).font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    if model.connection != .connected {
                        Button("Go to Connect") { model.tab = 0 }.buttonStyle(.bordered)
                    }
                }.padding(20)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Scan").navigationBarTitleDisplayMode(.inline)
            .onChange(of: filterValue) { _, _ in model.armed = false }
            .onDisappear { torch = false; model.armed = false }
        }
    }
}

private struct ReceiptBadge: View {
    let status: ReceiptStatus
    private var color: Color {
        switch status {
        case .received: return StudioTheme.teal
        case .rejected: return .red
        case .unconfirmed: return .orange
        case .waiting: return .secondary
        }
    }
    var body: some View {
        Label(status.rawValue, systemImage: status == .received ? "checkmark.circle.fill" : "info.circle")
            .font(.caption.weight(.semibold)).foregroundStyle(color)
            .padding(.horizontal, 10).padding(.vertical, 7).background(color.opacity(0.1), in: Capsule())
    }
}

struct ScanCSVDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.commaSeparatedText] }
    var text: String
    init(text: String) { self.text = text }
    init(configuration: ReadConfiguration) throws {
        text = String(decoding: configuration.file.regularFileContents ?? Data(), as: UTF8.self)
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}

struct HistoryView: View {
    @ObservedObject var model: ScannerModel
    @State private var query = ""
    @State private var exporting = false
    @State private var document = ScanCSVDocument(text: "")
    private var filtered: [ScanRecord] {
        model.ledger.records.filter { query.isEmpty || $0.barcode.localizedCaseInsensitiveContains(query) || $0.status.rawValue.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("Last 200 scan attempts on this iPhone. “Received by PC” confirms arrival, not typing or clipboard output.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                if filtered.isEmpty {
                    ContentUnavailableView(query.isEmpty ? "No scans yet" : "No matching scans", systemImage: "barcode",
                        description: Text(query.isEmpty ? "Pair your PC, then open Scan to get started." : "Try a different barcode or status."))
                }
                ForEach(filtered) { record in
                    VStack(alignment: .leading, spacing: 9) {
                        Text(record.barcode).font(.headline.monospaced()).textSelection(.enabled)
                        HStack { Text(record.format); Spacer(); Text(record.timestamp, style: .time) }
                            .font(.caption).foregroundStyle(.secondary)
                        ReceiptBadge(status: record.status)
                        Text(record.detail).font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 7)
                    .contextMenu {
                        Button { UIPasteboard.general.string = record.barcode } label: { Label("Copy barcode", systemImage: "doc.on.doc") }
                    }
                }
            }
            .searchable(text: $query, prompt: "Barcode or receipt status")
            .navigationTitle("History").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        document = ScanCSVDocument(text: CSVExport.render(filtered))
                        exporting = true
                    } label: { Label("Export CSV", systemImage: "square.and.arrow.up") }
                    .disabled(filtered.isEmpty)
                }
            }
            .fileExporter(isPresented: $exporting, document: document, contentType: .commaSeparatedText,
                          defaultFilename: "Scanner-Studio-History") { result in
                if case .failure(let error) = result { model.notice = "Export failed: \(error.localizedDescription)" }
            }
        }
    }
}

struct SettingsView: View {
    @ObservedObject var model: ScannerModel
    @AppStorage("keepAwake") private var keepAwake = true
    @AppStorage("haptics") private var haptics = true
    @AppStorage("squareTarget") private var square = false
    @State private var clearConfirmation = false
    @State private var forgetConfirmation = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Scanning") {
                    Toggle("Keep screen awake on Scan", isOn: $keepAwake)
                    Toggle("Haptic feedback", isOn: $haptics)
                    Toggle("Square target for QR codes", isOn: $square)
                    Text("UPC-A is detected as EAN-13 with a leading zero. Code 128 includes A, B and C. Camera availability can vary by device.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section("PC connection") {
                    if let pair = model.pair {
                        LabeledContent("PC", value: pair.address)
                        Button("Reconnect") { model.reconnect() }
                        Button("Disconnect") { model.disconnect() }
                        Button("Forget this PC", role: .destructive) { forgetConfirmation = true }
                    } else { Text("No paired PC").foregroundStyle(.secondary) }
                }
                Section("Local history") {
                    LabeledContent("Stored attempts", value: "\(model.ledger.records.count) / 200")
                    Button("Clear iPhone history", role: .destructive) { clearConfirmation = true }
                        .disabled(model.ledger.pendingID != nil)
                    Text("Clearing this history does not remove PC history or exported CSV files. Pairing details stay in this iPhone’s Keychain; scan history is excluded from backups.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section("Help") {
                    Text("If the PC restarts, scan its new pairing QR. For connection trouble, allow Camera and Local Network in iPhone Settings, use the same Wi-Fi, and check the PC firewall.")
                    Text("For typing, choose an output mode in the PC receiver and focus your destination field. Its existing activation or trial requirements still apply.")
                    Text("Scanning stops when you lock the iPhone or leave the app. Reconnection never replays old scans.")
                    Button("Open iPhone Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    }
                }.font(.footnote)
                Section("Scanner Studio for iPhone") {
                    LabeledContent("Version", value: "0.9.0 • iOS preview")
                    Text("Works with the Scanner Studio 0.8.0 Windows receiver protocol. Local Wi-Fi only; no automatic cloud upload, analytics or advertising.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Settings").navigationBarTitleDisplayMode(.inline)
            .confirmationDialog("Clear all scan history on this iPhone?", isPresented: $clearConfirmation, titleVisibility: .visible) {
                Button("Clear history", role: .destructive) { model.clearHistory() }
            }
            .confirmationDialog("Forget this PC and its pairing code?", isPresented: $forgetConfirmation, titleVisibility: .visible) {
                Button("Forget PC", role: .destructive) { model.forget() }
            }
        }
    }
}
