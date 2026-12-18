import AppKit
import AVFoundation
import ApplicationServices
import HandControl
import Observation

@MainActor @Observable
final class Controller {
    enum Source { case off, starting, live, demo, finished }
    enum Help { case camera, accessibility }
    struct Notice: Identifiable {
        let id = UUID()
        let title: String
        let text: String
        var help: Help?
    }

    private(set) var source = Source.off
    private(set) var phase = Phase.absent
    private(set) var multipleHands = false
    private(set) var hand: Hand?
    private(set) var preview: CGImage?
    private(set) var practice = Practice()
    private(set) var progress = 0.0
    private(set) var devices: [CameraChoice] = []
    private(set) var settings: GestureSettings
    private(set) var mouse: Mouse?
    var deviceID = ""
    var notice: Notice?

    var controlsMac: Bool { mouse != nil }
    var demoActive: Bool { source == .demo || source == .finished }
    var cameraActive: Bool { source == .live || source == .starting }
    var cameraName: String { devices.first { $0.id == deviceID }?.name ?? "Kies camera" }

    private let camera = Camera()
    private let shortcut = StopShortcut()
    private var engine: GestureEngine
    private var generation = 0
    private var lastFrame = 0.0
    private var timer: Timer?
    private var demoIndex = 0
    private var awaitingRest = false
    private var lastTrustCheck = 0.0
    private var uptime: Double { ProcessInfo.processInfo.systemUptime }

    init() {
        let defaults = UserDefaults.standard
        let initial = GestureSettings(sensitivity: defaults.object(forKey: "sensitivity") as? Double ?? 0.5,
                                      range: defaults.object(forKey: "range") as? Double ?? 0.5)
        settings = initial
        engine = GestureEngine(settings: initial)
        reloadDevices()
    }

    func reloadDevices() {
        devices = CameraChoice.available()
        if !devices.contains(where: { $0.id == deviceID }) { deviceID = devices.first?.id ?? "" }
    }

    func configure(_ value: GestureSettings) {
        guard !controlsMac, source != .demo else { return }
        resetTracking()
        settings = value
        engine = GestureEngine(settings: value)
        UserDefaults.standard.set(value.sensitivity, forKey: "sensitivity")
        UserDefaults.standard.set(value.range, forKey: "range")
    }

    func startCamera() {
        stop()
        source = .starting
        practice = Practice()
        let id = generation
        Task { [weak self] in
            var access = AVCaptureDevice.authorizationStatus(for: .video)
            if access == .notDetermined {
                access = await AVCaptureDevice.requestAccess(for: .video) ? .authorized : .denied
            }
            guard let self, self.generation == id, self.source == .starting else { return }
            guard access == .authorized else {
                self.stop()
                self.notice = Notice(title: "Geef toegang tot de camera",
                    text: "Schakel Mouse Control in bij Privacy en beveiliging → Camera. Start daarna de camera opnieuw.",
                    help: .camera)
                return
            }
            self.reloadDevices()
            guard !self.deviceID.isEmpty else {
                self.stop()
                self.notice = Notice(title: "Geen camera gevonden", text: "Sluit een camera aan en probeer het opnieuw.")
                return
            }
            self.lastFrame = self.uptime
            self.startTimer(interval: 0.08) { $0.checkStream() }
            self.camera.start(deviceID: self.deviceID) { [weak self] result in
                guard let self, self.generation == id, self.cameraActive else { return }
                switch result {
                case let .frame(frame): self.accept(frame)
                case let .failed(text):
                    self.stop()
                    self.notice = Notice(title: "Camera gestopt", text: text)
                }
            }
        }
    }

    private func accept(_ frame: CameraFrame) {
        // Never replay old movements after a blocked UI or a stalled camera.
        let now = uptime
        guard now - frame.time < 0.25, frame.time >= lastFrame else { return }
        if controlsMac, frame.time - lastFrame > 0.25 { endControl() }
        lastFrame = frame.time
        source = .live
        preview = frame.preview
        hand = frame.hand
        multipleHands = frame.multiple
        if frame.multiple {
            resetTracking()
            return
        }
        if controlsMac {
            if now - lastTrustCheck > 0.5 {
                lastTrustCheck = now
                guard Self.allowed else {
                    endControl()
                    explainAccess()
                    return
                }
            }
            if mouse?.isDown == false, CGEventSource.buttonState(.combinedSessionState, button: .left) {
                resetTracking()
                return
            }
        }
        let output = engine.step(hand, at: frame.time)
        if awaitingRest {
            if output.phase == .resting || output.phase == .absent {
                awaitingRest = false
            }
            resetTracking()
            return
        }
        route(output)
    }

    private func checkStream() {
        guard cameraActive else { return }
        let delay = uptime - lastFrame
        if delay > 0.25 {
            endControl()
            resetTracking()
            preview = nil
            hand = nil
            multipleHands = false
        }
        if delay > (source == .starting ? 8 : 2.5) {
            stop()
            notice = Notice(title: "Geen camerabeeld", text: "Controleer je camera of kies een andere camera.")
        }
    }

    private static var allowed: Bool { AXIsProcessTrusted() && CGPreflightPostEventAccess() }

    func enableControl() {
        guard source == .live, uptime - lastFrame < 0.25, !controlsMac else { return }
        guard Self.allowed else {
            _ = CGRequestPostEventAccess()
            explainAccess()
            return
        }
        guard shortcut.register() else {
            notice = Notice(title: "Stoptoets is bezet", text: "Maak ⌃⌥M vrij. Tot dan blijf je in de oefenstand.")
            return
        }
        resetTracking()
        mouse = Mouse()
        awaitingRest = true
    }

    private func explainAccess() {
        notice = Notice(title: "Geef toestemming voor muisbediening",
            text: "Schakel Mouse Control in bij Privacy en beveiliging → Toegankelijkheid. Kies daarna opnieuw ‘Mac bedienen’.",
            help: .accessibility)
    }

    func openSettings(_ help: Help) {
        let pane = help == .camera ? "Camera" : "Accessibility"
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_\(pane)") {
            NSWorkspace.shared.open(url)
        }
    }

    func endControl() {
        guard controlsMac else { return }
        resetTracking()
        mouse?.release()
        mouse = nil
        awaitingRest = false
        shortcut.unregister()
    }

    func stop() {
        generation += 1
        timer?.invalidate()
        timer = nil
        endControl()
        resetTracking()
        if cameraActive { camera.stop() }
        source = .off
        hand = nil
        preview = nil
        multipleHands = false
        engine = GestureEngine(settings: settings)
    }

    private func route(_ output: GestureOutput) {
        phase = output.phase
        progress = output.pushProgress
        for event in output.events {
            if let mouse, source == .live {
                if !mouse.receive(event) { endControl(); return }
            } else {
                practice.receive(event)
            }
        }
    }

    private func resetTracking() { route(engine.reset()) }

    func resetPractice() {
        guard !controlsMac else { return }
        if demoActive { stop() }
        resetTracking()
        practice = Practice()
    }

    func playDemo() {
        stop()
        practice = Practice()
        engine = GestureEngine()
        source = .demo
        demoIndex = 0
        advanceDemo()
        startTimer(interval: 1.0 / 30) { $0.advanceDemo() }
    }

    private func advanceDemo() {
        guard source == .demo else { return }
        let time = Double(demoIndex) / 30
        hand = Demo.hand(at: time)
        route(engine.step(hand, at: time))
        demoIndex += 1
        if time >= Demo.duration {
            timer?.invalidate()
            timer = nil
            source = .finished
        }
    }

    private func startTimer(interval: Double, action: @MainActor @escaping @Sendable (Controller) -> Void) {
        timer?.invalidate()
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { if let self { action(self) } }
        }
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    var feedback: String {
        if awaitingRest { return "Open eerst je hand" }
        if multipleHands { return "Laat één hand zien" }
        switch source {
        case .off: return "Camera uit"
        case .starting: return "Camera start…"
        case .finished: return "Demo klaar"
        default: break
        }
        switch phase {
        case .absent: return "Geen hand in beeld"
        case .resting: return "Hand in rust"
        case .aiming: return "Wijs even stil"
        case .pointing: return "Aanwijzen"
        case .pushing: return "Duwen"
        case .clicked: return "Geklikt"
        case .gripping: return "Knijpen"
        case .dragging: return "Slepen"
        }
    }
}
