import AVFoundation
import SwiftUI
import UIKit

enum BarcodeFilter: String, CaseIterable, Identifiable {
    case all = "All formats", qr = "QR", code128 = "Code 128", code39 = "Code 39", code93 = "Code 93"
    case ean13 = "EAN-13 / UPC-A", ean8 = "EAN-8", upce = "UPC-E", codabar = "Codabar"
    case itf = "ITF", dataMatrix = "Data Matrix", pdf417 = "PDF417", aztec = "Aztec"
    var id: String { rawValue }

    static func name(for type: AVMetadataObject.ObjectType) -> String {
        switch type {
        case .qr: return "qr"
        case .code128: return "code128"
        case .code39, .code39Mod43: return "code39"
        case .code93: return "code93"
        case .ean13: return "ean13"
        case .ean8: return "ean8"
        case .upce: return "upce"
        case .codabar: return "codabar"
        case .interleaved2of5, .itf14: return "itf"
        case .dataMatrix: return "dataMatrix"
        case .pdf417: return "pdf417"
        case .aztec: return "aztec"
        default: return "unknown"
        }
    }

    func accepts(_ type: AVMetadataObject.ObjectType) -> Bool {
        if self == .all { return true }
        let expected: String
        switch self {
        case .all: return true
        case .qr: expected = "qr"
        case .code128: expected = "code128"
        case .code39: expected = "code39"
        case .code93: expected = "code93"
        case .ean13: expected = "ean13"
        case .ean8: expected = "ean8"
        case .upce: expected = "upce"
        case .codabar: expected = "codabar"
        case .itf: expected = "itf"
        case .dataMatrix: expected = "dataMatrix"
        case .pdf417: expected = "pdf417"
        case .aztec: expected = "aztec"
        }
        return Self.name(for: type) == expected
    }

    static let types: [AVMetadataObject.ObjectType] = [
        .qr, .code128, .code39, .code39Mod43, .code93, .ean13, .ean8, .upce,
        .codabar, .interleaved2of5, .itf14, .dataMatrix, .pdf417, .aztec
    ]
}

private final class CameraEngine {
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "com.kanwat.scannerstudio.camera", qos: .userInitiated)
    private var configured = false
    private var device: AVCaptureDevice?
    private var desiredTorch = false
    var onError: ((String) -> Void)?

    func setRunning(_ run: Bool, delegate: AVCaptureMetadataOutputObjectsDelegate) {
        queue.async { [self] in
            if !run {
                setTorchOnQueue(false)
                if session.isRunning { session.stopRunning() }
                return
            }
            if !configured {
                session.beginConfiguration()
                session.sessionPreset = .high
                guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
                      let input = try? AVCaptureDeviceInput(device: camera), session.canAddInput(input) else {
                    session.commitConfiguration()
                    report("Camera unavailable. Use a physical iPhone to scan.")
                    return
                }
                session.addInput(input)
                let output = AVCaptureMetadataOutput()
                guard session.canAddOutput(output) else {
                    session.removeInput(input)
                    session.commitConfiguration()
                    report("The camera could not start barcode detection.")
                    return
                }
                session.addOutput(output)
                output.setMetadataObjectsDelegate(delegate, queue: .main)
                output.metadataObjectTypes = BarcodeFilter.types.filter { output.availableMetadataObjectTypes.contains($0) }
                session.commitConfiguration()
                device = camera
                configured = true
            }
            if !session.isRunning { session.startRunning() }
            setTorchOnQueue(desiredTorch)
        }
    }

    func setTorch(_ value: Bool) {
        queue.async { [self] in
            desiredTorch = value
            setTorchOnQueue(value && session.isRunning)
        }
    }

    private func setTorchOnQueue(_ value: Bool) {
        guard let device, device.hasTorch, device.isTorchAvailable else { return }
        do {
            try device.lockForConfiguration()
            defer { device.unlockForConfiguration() }
            device.torchMode = value ? .on : .off
        } catch { report("The flashlight is unavailable.") }
    }

    private func report(_ message: String) {
        DispatchQueue.main.async { [weak self] in self?.onError?(message) }
    }
}

final class ScannerCameraController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
    private let engine = CameraEngine()
    private var preview: AVCaptureVideoPreviewLayer!
    private let dim = CAShapeLayer()
    private let frame = CAShapeLayer()
    private var target = CGRect.zero
    private var visible = false
    private var desiredActive = false
    private var requestingPermission = false
    private var permissionErrorShown = false
    private var wasArmed = false
    private var consumed = false
    private var armed = false
    private var square = false
    private var filter = BarcodeFilter.all
    var onCode: ((String, String) -> Void)?
    var onError: ((String) -> Void)?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        preview = AVCaptureVideoPreviewLayer(session: engine.session)
        preview.videoGravity = .resizeAspectFill
        view.layer.addSublayer(preview)
        dim.fillRule = .evenOdd
        dim.fillColor = UIColor.black.withAlphaComponent(0.5).cgColor
        view.layer.addSublayer(dim)
        frame.fillColor = UIColor.clear.cgColor
        frame.lineWidth = 3
        view.layer.addSublayer(frame)
        view.isAccessibilityElement = true
        view.accessibilityLabel = "Barcode camera. Place the barcode inside the frame."
        engine.onError = { [weak self] message in self?.onError?(message) }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        preview.frame = view.bounds
        if let connection = preview.connection, connection.isVideoOrientationSupported {
            connection.videoOrientation = .portrait
        }
        let width = min(view.bounds.width * 0.82, view.bounds.height * (square ? 0.78 : 1.5))
        let height = square ? width : min(view.bounds.height * 0.48, 150)
        target = CGRect(x: (view.bounds.width - width) / 2, y: (view.bounds.height - height) / 2, width: width, height: height)
        let hole = UIBezierPath(roundedRect: target, cornerRadius: 18)
        let outer = UIBezierPath(rect: view.bounds)
        outer.append(hole)
        dim.path = outer.cgPath
        frame.path = hole.cgPath
        frame.strokeColor = (armed ? UIColor.systemMint : UIColor.white.withAlphaComponent(0.6)).cgColor
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        visible = true
        updateRunning()
    }

    override func viewWillDisappear(_ animated: Bool) {
        visible = false
        engine.setRunning(false, delegate: self)
        super.viewWillDisappear(animated)
    }

    func apply(active: Bool, armed: Bool, square: Bool, filter: BarcodeFilter, torch: Bool) {
        loadViewIfNeeded()
        if active && !desiredActive { permissionErrorShown = false }
        self.desiredActive = active
        self.armed = armed
        self.square = square
        self.filter = filter
        if armed && !wasArmed { consumed = false }
        wasArmed = armed
        engine.setTorch(torch)
        view.setNeedsLayout()
        updateRunning()
    }

    private func updateRunning() {
        guard visible, desiredActive else { engine.setRunning(false, delegate: self); return }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            permissionErrorShown = false
            engine.setRunning(true, delegate: self)
        case .notDetermined:
            guard !requestingPermission else { return }
            requestingPermission = true
            AVCaptureDevice.requestAccess(for: .video) { [weak self] _ in
                DispatchQueue.main.async {
                    self?.requestingPermission = false
                    self?.updateRunning()
                }
            }
        default:
            guard !permissionErrorShown else { return }
            permissionErrorShown = true
            DispatchQueue.main.async { [weak self] in
                self?.onError?("Camera access is off. Enable Camera for Scanner Studio in iPhone Settings.")
            }
        }
    }

    func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput objects: [AVMetadataObject], from connection: AVCaptureConnection) {
        guard visible, desiredActive, armed, !consumed else { return }
        for case let code as AVMetadataMachineReadableCodeObject in objects {
            guard filter.accepts(code.type), let value = code.stringValue,
                  let transformed = preview.transformedMetadataObject(for: code),
                  target.contains(CGPoint(x: transformed.bounds.midX, y: transformed.bounds.midY)) else { continue }
            consumed = true
            onCode?(value, BarcodeFilter.name(for: code.type))
            break
        }
    }

    func stop() {
        desiredActive = false
        visible = false
        engine.setRunning(false, delegate: self)
    }
}

struct ScannerCamera: UIViewControllerRepresentable {
    var active: Bool
    var armed: Bool
    var square: Bool
    var filter: BarcodeFilter
    var torch: Bool
    var onCode: (String, String) -> Void
    var onError: (String) -> Void

    func makeUIViewController(context: Context) -> ScannerCameraController { ScannerCameraController() }
    func updateUIViewController(_ controller: ScannerCameraController, context: Context) {
        controller.onCode = onCode
        controller.onError = onError
        controller.apply(active: active, armed: armed, square: square, filter: filter, torch: torch)
    }
    static func dismantleUIViewController(_ controller: ScannerCameraController, coordinator: ()) { controller.stop() }
}

struct CameraViewport: View {
    var active: Bool
    var armed: Bool
    var square: Bool
    var filter: BarcodeFilter
    var torch: Bool
    var onCode: (String, String) -> Void
    @State private var error: String?

    var body: some View {
        ZStack {
            ScannerCamera(active: active, armed: armed, square: square, filter: filter, torch: torch,
                          onCode: onCode, onError: { error = $0 })
            if let error {
                VStack(spacing: 16) {
                    Image(systemName: "camera.fill").font(.largeTitle)
                    Text(error).multilineTextAlignment(.center)
                    Button("Open iPhone Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    }.buttonStyle(.borderedProminent)
                }
                .padding(24).frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.black.opacity(0.88)).foregroundStyle(.white)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 24))
        .onChange(of: active) { _, value in if value { error = nil } }
    }
}
