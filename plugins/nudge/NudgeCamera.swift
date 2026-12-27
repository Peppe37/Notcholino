// SPDX-License-Identifier: GPL-3.0-only
import AVFoundation
import Vision

/// Looks through the camera a few times a second and turns each picture into a `Sighting` with Apple's Vision, on this Mac. A
/// picture lives only as long as it takes to look at it: none is kept, written or sent.
final class NudgeCamera: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    /// Called on the camera's queue
    var onSighting: ((Sighting, Double) -> Void)?
    /// Whether hands are worth looking for (there is no face to touch without a face). Called on the camera's queue.
    var wantsHands: ((Double) -> Bool)?
    /// The camera stopped by itself, with the reason. Called on the main thread.
    var onFailure: ((String) -> Void)?

    static let picturesPerSecond = 3.0

    let queue = DispatchQueue(label: "com.giuseppe.Notcholino.nudge", qos: .utility)
    private var session: AVCaptureSession?
    private var lastLook = -Double.infinity
    private var errorObserver: NSObjectProtocol?

    static func cameras() -> [AVCaptureDevice] {
        AVCaptureDevice.DiscoverySession(deviceTypes: [.builtInWideAngleCamera, .external, .continuityCamera],
                                         mediaType: .video, position: .unspecified).devices
    }

    func start(cameraID: String?) {
        queue.async { [weak self] in
            guard let self, self.session == nil else { return }
            let all = Self.cameras()
            // Without a choice, the Mac's own: a nearby iPhone must not be woken up by surprise
            let camera = all.first { $0.uniqueID == cameraID } ?? all.first { $0.deviceType == .builtInWideAngleCamera } ?? all.first
            let session = AVCaptureSession()
            let output = AVCaptureVideoDataOutput()
            guard let camera, let input = try? AVCaptureDeviceInput(device: camera),
                  session.canAddInput(input), session.canAddOutput(output) else {
                DispatchQueue.main.async { self.onFailure?(String(localized: "No camera available")) }
                return
            }
            session.beginConfiguration()
            // Small pictures are enough to find a face and ten fingers
            if session.canSetSessionPreset(.vga640x480) { session.sessionPreset = .vga640x480 }
            session.addInput(input)
            session.addOutput(output)
            output.alwaysDiscardsLateVideoFrames = true
            output.setSampleBufferDelegate(self, queue: self.queue)
            // Ask for few pictures on our own connection only: other apps using the camera keep their frame rate
            if let connection = output.connection(with: .video), connection.isVideoMinFrameDurationSupported {
                connection.videoMinFrameDuration = CMTime(value: 1, timescale: CMTimeScale(Self.picturesPerSecond))
            }
            session.commitConfiguration()
            self.errorObserver = NotificationCenter.default.addObserver(
                forName: .AVCaptureSessionRuntimeError, object: session, queue: .main) { [weak self] _ in
                    self?.onFailure?(String(localized: "The camera stopped"))
                }
            self.session = session
            session.startRunning()
        }
    }

    func stop() {
        queue.async { [weak self] in
            guard let self else { return }
            if let o = self.errorObserver { NotificationCenter.default.removeObserver(o); self.errorObserver = nil }
            self.session?.stopRunning()
            self.session = nil
        }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput buffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastLook >= 0.9 / Self.picturesPerSecond, let image = CMSampleBufferGetImageBuffer(buffer) else { return }
        lastLook = now
        let aspect = CGFloat(CVPixelBufferGetWidth(image)) / CGFloat(max(1, CVPixelBufferGetHeight(image)))
        autoreleasepool {
            onSighting?(Self.look(VNImageRequestHandler(cvPixelBuffer: image), aspect: aspect) { [wantsHands] found in
                found || (wantsHands?(now) ?? true)
            }, now)
        }
    }

    /// One look at a picture. `wantsHands` is told whether a face was found.
    static func look(_ handler: VNImageRequestHandler, aspect: CGFloat, wantsHands: (Bool) -> Bool) -> Sighting {
        var seen = Sighting()
        let faces = VNDetectFaceLandmarksRequest()
        try? handler.perform([faces])
        // The person at the Mac is the closest one, so the biggest face
        if let face = faces.results?.max(by: { $0.boundingBox.width < $1.boundingBox.width }) {
            let box = face.boundingBox
            seen.face = CGRect(x: box.minX * aspect, y: box.minY, width: box.width * aspect, height: box.height)
            seen.roll = face.roll?.doubleValue ?? 0
            if let lips = face.landmarks?.outerLips?.normalizedPoints, !lips.isEmpty {
                let n = CGFloat(lips.count)
                let x = lips.reduce(0) { $0 + $1.x } / n, y = lips.reduce(0) { $0 + $1.y } / n
                seen.mouth = CGPoint(x: (box.minX + x * box.width) * aspect, y: box.minY + y * box.height)
            }
        }
        guard wantsHands(seen.face != nil) else { return seen }
        let hands = VNDetectHumanHandPoseRequest()
        hands.maximumHandCount = 2
        try? handler.perform([hands])
        for hand in hands.results ?? [] {
            guard let joints = try? hand.recognizedPoints(.all) else { continue }
            for tip in [VNHumanHandPoseObservation.JointName.thumbTip, .indexTip, .middleTip, .ringTip, .littleTip,
                        .thumbIP, .indexDIP, .middleDIP, .ringDIP, .littleDIP] {
                if let p = joints[tip], p.confidence > 0.3 { seen.fingertips.append(CGPoint(x: p.location.x * aspect, y: p.location.y)) }
            }
        }
        return seen
    }
}
