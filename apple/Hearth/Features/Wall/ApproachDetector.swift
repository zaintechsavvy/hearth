@preconcurrency import AVFoundation
import Vision

/// Watches the front camera at two frames a second for a person's upper body, and reports one seen in two frames running.
/// It runs only while the screen rests, and never keeps or sends a frame.
@MainActor
final class ApproachDetector {
    var onPerson: (() -> Void)?
    private var reader: FrameReader?

    func start() {
        guard reader == nil, AVCaptureDevice.authorizationStatus(for: .video) != .denied else { return }
        let reader = FrameReader { [weak self] in Task { @MainActor in self?.onPerson?() } }
        self.reader = reader
        DisplayHolds.track(reader.session)
        AVCaptureDevice.requestAccess(for: .video) { granted in
            guard granted else { return }
            reader.run()
        }
    }

    func stop() {
        reader?.halt()
        reader = nil
    }
}

private final class FrameReader: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    private static let interval: TimeInterval = 0.5
    private static let confidence: Float = 0.6

    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "hearth.approach")
    private let seen: @Sendable () -> Void
    private var lastFrame = Date.distantPast
    private var streak = 0
    private var halted = false

    init(seen: @escaping @Sendable () -> Void) {
        self.seen = seen
    }

    func run() {
        queue.async { [self] in
            guard !halted, let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front), let input = try? AVCaptureDeviceInput(device: camera) else { return }
            session.beginConfiguration()
            session.sessionPreset = .low
            let output = AVCaptureVideoDataOutput()
            output.alwaysDiscardsLateVideoFrames = true
            output.setSampleBufferDelegate(self, queue: queue)
            if session.canAddInput(input) { session.addInput(input) }
            if session.canAddOutput(output) { session.addOutput(output) }
            session.commitConfiguration()
            session.startRunning()
        }
    }

    func halt() {
        queue.async { [self] in
            halted = true
            session.stopRunning()
        }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard !halted, Date().timeIntervalSince(lastFrame) >= Self.interval, let pixels = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        lastFrame = Date()
        let request = VNDetectHumanRectanglesRequest()
        request.upperBodyOnly = true
        try? VNImageRequestHandler(cvPixelBuffer: pixels, orientation: .leftMirrored).perform([request])
        let person = request.results?.contains { $0.confidence >= Self.confidence && $0.boundingBox.height > 0.25 } ?? false
        streak = person ? streak + 1 : 0
        guard streak == 2 else { return }
        seen()
    }
}
