// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import AVFoundation

/// Mirror shows you in the notch, right under the camera, before a call. The camera runs only while the mirror is on screen:
/// nothing is recorded, saved or sent.
@objc(MirrorPlugin)
final class MirrorPlugin: NSObject, NotcholinoPlugin {

    // MARK: Plugin info

    var apiVersion: Int { notcholinoPluginAPIVersion }
    var pluginIdentifier: String { "mirror" }
    var pluginName: String { "Mirror" }
    var pluginVersion: String {
        Bundle(for: MirrorPlugin.self).infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
    }
    var pluginAuthor: String { "Giuseppe" }
    var pluginDescription: String { "Look at yourself in the notch before a call. The camera is on only while you look." }
    var pluginUsage: String {
        "Click Mirror in the Control Center to see yourself, and move the pointer away to close it. The camera is on only while the mirror is open. Choose another camera below."
    }

    // MARK: Control Center

    var controlCenterIcon: String { "person.crop.square" }
    var isActive: Bool { false }
    var statusText: String { "" }
    func menuItems() -> [[String: Any]] { [] }

    var panelHeight: Double { 198 }
    func makePanelView() -> NSView { MirrorView(cameraID: cameraID, mirrored: flipped) }

    // MARK: Settings

    private enum Key { static let camera = "mirrorCamera", natural = "mirrorNatural" }
    private var cameraID: String? { UserDefaults.standard.string(forKey: Key.camera) }
    private var flipped: Bool { !UserDefaults.standard.bool(forKey: Key.natural) }

    func settingsItems() -> [[String: Any]] {
        var items: [[String: Any]] = [
            ["id": "flip", "title": "Flip like a mirror", "checked": flipped],
            ["header": "Camera"],
            ["id": "camera:", "title": "Automatic (the Mac's own)", "checked": cameraID == nil]
        ]
        items += MirrorView.cameras().map {
            ["id": "camera:" + $0.uniqueID, "title": $0.localizedName, "checked": $0.uniqueID == cameraID]
        }
        return items
    }

    func performMenuAction(_ id: String) {
        let defaults = UserDefaults.standard
        if id == "flip" {
            defaults.set(flipped, forKey: Key.natural)
        } else if id.hasPrefix("camera:") {
            let camera = String(id.dropFirst("camera:".count))
            if camera.isEmpty { defaults.removeObject(forKey: Key.camera) } else { defaults.set(camera, forKey: Key.camera) }
        }
    }
}

/// The camera picture, or what to do to get one. The session lives exactly as long as the view is in a window.
final class MirrorView: NSView {
    private let cameraID: String?
    private let mirrored: Bool
    private let session = AVCaptureSession()
    /// Starting and stopping a session waits for the hardware: never on the main thread
    private let queue = DispatchQueue(label: "com.giuseppe.Notcholino.mirror", qos: .userInitiated)
    private let preview: AVCaptureVideoPreviewLayer
    private let message = NSTextField(wrappingLabelWithString: "")
    private let button = NSButton(title: "", target: nil, action: nil)
    private var configured = false

    static func cameras() -> [AVCaptureDevice] {
        AVCaptureDevice.DiscoverySession(deviceTypes: [.builtInWideAngleCamera, .external, .continuityCamera],
                                         mediaType: .video, position: .unspecified).devices
    }

    /// The chosen camera; without one the Mac's own, so that a nearby iPhone is not woken up by surprise
    private static func camera(_ id: String?) -> AVCaptureDevice? {
        let all = cameras()
        return all.first { $0.uniqueID == id } ?? all.first { $0.deviceType == .builtInWideAngleCamera } ?? all.first
    }

    init(cameraID: String?, mirrored: Bool) {
        self.cameraID = cameraID
        self.mirrored = mirrored
        preview = AVCaptureVideoPreviewLayer(session: session)
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = NSColor(white: 0.1, alpha: 1).cgColor
        layer?.cornerRadius = 14
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        preview.videoGravity = .resizeAspectFill
        layer?.addSublayer(preview)

        message.font = .systemFont(ofSize: 12, weight: .medium)
        message.textColor = NSColor(white: 1, alpha: 0.7)
        message.alignment = .center
        button.bezelStyle = .rounded
        button.target = self
        button.action = #selector(fix)
        button.appearance = NSAppearance(named: .darkAqua)
        let stack = NSStackView(views: [message, button])
        stack.orientation = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            stack.widthAnchor.constraint(lessThanOrEqualToConstant: 280)
        ])
        say(nil)
        setAccessibilityLabel("Camera mirror")
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        preview.frame = bounds
        CATransaction.commit()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil { queue.async { [session] in session.stopRunning() } } else { open() }
    }

    private func say(_ text: String?, button title: String? = nil) {
        message.stringValue = text ?? ""
        message.isHidden = text == nil
        button.title = title ?? ""
        button.isHidden = title == nil
    }

    private func open() {
        // Without the reason declared by the app macOS would end the whole app, not just refuse
        guard Bundle.main.object(forInfoDictionaryKey: "NSCameraUsageDescription") != nil else {
            say("Mirror needs Notcholino 1.2.0 or later."); return
        }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: start()
        case .notDetermined: say("Mirror needs the camera. The picture stays on your Mac.", button: "Allow camera")
        default: say("The camera is off for Notcholino.", button: "Open System Settings")
        }
    }

    @objc private func fix() {
        if AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined {
            AVCaptureDevice.requestAccess(for: .video) { [weak self] _ in
                DispatchQueue.main.async { if self?.window != nil { self?.open() } }
            }
        } else if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera") {
            NSWorkspace.shared.open(url)
        }
    }

    private func start() {
        say(nil)
        queue.async { [weak self] in
            guard let self else { return }
            if !self.configured {
                guard let camera = Self.camera(self.cameraID), let input = try? AVCaptureDeviceInput(device: camera),
                      self.session.canAddInput(input) else {
                    DispatchQueue.main.async { self.say("No camera available. Connect one, or open the lid.") }
                    return
                }
                self.session.beginConfiguration()
                self.session.sessionPreset = self.session.canSetSessionPreset(.hd1280x720) ? .hd1280x720 : .high
                self.session.addInput(input)
                self.session.commitConfiguration()
                self.configured = true
            }
            self.session.startRunning()
            DispatchQueue.main.async {
                if let connection = self.preview.connection, connection.isVideoMirroringSupported {
                    connection.automaticallyAdjustsVideoMirroring = false
                    connection.isVideoMirrored = self.mirrored
                }
                // The notch may have closed while the camera was starting
                if self.window == nil { self.queue.async { self.session.stopRunning() } }
            }
        }
    }
}
