import CoreGraphics
import Foundation

/// The virtual mouse has no access to the macOS event queue.
package struct Practice: Sendable {
    package static let destination = CGPoint(x: 0.735, y: 0.5)
    package static let size = CGSize(width: 0.345, height: 0.415)
    package static let bar = 0.095
    package private(set) var center = CGPoint(x: 0.275, y: 0.5)
    package private(set) var cursor: CGPoint?
    package private(set) var clicks = 0
    package private(set) var dropped = false
    private var offset: CGPoint?

    package var grabbed: Bool { offset != nil }
    package var frame: CGRect {
        CGRect(x: center.x - Self.size.width / 2, y: center.y - Self.size.height / 2,
               width: Self.size.width, height: Self.size.height)
    }

    package init() {}

    package mutating func receive(_ event: PointerEvent) {
        cursor = event.point
        switch event.kind {
        case .move: break
        case .click:
            if frame.contains(event.point), event.point.y >= frame.minY + Self.bar { clicks += 1 }
        case .down:
            if frame.contains(event.point), event.point.y < frame.minY + Self.bar {
                offset = CGPoint(x: center.x - event.point.x, y: center.y - event.point.y)
                dropped = false
            }
        case .drag:
            if let offset {
                let x = min(1 - Self.size.width / 2, max(Self.size.width / 2, event.point.x + offset.x))
                let y = min(1 - Self.size.height / 2, max(Self.size.height / 2, event.point.y + offset.y))
                center = CGPoint(x: x, y: y)
            }
        case .up:
            if offset != nil && center.distance(to: Self.destination) < 0.10 {
                center = Self.destination
                dropped = true
            }
            offset = nil
        }
    }
}

/// A reproducible demonstration of the same landmarks that the live detector supplies.
/// It passes through the normal gesture engine. It does not contain scripted mouse events.
package enum Demo {
    package static let duration = 10.0

    package static func hand(at time: Double, clickMethod: GestureSettings.ClickMethod = .middleTap) -> Hand? {
        guard time < duration else { return nil }
        func transition(_ start: Double, _ end: Double) -> Double {
            let t = min(1, max(0, (time - start) / (end - start)))
            return t * t * (3 - 2 * t)
        }
        let open = 1 - transition(0.9, 1.15) + transition(8.7, 9.1)
        let move = transition(1.35, 1.92)
        let fine = transition(1.92, 2.52)
        let click = transition(2.95, 3.24) - transition(3.55, 3.9)
        let raise = transition(4.35, 5.2)
        let pinch = transition(5.8, 6.12) - transition(8.15, 8.42)
        let slide = transition(6.45, 7.85)
        // A small lateral shift begins just before contact becomes detectable.
        let drift = transition(2.90, 3.02) - transition(3.75, 3.98)
        let target = CGPoint(x: 0.57 - 0.274 * move - 0.056 * fine + 0.46 * slide + 0.013 * drift,
                             y: 0.41 + 0.14 * move - 0.21 * raise - 0.065 * sin(slide * .pi) + 0.01 * drift)
        return pose(at: target, open: open, pinch: pinch,
                    push: clickMethod == .push ? click : 0, tap: clickMethod == .middleTap ? click : 0)
    }

    package static func partialHand(at time: Double) -> Hand? {
        let local = (2.1...4.3).contains(time) ? time - 2.1 : time - 6.0
        guard (0...2.2).contains(local) else { return nil }
        let inset = min(1, local * 2.5, (2.2 - local) * 2.5)
        var partial = pose(at: CGPoint(x: 1.15 - inset * 0.23, y: 0.42), open: 1)
        partial.points = partial.points.filter { $0.value.x < 0.795 && $0.key != .wrist }
        return partial.points.isEmpty ? nil : partial
    }

    package static func pose(at target: CGPoint, open: Double = 0, pinch: Double = 0,
                             push: Double = 0, tap: Double = 0, scale: Double = 1, aspect: Double = 16.0 / 9.0) -> Hand {
        let region = GestureSettings().region
        let base = CGPoint(x: region.minX + target.x * region.width,
                           y: region.minY + target.y * region.height + 0.1692)
        func point(_ x: Double, _ y: Double) -> CGPoint {
            CGPoint(x: base.x + x * 0.18 * scale / aspect, y: base.y + y * 0.18 * scale)
        }
        let length = 0.94 - push * 0.32
        var joints: [Hand.Joint: CGPoint] = [
            .wrist: point(0.32, 0.90),
            .thumbCMC: point(-0.02, 0.63), .thumbMP: point(-0.28, 0.40),
            .thumbIP: point(-0.46 + pinch * 0.12, 0.13 - pinch * 0.30),
            .thumbTip: point(-0.56 + pinch * 0.40, -0.11 - pinch * 0.40),
            .indexMCP: point(0, 0), .indexPIP: point(0, -length * 0.46 + pinch * 0.04),
            .indexDIP: point(-pinch * 0.04, -length * 0.76 + pinch * 0.15),
            .indexTip: point(-pinch * 0.10, -length + pinch * 0.41),
        ]
        for (i, chain) in Hand.Joint.chains[2...4].enumerated() {
            let x = [0.26, 0.51, 0.74][i]
            let y = [-0.04, 0.02, 0.13][i]
            let end = [-1.10, -0.95, -0.62][i]
            let spread = [0.10, 0.27, 0.40][i]
            joints[chain[1]] = point(x, y)
            joints[chain[2]] = point(x + open * spread * 0.4, y - 0.21 - open * 0.20)
            joints[chain[3]] = point(x + 0.035 + open * spread * 0.7, y - 0.035 + open * end * 0.70)
            joints[chain[4]] = point(x + open * spread, y + 0.16 + open * (end - y - 0.16))
        }
        if tap > 0 {
            joints[.thumbMP] = point(-0.28 + tap * 0.07, 0.40 - tap * 0.10)
            joints[.thumbIP] = point(-0.46 + tap * 0.30, 0.13 - tap * 0.11)
            joints[.thumbTip] = point(-0.56 + tap * 0.54, -0.11 - tap * 0.08)
            joints[.middlePIP] = point(0.26 - tap * 0.04, -0.25 - tap * 0.16)
            joints[.middleDIP] = point(0.295 - tap * 0.17, -0.075 - tap * 0.23)
            joints[.middleTip] = point(0.26 - tap * 0.24, 0.12 - tap * 0.31)
        }
        return Hand(points: joints, aspect: aspect)
    }
}
