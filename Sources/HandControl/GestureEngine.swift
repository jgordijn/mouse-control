import CoreGraphics
import Foundation

package enum Phase: String, Sendable {
    case absent, resting, aiming, pointing, pushing, clicked, gripping, dragging
}

package struct PointerEvent: Equatable, Sendable {
    package enum Kind: String, Sendable { case move, click, down, drag, up }
    package let kind: Kind
    package let point: CGPoint

    package init(_ kind: Kind, _ point: CGPoint) {
        self.kind = kind
        self.point = point
    }
}

package struct GestureOutput: Sendable {
    package let phase: Phase
    package let events: [PointerEvent]
    package let pushProgress: Double
    package let targetLocked: Bool
}

package struct GestureSettings: Equatable, Sendable {
    package var sensitivity: Double
    package var range: Double

    package init(sensitivity: Double = 0.5, range: Double = 0.5) {
        self.sensitivity = min(1, max(0, sensitivity))
        self.range = min(1, max(0, range))
    }

    /// Keep room for the wrist below the active region.
    package var region: CGRect {
        let w = 0.74 - range * 0.32
        let h = 0.62 - range * 0.24
        return CGRect(x: 0.5 - w / 2, y: 0.39 - h / 2, width: w, height: h)
    }

    func map(_ point: CGPoint) -> CGPoint {
        CGPoint(x: (point.x - region.minX) / region.width, y: (point.y - region.minY) / region.height).clamped
    }
}

/// All times are monotonic seconds. No camera, mouse or wall-clock access here.
package struct GestureEngine {
    private struct Aim {
        let pose: Pose
        let start: Double
        var locked = false
        var correctionSince: Double?
    }

    private struct Hold {
        let grip: CGPoint
        let position: CGPoint
    }

    private var lastTime: Double?
    private var lastPose: Pose?
    private var lastSeen: Double?
    private var lastPoint: Double?
    private var pointingSince: Double?
    private var pointer: CGPoint?
    private var aim: Aim?
    private var pushStart: Double?
    private var lastPush: Double?
    private var pushConfirmed: Double?
    private var clickedAt: Double?
    private var returnedAt: Double?
    private var pinchStart: Double?
    private var hold: Hold?
    private var openingSince: Double?
    private var settings: GestureSettings

    package init(settings: GestureSettings = .init()) { self.settings = settings }

    private func output(_ phase: Phase, _ event: PointerEvent.Kind? = nil, progress: Double = 0) -> GestureOutput {
        let events: [PointerEvent]
        if let event, let pointer { events = [PointerEvent(event, pointer)] } else { events = [] }
        return GestureOutput(phase: phase, events: events, pushProgress: min(1, max(0, progress)),
                             targetLocked: aim?.locked == true && [.pointing, .pushing, .clicked].contains(phase))
    }

    @discardableResult
    package mutating func reset(_ phase: Phase = .absent) -> GestureOutput {
        let result = output(phase, hold == nil ? nil : .up)
        self = GestureEngine(settings: settings)
        return result
    }

    package mutating func step(_ hand: Hand?, at time: Double) -> GestureOutput {
        let idle: Phase = hand == nil ? .absent : .resting
        guard time.isFinite else { return reset(idle) }
        let dt = time - (lastTime ?? time)
        guard dt >= 0, dt <= 0.25 else { return reset(idle) }
        lastTime = time

        guard let hand, let pose = Pose(hand) else {
            // Vision sometimes drops one joint as a second hand enters the frame.
            // Keep the last target, but never count a gap towards confirming an action.
            if hold != nil, let lastSeen, time - lastSeen < 0.14 {
                openingSince = nil
                return output(.dragging)
            }
            if pointer != nil, let lastSeen, time - lastSeen < 0.085 {
                pinchStart = nil
                pushConfirmed = nil
                returnedAt = nil
                aim?.correctionSince = nil
                return output(clickedAt == nil ? .pointing : .clicked)
            }
            return reset(idle)
        }
        if let previous = lastPose,
           pose.palm.distance(to: previous.palm) > max(0.13, previous.scale * 0.95) {
            return reset(.resting)
        }
        lastSeen = time
        lastPose = pose
        if let hold {
            // Opening the hand must not move the item as it is dropped.
            if pose.span > 0.37 {
                if openingSince == nil { openingSince = time }
                if time - (openingSince ?? time) >= 0.035 { return reset(.resting) }
                return output(.dragging)
            }
            openingSince = nil
            let region = settings.region
            let target = CGPoint(x: hold.position.x + (pose.grip.x - hold.grip.x) / region.width,
                                 y: hold.position.y + (pose.grip.y - hold.grip.y) / region.height)
            return follow(target.clamped, dt: dt, dragging: true)
        }

        guard let cursor = pointer else {
            guard pose.pointing else { return reset(.resting) }
            if pointingSince == nil { pointingSince = time }
            guard time - (pointingSince ?? time) >= 0.12 else { return output(.aiming) }
            let start = settings.map(pose.tip)
            pointer = start
            aim = Aim(pose: pose, start: time)
            lastPoint = time
            return output(.pointing, .move)
        }

        // Once armed, a pinch is valid even if the remaining fingers unfold.
        guard pose.isolated || pose.span < 0.42 else { return reset(.resting) }

        if let clickedAt, let aim {
            let returned = pose.pointing && pose.scale < aim.pose.scale * 1.07
                && pose.reach > aim.pose.reach * 0.88
            if !returned { returnedAt = nil }
            else if returnedAt == nil { returnedAt = time }
            // Wait for the return stroke to settle before following the fingertip again.
            if time - clickedAt < 0.30 || time - (returnedAt ?? time) < 0.11 {
                if time - clickedAt > 1.3 { return reset(.resting) }
                return output(.clicked, progress: 1)
            }
            self.clickedAt = nil
            returnedAt = nil
            // The finger can still be moving sideways at the end of the return.
            // Keep the click point until the same motion rules as before the push release it.
            self.aim = Aim(pose: pose, start: time, locked: true)
            clearPush()
        }

        // Pinching has priority over pushing. Only arm it from an active pointer.
        let closing = pose.span < 0.42 || !pose.straight || (aim.map {
            pose.span < $0.pose.span * 0.94 && pose.reach < $0.pose.reach * 0.975
                && pose.thumbOffset.distance(to: $0.pose.thumbOffset) > 0.04
        } ?? false)
        if closing {
            guard time - (lastPoint ?? time) <= 0.65 else { return reset(.resting) }
            clearPush()
            if pose.span < 0.22 {
                if pinchStart == nil { pinchStart = time }
                if time - (pinchStart ?? time) >= 0.055 {
                    hold = Hold(grip: pose.grip, position: cursor)
                    return output(.dragging, .down)
                }
            } else {
                pinchStart = nil
            }
            return output(.gripping)
        }
        pinchStart = nil

        let target = settings.map(pose.tip)
        let distance = target.distance(to: cursor)
        // The last position actually sent to the mouse becomes the click point. Do not
        // follow a small initial sideways motion while waiting for evidence of depth.
        if let reference = aim, !reference.locked, time - reference.start >= 0.14,
           pose.tipDistance(to: reference.pose) < 0.065, distance < 0.005 {
            aim?.locked = true
        }
        if let started = pushStart, time - started > 0.52 {
            // A slow change of posture is a new reference distance, not a click.
            aim = nil
        }
        if let reference = aim, reference.locked, let push = push(pose, from: reference.pose) {
            if pushStart == nil { pushStart = time }
            lastPush = time
            aim?.correctionSince = nil
            if push >= 1 {
                if pushConfirmed == nil { pushConfirmed = time }
                if time - (pushConfirmed ?? time) >= 0.025 {
                    clickedAt = time
                    return output(.clicked, .click, progress: 1)
                }
            } else {
                pushConfirmed = nil
            }
            return output(.pushing, progress: push)
        }
        if aim?.locked == true, let lastPush, time - lastPush < 0.105, distance < 0.055 {
            // An intermittent depth estimate must neither confirm a click nor move its target.
            pushConfirmed = nil
            return output(.pushing)
        }
        clearPush()
        guard pose.pointing else { return reset(.resting) }
        lastPoint = time
        if aim?.locked == true {
            if distance <= 0.005 {
                aim?.correctionSince = nil
                return output(.pointing)
            }
            if distance < 0.028 {
                if aim?.correctionSince == nil { aim?.correctionSince = time }
                if time - (aim?.correctionSince ?? time) < 0.105 { return output(.pointing) }
            }
            // A deliberate correction or a larger movement releases the stationary target.
            aim = nil
        }
        if let aim, pose.tipDistance(to: aim.pose) >= 0.065
            || abs(pose.scale / aim.pose.scale - 1) >= 0.065 || abs(pose.reach / aim.pose.reach - 1) >= 0.12 {
            self.aim = nil
        }
        if aim == nil { aim = Aim(pose: pose, start: time) }
        return follow(target, dt: dt, dragging: false)
    }

    /// Two monocular cues: a straight index finger foreshortens, or the whole hand gets closer.
    /// Reject lateral motion, a closing thumb and a curling index finger.
    private func push(_ pose: Pose, from base: Pose) -> Double? {
        let growth = pose.scale / base.scale - 1
        let shortening = 1 - pose.reach / base.reach
        let displacement = pose.palm.distance(to: base.palm) / base.scale
        let widthGain = pose.palmWidth / base.palmWidth - 1
        let heightGain = pose.palmHeight / base.palmHeight - 1
        let tipShift = pose.tipDistance(to: base)
        guard pose.straight, pose.span > 0.42, pose.span > base.span * 0.47,
              pose.reach > 0.38, growth > -0.07, growth < 0.5,
              displacement < 0.47, tipShift < 0.62 else { return nil }

        // Turning the hand can enlarge one dimension without moving it towards the camera.
        let scaleScore = min(growth, min(widthGain, heightGain) + 0.035) / (0.21 - settings.sensitivity * 0.12)
        let fingerScore = shortening / (0.36 - settings.sensitivity * 0.18)
        let score = max(scaleScore, displacement < 0.24 ? fingerScore : 0)
        guard score >= 0.15, score >= 0.48 || displacement < 0.12 else { return nil }
        return score
    }

    private mutating func clearPush() {
        pushStart = nil
        lastPush = nil
        pushConfirmed = nil
    }

    private mutating func follow(_ target: CGPoint, dt: Double, dragging: Bool) -> GestureOutput {
        let phase: Phase = dragging ? .dragging : .pointing
        let previous = pointer ?? target
        let distance = previous.distance(to: target)
        let edgeX = target.x == 0 || target.x == 1
        let edgeY = target.y == 0 || target.y == 1
        guard distance > 0.003 || (edgeX && target.x != previous.x)
                || (edgeY && target.y != previous.y) else { return output(phase) }
        // Filter jitter near the target, but follow fast movements with little delay.
        let tau = max(0.014, 0.078 / (1 + distance * 48))
        var next = previous.lerp(to: target, fraction: 1 - exp(-dt / tau))
        if edgeX { next.x = target.x }
        if edgeY { next.y = target.y }
        pointer = next
        return output(phase, dragging ? .drag : .move)
    }
}
