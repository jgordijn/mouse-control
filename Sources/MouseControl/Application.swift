import AppKit
import AVFoundation
import HandControl
import SwiftUI

@main @MainActor
struct MouseControlApp {
    static func main() {
        let app = NSApplication.shared
        if CommandLine.arguments.contains("--check-access") {
            print("Camera authorized: \(AVCaptureDevice.authorizationStatus(for: .video) == .authorized)")
            print("Mouse events authorized: \(MouseAccess.allowed)")
            print("Privacy panel: \(MouseAccess.Panel().name(dutch: false))")
            return
        }
        if CommandLine.arguments.contains("--check-camera") {
            let probe = CameraProbe()
            probe.run()
            withExtendedLifetime(probe) { app.run() }
            return
        }
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor
private final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let model = Controller()
    private var window: NSWindow!
    private var statusItem: NSStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let mainMenu = NSMenu()
        let appItem = mainMenu.addItem(withTitle: "Mouse Control", action: nil, keyEquivalent: "")
        let menu = NSMenu()
        menu.addItem(withTitle: "Over Mouse Control", action: #selector(NSApp.orderFrontStandardAboutPanel(_:)),
                     keyEquivalent: "")
        menu.addItem(.separator())
        let stop = menu.addItem(withTitle: "Stop camera en bediening", action: #selector(stopAll), keyEquivalent: "\u{1b}")
        stop.keyEquivalentModifierMask = []
        stop.target = self
        menu.addItem(withTitle: "Sluit Mouse Control", action: #selector(NSApp.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = menu
        NSApp.mainMenu = mainMenu

        let content = MainView(model: model).onChange(of: model.cameraActive) { [weak self] _, active in
            self?.setCameraIndicator(active)
        }
        let view = NSHostingView(rootView: content.ignoresSafeArea())
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1000, height: 645),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                          backing: .buffered, defer: false)
        window.title = "Mouse Control"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isReleasedWhenClosed = false
        window.contentView = view
        window.minSize = NSSize(width: 900, height: 605)
        window.delegate = self
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        NotificationCenter.default.addObserver(self, selector: #selector(stopAll),
                                                name: StopShortcut.pressed, object: nil)
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.sessionDidResignActiveNotification,
                     NSWorkspace.screensDidSleepNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(stopAll), name: name, object: nil)
        }
        if AccessRestart.requested {
            // Present the result of a new preflight. Never resume capture or mouse output.
            model.showingMouseSetup = true
        } else if CommandLine.arguments.contains("--demo") {
            model.playDemo()
        }
    }

    private func setCameraIndicator(_ active: Bool) {
        if let statusItem { NSStatusBar.system.removeStatusItem(statusItem) }
        statusItem = nil
        guard active else { return }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "hand.raised.fill", accessibilityDescription: "Stop Mouse Control")
        item.button?.toolTip = "Stop de camera en de muisbediening"
        item.button?.target = self
        item.button?.action = #selector(stopAll)
        statusItem = item
    }

    @objc private func stopAll() { model.stop() }

    func windowWillClose(_ notification: Notification) { model.stop() }
    func applicationWillTerminate(_ notification: Notification) { model.stop() }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationDidChangeScreenParameters(_ notification: Notification) { model.endControl() }
}

@MainActor
enum AccessRestart {
    private static let argument = "--recheck-access"
    static var requested: Bool { CommandLine.arguments.contains(argument) }

    static func launch() async -> Bool {
        let url = Bundle.main.bundleURL
        guard url.pathExtension == "app" else { return false }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        configuration.addsToRecentItems = false
        configuration.arguments = [argument]
        // Ask Launch Services to open this exact bundle, even when other builds exist.
        guard let app = try? await NSWorkspace.shared.openApplication(at: url, configuration: configuration)
        else { return false }
        return app.processIdentifier != ProcessInfo.processInfo.processIdentifier
            && app.bundleURL?.standardizedFileURL == url.standardizedFileURL && !app.isTerminated
    }
}

/// An explicit, read-only smoke test. Never request a permission or save a frame.
@MainActor
private final class CameraProbe {
    private let camera = Camera()
    private var count = 0
    private var first = 0.0

    func run() {
        let allowed = AVCaptureDevice.authorizationStatus(for: .video) == .authorized
        print("Camera authorized: \(allowed), mouse access: \(MouseAccess.allowed)")
        guard allowed, let device = CameraChoice.available().first else { exit(2) }
        print("Input: \(device.name)")
        camera.start(deviceID: device.id) { [self] result in
            switch result {
            case let .frame(frame):
                if count == 0 { first = frame.time }
                count += 1
                if count == 30 {
                    let rate = Int((29 / max(0.001, frame.time - first)).rounded())
                    print("Vision processed \(count) frames, \(rate) fps. No mouse output.")
                    finish(0)
                }
            case let .failed(text):
                print(text)
                finish(1)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [self] in
            print("Timed out after \(count) frames")
            finish(1)
        }
    }

    private func finish(_ status: Int32) {
        camera.stop()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { exit(status) }
    }
}
