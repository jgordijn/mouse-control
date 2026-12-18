import CoreGraphics
import Foundation

/// Only the live, explicitly enabled controller creates a system mouse.
/// Keep the button state separate from recognition so an interrupted session can always release it.
@MainActor
package final class Mouse {
    private let send: (CGEvent) -> Void
    private let display: () -> CGRect
    private var held: CGPoint?
    package private(set) var lastPosition: CGPoint?
    package var isDown: Bool { held != nil }

    package init(display: @escaping () -> CGRect = { CGDisplayBounds(CGMainDisplayID()) },
                 send: @escaping (CGEvent) -> Void = { $0.post(tap: .cghidEventTap) }) {
        self.display = display
        self.send = send
    }

    @discardableResult
    package func receive(_ input: PointerEvent) -> Bool {
        let bounds = display()
        guard bounds.width >= 1, bounds.height >= 1,
              input.point.x.isFinite, input.point.y.isFinite else { return false }
        let unit = input.point.clamped
        let point = CGPoint(x: bounds.minX + unit.x * (bounds.width - 1),
                            y: bounds.minY + unit.y * (bounds.height - 1))
        switch input.kind {
        case .move:
            guard !isDown, let move = event(.mouseMoved, point) else { return false }
            send(move)
        case .click:
            guard !isDown, let down = event(.leftMouseDown, point),
                  let up = event(.leftMouseUp, point) else { return false }
            send(down)
            send(up)
        case .down:
            guard !isDown, let down = event(.leftMouseDown, point) else { return false }
            held = point
            send(down)
        case .drag:
            guard let previous = held, let drag = event(.leftMouseDragged, point) else { return false }
            drag.setDoubleValueField(.mouseEventDeltaX, value: point.x - previous.x)
            drag.setDoubleValueField(.mouseEventDeltaY, value: point.y - previous.y)
            held = point
            send(drag)
        case .up:
            return release()
        }
        lastPosition = point
        return true
    }

    @discardableResult
    package func release() -> Bool {
        guard let held else { return true }
        guard let up = event(.leftMouseUp, held) else { return false }
        self.held = nil
        send(up)
        return true
    }

    private func event(_ type: CGEventType, _ point: CGPoint) -> CGEvent? {
        let event = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: .left)
        if type != .mouseMoved { event?.setIntegerValueField(.mouseEventClickState, value: 1) }
        return event
    }
}
