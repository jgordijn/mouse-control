import AppKit

/// A visual cue at the same display point as the last event sent to the Mac.
/// The panel must leave focus, clicks and window selection with the user's app.
@MainActor
final class ClickRing {
    private final class Panel: NSPanel {
        override var canBecomeKey: Bool { false }
        override var canBecomeMain: Bool { false }

        // Let the ring extend beyond the display instead of shifting its centre
        // away from a target in the menu bar or at an edge.
        override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
    }

    private final class RingView: NSView {
        var clicked = false

        override func draw(_ dirtyRect: NSRect) {
            let ring = NSBezierPath(ovalIn: bounds.insetBy(dx: 4, dy: 4))
            NSColor.white.withAlphaComponent(0.94).setStroke()
            ring.lineWidth = 4
            ring.stroke()
            let color = clicked ? NSColor(calibratedRed: 0.96, green: 0.57, blue: 0.12, alpha: 1)
                                : NSColor(calibratedRed: 0, green: 0.45, blue: 0.41, alpha: 1)
            color.setStroke()
            ring.lineWidth = 2
            ring.stroke()
        }
    }

    private let ring = RingView(frame: NSRect(x: 0, y: 0, width: 40, height: 40))
    private let panel: Panel

    init() {
        panel = Panel(contentRect: ring.bounds, styleMask: [.borderless, .nonactivatingPanel],
                      backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.isExcludedFromWindowsMenu = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]
        panel.animationBehavior = .none
        panel.contentView = ring
    }

    func show(at point: CGPoint, clicked: Bool) {
        // Quartz measures from the top left. AppKit measures from the bottom left.
        let origin = NSPoint(x: point.x - ring.bounds.midX,
                             y: CGDisplayBounds(CGMainDisplayID()).maxY - point.y - ring.bounds.midY)
        if panel.frame.origin != origin { panel.setFrameOrigin(origin) }
        if ring.clicked != clicked {
            ring.clicked = clicked
            ring.needsDisplay = true
        }
        if !panel.isVisible { panel.orderFrontRegardless() }
    }

    func hide() {
        if panel.isVisible { panel.orderOut(nil) }
    }
}
