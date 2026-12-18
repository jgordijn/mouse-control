import CoreGraphics
import Foundation
import Testing
@testable import HandControl

private let target = CGPoint(x: 0.38, y: 0.42)

private struct Trial {
    var engine = GestureEngine(settings: .init(clickMethod: .push))
    let fps: Int
    var tick = 0
    var events = [PointerEvent]()

    mutating func point(at point: CGPoint, seconds: Double, push: Double = 0, scale: Double = 1) {
        for _ in 0..<max(1, Int((seconds * Double(fps)).rounded())) {
            let frame = engine.step(Demo.pose(at: point, push: push, scale: scale), at: Double(tick) / Double(fps))
            events += frame.events
            tick += 1
        }
    }

    var clicks: [PointerEvent] { events.filter { $0.kind == .click } }
}

@Test(arguments: [12, 24, 30, 60])
func movementJustBeforeAndDuringPushCannotMoveClick(fps: Int) throws {
    var trial = Trial(fps: fps)
    trial.point(at: target, seconds: 0.65)
    let before = try #require(trial.events.last?.point)
    trial.events.removeAll()
    // The hand starts to drift sideways before the camera can detect any change in depth.
    let shifted = CGPoint(x: target.x + 0.013, y: target.y + 0.010)
    trial.point(at: shifted, seconds: 0.069)
    trial.point(at: shifted, seconds: 0.08, push: 0.42)
    trial.point(at: shifted, seconds: 0.17, push: 1)
    trial.point(at: shifted, seconds: 0.18, push: 0.45)
    trial.point(at: shifted, seconds: 0.10)
    trial.point(at: target, seconds: 0.25)
    let click = try #require(trial.clicks.first?.point)
    let drift = hypot(2055 * (click.x - before.x), 1328 * (click.y - before.y))
    #expect(drift == 0)
    #expect(trial.events.map(\.kind) == [.click])
}

@Test func oneWeakFrameInsidePushCannotMoveTheTarget() {
    var trial = Trial(fps: 30)
    trial.point(at: target, seconds: 0.6)
    trial.events.removeAll()
    trial.point(at: target, seconds: 0.09, push: 0.65)
    trial.point(at: CGPoint(x: target.x + 0.024, y: target.y - 0.012), seconds: 0.04)
    trial.point(at: target, seconds: 0.15, push: 1)
    #expect(trial.events.map(\.kind) == [.click])
    #expect((trial.clicks.first?.point.distance(to: target) ?? 1) < 0.00001)
}

@Test func largerHandWhilePushingDoesNotShiftClickOrRebound() {
    var trial = Trial(fps: 30)
    trial.point(at: target, seconds: 0.65)
    trial.events.removeAll()
    let shifted = CGPoint(x: target.x - 0.009, y: target.y + 0.012)
    for i in 1...11 { trial.point(at: shifted, seconds: 0.033, scale: 1 + Double(i) * 0.018) }
    trial.point(at: shifted, seconds: 0.21, scale: 1.15)
    trial.point(at: shifted, seconds: 0.09, scale: 1.055)
    trial.point(at: target, seconds: 0.3)
    #expect(trial.events.map(\.kind) == [.click])
    #expect((trial.clicks.first?.point.distance(to: target) ?? 1) < 0.00001)
}

@Test func correctionAfterRestCanReachANearbyTarget() {
    var trial = Trial(engine: GestureEngine(settings: .init(clickMethod: .push, fineSpeed: 1)), fps: 30)
    trial.point(at: target, seconds: 0.55)
    let corrected = CGPoint(x: target.x + 0.013, y: target.y)
    trial.point(at: corrected, seconds: 0.55)
    let hover = trial.events.last?.point
    #expect((hover?.distance(to: corrected) ?? 1) < 0.004)
    trial.point(at: corrected, seconds: 0.12, push: 1)
    #expect(trial.clicks.first?.point == hover)
}

@Test func deliberateMotionCancelsAimAndNeverClicks() {
    var trial = Trial(fps: 30)
    trial.point(at: target, seconds: 0.55)
    let moved = CGPoint(x: target.x + 0.09, y: target.y)
    trial.point(at: moved, seconds: 0.033)
    #expect((trial.events.last?.point.x ?? 0) > target.x + 0.04)
    trial.point(at: moved, seconds: 0.06, push: 1)
    #expect(trial.clicks.isEmpty)
}
