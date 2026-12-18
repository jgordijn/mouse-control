import CoreGraphics
import Foundation

/// Select a controlling hand from observations whose order can change on each frame.
/// A resting hand does not take ownership until its index finger points.
package struct HandTracker {
    private struct Candidate {
        let hand: Hand
        let pose: Pose

        init?(_ hand: Hand) {
            guard hand.points.count >= 10, let pose = Pose(hand) else { return nil }
            self.hand = hand
            self.pose = pose
        }

        // At acquisition prefer a clear pointing gesture, then visibility and palm size.
        var priority: Double {
            (pose.pointing ? 2 : 0) + Double(hand.points.count) / 21 + min(pose.scale, 0.4)
        }
    }

    private struct Track {
        let palm: CGPoint
        let velocity: CGPoint
        let scale: Double
        let side: Hand.Side
        let time: Double

        init(_ candidate: Candidate, at time: Double, previous: Track? = nil) {
            palm = candidate.pose.palm
            scale = candidate.pose.scale
            self.time = time
            if let previous, previous.side != .unknown { side = previous.side }
            else { side = candidate.hand.side }
            if let previous, time - previous.time > 0.001, time - previous.time < 0.14 {
                let dt = time - previous.time
                let speed = CGPoint(x: (palm.x - previous.palm.x) / dt, y: (palm.y - previous.palm.y) / dt)
                velocity = previous.velocity.lerp(to: speed, fraction: 0.55)
            } else {
                velocity = .zero
            }
        }

        func cost(_ candidate: Candidate, at time: Double) -> Double? {
            let other = candidate.hand.side
            guard side == .unknown || other == .unknown || side == other else { return nil }
            let dt = min(time - self.time, 0.075)
            let prediction = CGPoint(x: palm.x + velocity.x * dt, y: palm.y + velocity.y * dt)
            let ratio = candidate.pose.scale / scale
            let distance = prediction.distance(to: candidate.pose.palm)
            guard (0.57...1.75).contains(ratio), distance <= max(0.08, scale * 0.95),
                  palm.distance(to: candidate.pose.palm) <= max(0.13, scale * 0.95) else { return nil }
            let unknownSide = side != .unknown && other == .unknown
            let incomplete = Double(max(0, 15 - candidate.hand.points.count)) * 0.06
            return distance / scale + 0.45 * abs(log(ratio)) + (unknownSide ? 0.22 : 0) + incomplete
        }
    }

    private var active: Track?
    private var emptySince: Double?
    package var hasActiveHand: Bool { active != nil }
    package private(set) var waitingForRest = false

    package init() {}

    package mutating func select(_ hands: [Hand], at time: Double) -> Hand? {
        guard time.isFinite else { self = Self(); return nil }
        let candidates = hands.compactMap(Candidate.init)
        if let track = active {
            let elapsed = time - track.time
            guard elapsed >= 0 else { self = Self(); return nil }
            if elapsed < 0.55 {
                let matches = candidates.compactMap { candidate -> (Candidate, Double)? in
                    guard let cost = track.cost(candidate, at: time) else { return nil }
                    return (candidate, cost)
                }.sorted { $0.1 < $1.1 }
                guard let best = matches.first else { return nil }
                // During an ambiguous crossing, pause rather than assigning a drag to a different hand.
                if matches.count > 1, matches[1].1 - best.1 < 0.08 { return nil }
                active = Track(best.0, at: time, previous: track)
                return best.0.hand
            }
            active = nil
            // A second hand already pointing when the first disappears must not take over.
            waitingForRest = true
        }
        if waitingForRest {
            if hands.isEmpty {
                // A short detection gap is common when the other hand is partly in view.
                if emptySince == nil { emptySince = time }
                guard time - (emptySince ?? time) >= 0.2 else { return nil }
            } else {
                emptySince = nil
                guard !candidates.isEmpty, candidates.allSatisfy({
                    !$0.pose.pointing && $0.pose.span > 0.42
                }) else { return nil }
            }
            emptySince = nil
            waitingForRest = false
        }
        guard let best = candidates.max(by: { $0.priority < $1.priority }) else { return nil }
        if best.pose.pointing { active = Track(best, at: time) }
        return best.hand
    }
}
