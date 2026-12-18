import CoreGraphics
import Foundation

/// Transfer fingertip travel into screen travel. Slow movement accumulates at a
/// lower gain, so the pointer stays at the precise position when the hand stops.
struct CursorMotion {
    private(set) var filtered: CGPoint
    private var velocity: CGPoint = .zero
    private var used: CGPoint
    private var position: CGPoint
    private(set) var fine = false

    init(input: CGPoint, cursor: CGPoint) {
        filtered = input
        used = input
        position = cursor
    }

    /// Keep estimating velocity even while a click target is frozen. Otherwise
    /// the first small correction after a pause looks like a fast movement.
    mutating func observe(_ input: CGPoint, dt: Double) {
        guard dt > 0 else { return }
        let previous = filtered
        let travel = input.distance(to: previous)
        let tau = max(0.010, 0.058 / (1 + travel * 65))
        filtered = previous.lerp(to: input, fraction: 1 - exp(-dt / tau))
        if input.x == 0 || input.x == 1 { filtered.x = input.x }
        if input.y == 0 || input.y == 1 { filtered.y = input.y }

        let instant = CGPoint(x: (filtered.x - previous.x) / dt, y: (filtered.y - previous.y) / dt)
        velocity = velocity.lerp(to: instant, fraction: 1 - exp(-dt / 0.045))
    }

    mutating func advance(fineSpeed: Double) -> CGPoint {
        let speed = hypot(velocity.x, velocity.y)
        let t = min(1, max(0, (speed - 0.065) / 0.25))
        let fast = t * t * (3 - 2 * t)
        let slowGain = 0.10 + 0.90 * pow(fineSpeed, 2.5)
        let gain = slowGain + (1 - slowGain) * fast
        fine = gain < 0.68 && speed > 0.008

        // Recover the absolute camera-to-screen mapping on broad swipes. The
        // correction depends on distance travelled, never on time spent still.
        func move(_ current: Double, from previous: Double, to input: Double) -> Double {
            let delta = input - previous
            guard delta != 0 else { return current }
            let next = current + delta * gain
            let correction = (input - next) * fast * min(1, abs(delta) * 20)
            // Correct each axis independently, without reversing direction or
            // pulling a straight vertical movement sideways after fine aiming.
            let limit = 0.65 * abs(delta)
            let result = bounded(next + min(limit, max(-limit, correction)), near: input)
            return delta > 0 ? max(result, current) : min(result, current)
        }
        position = CGPoint(x: move(position.x, from: used.x, to: filtered.x),
                           y: move(position.y, from: used.y, to: filtered.y))
        used = filtered
        return position
    }

    /// Limit accumulated offset and taper it toward the display edges.
    private func bounded(_ value: Double, near input: Double) -> Double {
        let low = max(0, input - min(0.075, (1 - input) * 0.80))
        let high = min(1, input + min(0.075, input * 0.80))
        return min(high, max(low, value))
    }
}
