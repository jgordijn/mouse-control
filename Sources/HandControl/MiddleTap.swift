import CoreGraphics
import Foundation

/// A click requires a stable, open starting pose and a new thumb–middle contact.
/// All distances between fingers are in palm units. This recognizer never moves the mouse.
struct MiddleTap {
    enum Decision {
        case follow, anchor, freeze, closing(Double), click, held
    }

    private struct Aim {
        let pose: Pose
        let since: Double
        var locked = false
        var movement: (offset: CGPoint, time: Double)?

        /// A small step can be the start of a tap. Continued travel in one
        /// direction is a correction. Alternating jitter has no such direction.
        mutating func moved(_ delta: CGPoint, at time: Double) -> Bool {
            let distance = hypot(delta.x, delta.y)
            if distance < 0.0018 { movement = nil; return false }
            if distance >= (locked ? 0.022 : 0.008) { return true }
            guard let first = movement else { movement = (delta, time); return false }
            let length = hypot(first.offset.x, first.offset.y)
            let along = (delta.x * first.offset.x + delta.y * first.offset.y) / length
            if along < 0.001 { movement = (delta, time); return false }
            let elapsed = time - first.time
            if !locked { return elapsed > 0.04 && along > length + 0.0012 }
            // Give the thumb time to start closing before treating a small
            // sideways movement of the pointing finger as a new target.
            return (elapsed >= 0.115 && along > length + 0.0018 && distance > 0.0042)
                || (elapsed >= 0.28 && distance > 0.004)
        }
    }

    private var aim: Aim?
    private var approachSince: Double?
    private var contactSince: Double?
    private var clickedAt: Double?
    private var separatedSince: Double?

    var locked: Bool { aim?.locked == true || clickedAt != nil }
    var held: Bool { clickedAt != nil }
    var reference: Pose? { aim?.pose }

    mutating func interrupt() {
        // A missing measurement cannot complete a contact or release a held click.
        aim = nil
        approachSince = nil
        contactSince = nil
        separatedSince = nil
    }

    /// The middle finger may straighten a little to meet the thumb. Keep requiring
    /// the other fingers to be folded and the index to be separate from the thumb.
    func accepts(_ pose: Pose) -> Bool {
        pose.pointing || (locked && pose.outerFingersFolded && pose.straight
            && pose.reach > 0.60 && pose.span > 0.48 && (pose.middleGap ?? 1) < 0.52)
    }

    mutating func step(_ pose: Pose, at time: Double, settings: GestureSettings) -> Decision {
        let contact = settings.tapDistance
        let release = settings.releaseDistance
        guard let gap = pose.middleGap else {
            let wasClosing = approachSince != nil
            interrupt()
            return held ? .held : (wasClosing ? .freeze : .follow)
        }

        if let clickedAt {
            if gap < release || !pose.pointing { separatedSince = nil }
            else if separatedSince == nil { separatedSince = time }
            guard let separatedSince, time - separatedSince >= 0.08, time - clickedAt >= 0.18 else {
                return .held
            }
            // A tap often ends with a few pixels of residual drift. Keep the
            // original reference if the hand is returning to that same target.
            let original = aim?.pose
            self = MiddleTap()
            let reference = original.flatMap { pose.tipDistance(to: $0) < 0.13 ? $0 : nil } ?? pose
            aim = Aim(pose: reference, since: time, locked: true)
            return .anchor
        }

        guard let base = aim else {
            if gap >= release && pose.pointing { aim = Aim(pose: pose, since: time) }
            return .follow
        }

        let region = settings.region
        let delta = CGPoint(x: (pose.tip.x - base.pose.tip.x) / region.width,
                            y: (pose.tip.y - base.pose.tip.y) / region.height)
        let advance = min(0.76, max(release, (base.pose.middleGap ?? release) * 0.86))
        let closing = gap < advance && gap < (base.pose.middleGap ?? 0) - 0.065
        if !base.locked {
            // Contact on entry, or contact while moving, is never a click.
            if aim?.moved(delta, at: time) == true || gap < release || !pose.pointing {
                aim = gap >= release && pose.pointing ? Aim(pose: pose, since: time) : nil
                return .follow
            }
            guard time - base.since >= 0.16, !closing else { return .follow }
            aim = Aim(pose: pose, since: time, locked: true)
            return .anchor
        }

        if closing || (approachSince != nil && gap < release) {
            // Reject a change of target, but tolerate a small shift of the fingertip
            // while the other two fingers move. Freeze the last point actually sent.
            if approachSince == nil { approachSince = time }
            guard hypot(delta.x, delta.y) <= 0.032, pose.span > 0.48, pose.reach > 0.58,
                  pose.palm.distance(to: base.pose.palm) < base.pose.scale * 0.33,
                  time - (approachSince ?? time) <= 0.55 else {
                interrupt()
                return .freeze
            }
            aim?.movement = nil
            if gap <= contact {
                if contactSince == nil { contactSince = time }
                if time - (contactSince ?? time) >= 0.027 {
                    clickedAt = time
                    approachSince = nil
                    contactSince = nil
                    return .click
                }
            } else {
                contactSince = nil
            }
            return .closing(min(0.92, max(0, (advance - gap) / (advance - contact))))
        }

        approachSince = nil
        contactSince = nil
        guard aim?.moved(delta, at: time) == true else { return .freeze }
        aim = gap >= release && pose.pointing ? Aim(pose: pose, since: time) : nil
        return .follow
    }
}
