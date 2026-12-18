import CoreGraphics
import Foundation

/// Coordinates are mirrored like a selfie, with the origin at the top left.
/// Distances use the image height as a unit so that camera aspect ratio does not change the gesture.
package struct Hand: Sendable {
    package enum Side: Sendable { case unknown, left, right }

    package enum Joint: CaseIterable, Sendable {
        case wrist, thumbCMC, thumbMP, thumbIP, thumbTip
        case indexMCP, indexPIP, indexDIP, indexTip
        case middleMCP, middlePIP, middleDIP, middleTip
        case ringMCP, ringPIP, ringDIP, ringTip
        case littleMCP, littlePIP, littleDIP, littleTip

        package static let chains: [[Self]] = [
            [.wrist, .thumbCMC, .thumbMP, .thumbIP, .thumbTip],
            [.wrist, .indexMCP, .indexPIP, .indexDIP, .indexTip],
            [.indexMCP, .middleMCP, .middlePIP, .middleDIP, .middleTip],
            [.middleMCP, .ringMCP, .ringPIP, .ringDIP, .ringTip],
            [.ringMCP, .littleMCP, .littlePIP, .littleDIP, .littleTip],
            [.littleMCP, .wrist],
        ]
    }

    package var points: [Joint: CGPoint]
    package let aspect: Double
    package let side: Side

    package init(points: [Joint: CGPoint], aspect: Double, side: Side = .unknown) {
        self.points = points
        self.aspect = aspect
        self.side = side
    }

    func metric(_ key: Joint) -> CGPoint? {
        guard let point = points[key], (0...1).contains(point.x), (0...1).contains(point.y) else { return nil }
        return CGPoint(x: point.x * aspect, y: point.y)
    }
}

struct Pose {
    let tip: CGPoint
    let grip: CGPoint
    let palm: CGPoint
    let thumbOffset: CGPoint
    let palmHeight: Double
    let palmWidth: Double
    let scale: Double
    let span: Double
    let middleGap: Double?
    let reach: Double
    let straight: Bool
    let isolated: Bool
    let outerFingersFolded: Bool
    let aspect: Double

    var pointing: Bool { isolated && straight && reach > 0.62 && span > 0.40 }

    init?(_ hand: Hand) {
        guard hand.aspect > 0, hand.aspect.isFinite,
              let wrist = hand.metric(.wrist), let base = hand.metric(.indexMCP),
              let middle = hand.metric(.middleMCP), let little = hand.metric(.littleMCP),
              let index = hand.metric(.indexTip), let thumb = hand.metric(.thumbTip),
              let tip = hand.points[.indexTip] else { return nil }
        let height = wrist.distance(to: middle)
        let width = base.distance(to: little)
        let scale = height * 0.6 + width * 0.5
        guard scale >= 0.055, height > 0.04, width > 0.018 else { return nil }

        self.scale = scale
        self.tip = tip
        aspect = hand.aspect
        grip = CGPoint(x: (index.x + thumb.x) / (2 * aspect), y: (index.y + thumb.y) / 2)
        palm = wrist.lerp(to: middle, fraction: 0.65)
        palmHeight = height
        palmWidth = width
        // Express the thumb relative to the index knuckle, in a basis that rotates with the palm.
        let dx = (middle.x - wrist.x) / height
        let dy = (middle.y - wrist.y) / height
        let tx = (thumb.x - base.x) / scale
        let ty = (thumb.y - base.y) / scale
        thumbOffset = CGPoint(x: tx * dx + ty * dy, y: tx * dy - ty * dx)
        span = thumb.distance(to: index) / scale
        middleGap = hand.metric(.middleTip).map { thumb.distance(to: $0) / scale }
        reach = base.distance(to: index) / scale

        // A straight finger projects to an almost straight line even during a forward push.
        if let pip = hand.metric(.indexPIP) {
            let proximal = pip.distance(to: base)
            let distal = index.distance(to: pip)
            let cosine = ((pip.x - base.x) * (index.x - pip.x) + (pip.y - base.y) * (index.y - pip.y))
                / max(0.00001, proximal * distal)
            straight = cosine > 0.62 && distal > 0.10 * scale && index.distance(to: wrist) > height * 1.15
        } else {
            straight = false
        }

        // A missing fingertip is not evidence that the finger is folded.
        var folded = 0
        var extended = 0
        var outer = 0
        for (mcp, pip, end) in [(Hand.Joint.middleMCP, Hand.Joint.middlePIP, Hand.Joint.middleTip),
                                 (.ringMCP, .ringPIP, .ringTip), (.littleMCP, .littlePIP, .littleTip)] {
            guard let root = hand.metric(mcp), let finger = hand.metric(end) else { continue }
            let out = finger.distance(to: wrist) - root.distance(to: wrist)
            let pastJoint = hand.metric(pip).map { finger.distance(to: wrist) - $0.distance(to: wrist) }
            if out > 0.40 * scale && (pastJoint ?? scale) > 0.08 * scale {
                extended += 1
            } else if out < 0.30 * scale || (pastJoint ?? scale) <= 0.08 * scale {
                folded += 1
                if end != .middleTip { outer += 1 }
            }
        }
        isolated = folded >= 2 && extended == 0
        outerFingersFolded = outer == 2
    }

    func tipDistance(to other: Pose) -> Double {
        hypot((tip.x - other.tip.x) * aspect, tip.y - other.tip.y) / other.scale
    }
}

extension CGPoint {
    func lerp(to point: CGPoint, fraction: Double) -> CGPoint {
        CGPoint(x: x + (point.x - x) * fraction, y: y + (point.y - y) * fraction)
    }

    func distance(to point: CGPoint) -> Double {
        hypot(x - point.x, y - point.y)
    }

    var clamped: CGPoint {
        CGPoint(x: min(1, max(0, x)), y: min(1, max(0, y)))
    }
}
