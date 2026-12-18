import AppKit
import AVFoundation
import HandControl
import Observation

@MainActor @Observable
final class Controller {
    enum Source { case off, starting, live, demo, finished }
    struct Notice: Identifiable {
        let id = UUID()
        let title: String
        let text: String
        var cameraSettings = false
    }

    private(set) var source = Source.off
    private(set) var phase = Phase.absent
    private var handCount = 0
    private(set) var demoOtherHand: Hand?
    private(set) var targetLocked = false
    private(set) var fineMovement = false
    private(set) var needsSeparation = false
    private(set) var hand: Hand?
    private(set) var preview: CGImage?
    private(set) var practice = Practice()
    private(set) var progress = 0.0
    private(set) var devices: [CameraChoice] = []
    private(set) var settings: GestureSettings
    private(set) var mouse: Mouse?
    var deviceID = ""
    var notice: Notice?
    var showingMouseSetup = false

    var controlsMac: Bool { mouse != nil }
    var ignoringOtherHand: Bool { hand != nil && handCount > 1 }
    var demoActive: Bool { source == .demo || source == .finished }
    var cameraActive: Bool { source == .live || source == .starting }
    var cameraName: String { devices.first { $0.id == deviceID }?.name ?? "Kies camera" }

    private let camera = Camera()
    private let shortcut = StopShortcut()
    private var clickRing: ClickRing?
    private var engine: GestureEngine
    private var tracker = HandTracker()
    private var generation = 0
    private var lastFrame = 0.0
    private var timer: Timer?
    private var demoIndex = 0
    private var awaitingRest = false
    private var lastTrustCheck = 0.0
    private var uptime: Double { ProcessInfo.processInfo.systemUptime }

    init() {
        let defaults = UserDefaults.standard
        let method = defaults.string(forKey: "clickMethod").flatMap(GestureSettings.ClickMethod.init(rawValue:))
        let initial = GestureSettings(clickMethod: method ?? .middleTap,
                                      tapSensitivity: defaults.object(forKey: "tapSensitivity") as? Double ?? 0.5,
                                      sensitivity: defaults.object(forKey: "sensitivity") as? Double ?? 0.5,
                                      range: defaults.object(forKey: "range") as? Double ?? 0.5,
                                      fineSpeed: defaults.object(forKey: "fineSpeed") as? Double ?? 0.5,
                                      showClickRing: defaults.object(forKey: "showClickRing") as? Bool ?? true)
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
        UserDefaults.standard.set(value.clickMethod.rawValue, forKey: "clickMethod")
        UserDefaults.standard.set(value.tapSensitivity, forKey: "tapSensitivity")
        UserDefaults.standard.set(value.fineSpeed, forKey: "fineSpeed")
        UserDefaults.standard.set(value.showClickRing, forKey: "showClickRing")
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
                    cameraSettings: true)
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
        selectHand(frame.hands, at: frame.time)
        if controlsMac {
            if now - lastTrustCheck > 0.5 {
                lastTrustCheck = now
                guard MouseAccess.allowed else {
                    endControl()
                    showingMouseSetup = true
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

    private func selectHand(_ hands: [Hand], at time: Double) {
        hand = tracker.select(hands, at: time)
        handCount = hands.count
    }

    private func checkStream() {
        guard cameraActive else { return }
        let delay = uptime - lastFrame
        if delay > 0.25 {
            endControl()
            resetTracking()
            preview = nil
            hand = nil
            tracker = HandTracker()
            handCount = 0
        }
        if delay > (source == .starting ? 8 : 2.5) {
            stop()
            notice = Notice(title: "Geen camerabeeld", text: "Controleer je camera of kies een andere camera.")
        }
    }

    func enableControl() {
        guard !controlsMac, source != .demo, source != .starting else { return }
        guard MouseAccess.allowed, source == .live, uptime - lastFrame < 0.25 else {
            showingMouseSetup = true
            return
        }
        guard shortcut.register() else {
            notice = Notice(title: "Stoptoets is bezet", text: "Maak ⌃⌥M vrij. Tot dan blijf je in de oefenstand.")
            return
        }
        resetTracking()
        mouse = Mouse()
        if settings.showClickRing { clickRing = ClickRing() }
        awaitingRest = true
    }

    func openCameraSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Camera") {
            NSWorkspace.shared.open(url)
        }
    }

    func endControl() {
        guard controlsMac else { return }
        resetTracking()
        mouse?.release()
        mouse = nil
        clickRing = nil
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
        tracker = HandTracker()
        handCount = 0
        demoOtherHand = nil
        engine = GestureEngine(settings: settings)
    }

    private func route(_ output: GestureOutput) {
        phase = output.phase
        progress = output.clickProgress
        targetLocked = output.targetLocked
        fineMovement = output.fineMovement
        needsSeparation = output.needsSeparation
        for event in output.events {
            if let mouse, source == .live {
                if !mouse.receive(event) { endControl(); return }
            } else {
                practice.receive(event)
            }
        }
        if output.targetLocked, source == .live, hand != nil, let point = mouse?.lastPosition {
            clickRing?.show(at: point, clicked: output.phase == .clicked)
        } else {
            clickRing?.hide()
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
        engine = GestureEngine(settings: GestureSettings(clickMethod: settings.clickMethod))
        source = .demo
        demoIndex = 0
        advanceDemo()
        startTimer(interval: 1.0 / 30) { $0.advanceDemo() }
    }

    private func advanceDemo() {
        guard source == .demo else { return }
        let time = Double(demoIndex) / 30
        demoOtherHand = Demo.partialHand(at: time)
        selectHand([demoOtherHand, Demo.hand(at: time, clickMethod: settings.clickMethod)].compactMap { $0 }, at: time)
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
        if hand == nil, handCount > 0 {
            if tracker.waitingForRest { return "Open je hand en wijs opnieuw" }
            if tracker.hasActiveHand { return "Laat je wijshand zien" }
            return "Houd je hand en pols in beeld"
        }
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
        case .pointing:
            if targetLocked { return "Klikpunt vast" }
            if settings.clickMethod == .middleTap, hand?.points[.middleTip] == nil {
                return "Laat je middelvinger zien"
            }
            if needsSeparation { return "Houd je duim los" }
            return fineMovement ? "Fijn richten" : "Aanwijzen"
        case .tapping: return "Vingertik"
        case .pushing: return "Duwen"
        case .clicked: return "Geklikt"
        case .gripping: return "Knijpen"
        case .dragging: return "Slepen"
        }
    }
}
