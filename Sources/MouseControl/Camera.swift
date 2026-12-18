@preconcurrency import AVFoundation
import CoreImage
import HandControl
import Vision

struct CameraChoice: Identifiable, Hashable, Sendable {
    let id: String
    let name: String

    static func available() -> [Self] {
        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInWideAngleCamera, .external, .continuityCamera],
            mediaType: .video, position: .unspecified)
        return discovery.devices.sorted {
            $0.deviceType == .builtInWideAngleCamera && $1.deviceType != .builtInWideAngleCamera
        }.map { Self(id: $0.uniqueID, name: $0.localizedName) }
    }
}

struct CameraFrame: Sendable {
    let time: Double
    let preview: CGImage?
    let hands: [Hand]
}

enum CameraResult: Sendable {
    case frame(CameraFrame)
    case failed(String)
}

final class HandDetector {
    private let request = VNDetectHumanHandPoseRequest()

    init() { request.maximumHandCount = 2 }

    private static let joints: [Hand.Joint: VNHumanHandPoseObservation.JointName] = [
        .wrist: .wrist, .thumbCMC: .thumbCMC, .thumbMP: .thumbMP, .thumbIP: .thumbIP, .thumbTip: .thumbTip,
        .indexMCP: .indexMCP, .indexPIP: .indexPIP, .indexDIP: .indexDIP, .indexTip: .indexTip,
        .middleMCP: .middleMCP, .middlePIP: .middlePIP, .middleDIP: .middleDIP, .middleTip: .middleTip,
        .ringMCP: .ringMCP, .ringPIP: .ringPIP, .ringDIP: .ringDIP, .ringTip: .ringTip,
        .littleMCP: .littleMCP, .littlePIP: .littlePIP, .littleDIP: .littleDIP, .littleTip: .littleTip,
    ]

    func detect(_ buffer: CVPixelBuffer) throws -> [Hand] {
        try VNImageRequestHandler(cvPixelBuffer: buffer, orientation: .up).perform([request])
        let aspect = Double(CVPixelBufferGetWidth(buffer)) / Double(CVPixelBufferGetHeight(buffer))
        return (request.results ?? []).compactMap { observation in
            guard let raw = try? observation.recognizedPoints(.all) else { return nil }
            var points: [Hand.Joint: CGPoint] = [:]
            for (joint, name) in Self.joints {
                guard let p = raw[name], p.confidence >= 0.30 else { continue }
                // Camera buffers are unmirrored. Vision has its origin at the bottom left.
                points[joint] = CGPoint(x: 1 - p.location.x, y: 1 - p.location.y)
            }
            let side: Hand.Side = switch observation.chirality {
            case .left: .left
            case .right: .right
            default: .unknown
            }
            return Hand(points: points, aspect: aspect, side: side)
        }
    }
}

/// All mutable capture state, including the Vision request, lives on this serial queue.
final class Camera: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    typealias Handler = @MainActor @Sendable (CameraResult) -> Void
    private let queue = DispatchQueue(label: "nl.jgordijn.MouseControl.camera", qos: .userInitiated)
    private let detector = HandDetector()
    private let context = CIContext(options: [.cacheIntermediates: false])
    private let delivery = DispatchSemaphore(value: 1)
    private var session: AVCaptureSession?
    private var output: AVCaptureVideoDataOutput?
    private var handler: Handler?
    private var lastTime: Double = 0

    func start(deviceID: String, handler: @escaping Handler) {
        queue.async { [self] in
            shutDown()
            self.handler = handler
            guard let device = AVCaptureDevice(uniqueID: deviceID),
                  let input = try? AVCaptureDeviceInput(device: device) else {
                fail("De camera is niet beschikbaar. Kies een andere camera of probeer het opnieuw.")
                return
            }
            let session = AVCaptureSession()
            let output = AVCaptureVideoDataOutput()
            output.alwaysDiscardsLateVideoFrames = true
            output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
            if session.canSetSessionPreset(.hd1280x720) { session.sessionPreset = .hd1280x720 }
            guard session.canAddInput(input) else { fail("De camera geeft geen beeld."); return }
            session.addInput(input)
            guard session.canAddOutput(output) else { fail("Deze camera werkt niet met de app."); return }
            session.addOutput(output)
            if let connection = output.connection(with: .video), connection.isVideoMirroringSupported {
                connection.automaticallyAdjustsVideoMirroring = false
                connection.isVideoMirrored = false
            }
            self.session = session
            self.output = output
            output.setSampleBufferDelegate(self, queue: queue)
            session.startRunning()
            if !session.isRunning { fail("De camera kon niet starten. Controleer de cameratoegang.") }
        }
    }

    func stop() { queue.async { [self] in shutDown() } }

    private func shutDown() {
        handler = nil
        output?.setSampleBufferDelegate(nil, queue: nil)
        session?.stopRunning()
        output = nil
        session = nil
    }

    private func fail(_ message: String) {
        if let handler { DispatchQueue.main.async { handler(.failed(message)) } }
        shutDown()
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        let time = ProcessInfo.processInfo.systemUptime
        guard output === self.output, let handler,
              time - lastTime > 1 / 35.0, let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        lastTime = time
        autoreleasepool {
            do {
                let hands = try detector.detect(buffer)
                // Bound memory use when AppKit is busy. Drop frames instead of queuing stale gestures.
                guard delivery.wait(timeout: .now()) == .success else { return }
                let input = CIImage(cvPixelBuffer: buffer)
                let factor = min(1, 640 / input.extent.width)
                let image = input.transformed(by: CGAffineTransform(scaleX: factor, y: factor))
                let preview = context.createCGImage(image, from: image.extent)
                let frame = CameraFrame(time: time, preview: preview, hands: hands)
                DispatchQueue.main.async { [delivery] in
                    defer { delivery.signal() }
                    handler(.frame(frame))
                }
            } catch {
                fail("De handherkenning is gestopt. Start de camera opnieuw.")
            }
        }
    }
}
