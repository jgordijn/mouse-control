import CoreGraphics
import Foundation
import Testing
@testable import HandControl

private let center = CGPoint(x: 0.5, y: 0.5)
private let pointing = Demo.pose(at: center)
private let closed = Demo.pose(at: center, pinch: 1)

private struct Run {
    var engine = GestureEngine()
    var time = 0.0
    var events: [PointerEvent] = []
    var phase = Phase.absent

    mutating func feed(_ hand: Hand?, _ count: Int = 1, interval: Double = 1 / 30) {
        for _ in 0..<count {
            let frame = engine.step(hand, at: time)
            phase = frame.phase
            events += frame.events
            time += interval
        }
    }

    var actions: [PointerEvent.Kind] { events.map(\.kind).filter { $0 != .move } }
}

@Test func idleHandsCannotMoveOrGrab() {
    var run = Run()
    run.feed(nil, 5)
    run.feed(Demo.pose(at: center, open: 1), 30)
    run.feed(closed, 30)
    run.feed(pointing, 3)
    run.feed(nil, 4)
    #expect(run.events.isEmpty)
}

@Test func partialOrInvalidHandIsSafe() {
    var run = Run()
    for joint in [Hand.Joint.wrist, .indexTip, .indexPIP, .indexMCP, .thumbTip, .middleMCP, .littleMCP] {
        var hand = pointing
        hand.points[joint] = nil
        run.feed(hand, 10)
    }
    var hand = pointing
    hand.points[.middleTip] = nil
    hand.points[.ringTip] = nil
    run.feed(hand, 10)
    hand = pointing
    hand.points[.indexTip] = CGPoint(x: Double.nan, y: 0.5)
    run.feed(hand, 10)
    run.feed(Demo.pose(at: center, scale: 0.2), 10)
    #expect(run.events.isEmpty)
}

@Test func aSecondExtendedFingerPausesImmediately() {
    var run = Run()
    run.feed(pointing, 20)
    let count = run.events.count
    var two = pointing
    two.points[.middleTip] = Demo.pose(at: center, open: 1).points[.middleTip]
    run.feed(two, 15)
    #expect(run.phase == .resting)
    #expect(run.events.count == count)
}

@Test func followsOnlyWhilePointing() {
    var run = Run()
    run.feed(pointing, 15)
    for i in 1...20 { run.feed(Demo.pose(at: CGPoint(x: 0.5 + Double(i) / 50, y: 0.5))) }
    run.feed(Demo.pose(at: CGPoint(x: 0.9, y: 0.5)), 10)
    #expect(abs((run.events.last?.point.x ?? 0) - 0.9) < 0.01)
    #expect(run.actions.isEmpty)
    let count = run.events.count
    run.feed(Demo.pose(at: center, open: 1), 30)
    #expect(run.events.count == count)
}

@Test func fingerPushStaysOnTargetAndNeedsRetraction() {
    var run = Run(engine: GestureEngine(settings: .init(clickMethod: .push)))
    run.feed(pointing, 20)
    for i in 1...8 { run.feed(Demo.pose(at: center, push: Double(i) / 8)) }
    run.feed(Demo.pose(at: center, push: 1), 20)
    #expect(run.actions == [.click])
    #expect(run.events.count == 2)
    #expect(run.events.first?.point == run.events.last?.point)
    run.feed(pointing, 20)
    run.feed(Demo.pose(at: center, push: 1), 6)
    #expect(run.actions == [.click, .click])
}

@Test func aForwardHandMotionCanClick() {
    var run = Run(engine: GestureEngine(settings: .init(clickMethod: .push)))
    run.feed(pointing, 20)
    for i in 1...10 { run.feed(Demo.pose(at: center, scale: 1 + Double(i) * 0.02)) }
    run.feed(Demo.pose(at: center, scale: 1.20), 8)
    #expect(run.actions == [.click])
}

@Test func smallJitterAndOneBadFrameCannotClick() {
    var run = Run(engine: GestureEngine(settings: .init(clickMethod: .push)))
    run.feed(pointing, 20)
    for i in 0..<90 {
        let jitter = sin(Double(i)) * 0.001
        run.feed(Demo.pose(at: CGPoint(x: 0.5 + jitter, y: 0.5), scale: 1 + jitter * 18))
    }
    run.feed(Demo.pose(at: center, push: 1))
    run.feed(pointing, 10)
    #expect(run.events.count == 1)
}

@Test func openingReleasesAtLastDragPointExactlyOnce() {
    var run = Run()
    run.feed(pointing, 20)
    run.feed(closed, 6)
    run.feed(Demo.pose(at: CGPoint(x: 0.56, y: 0.55), pinch: 1), 12)
    run.feed(pointing, 6)
    run.feed(nil, 5)
    #expect(run.actions.first == .down)
    #expect(run.actions.contains(.drag))
    #expect(run.actions.last == .up)
    #expect(run.actions.filter { $0 == .up }.count == 1)
    #expect(!run.actions.contains(.click))
    let lastDrag = run.events.last { $0.kind == .drag }
    #expect(lastDrag?.point == run.events.last { $0.kind == .up }?.point)
}

@Test func trackingLossAndStaleFramesRelease() {
    var run = Run()
    run.feed(pointing, 20)
    run.feed(closed, 6)
    run.feed(nil, 2)
    #expect(run.actions == [.down])
    run.feed(closed, 3)
    run.feed(nil, 10)
    #expect(run.actions == [.down, .up])
    run.feed(pointing, 20)
    run.feed(closed, 6)
    run.time += 1
    run.feed(closed, 10)
    #expect(run.actions == [.down, .up, .down, .up])
}

@Test func resetReleasesAndRequiresNewActivation() {
    var run = Run()
    run.feed(pointing, 20)
    run.feed(closed, 6)
    #expect(run.engine.reset().events.map(\.kind) == [.up])
    #expect(run.engine.reset().events.isEmpty)
    run.feed(closed, 20)
    #expect(run.phase == .resting)
}

@Test(arguments: [12, 15, 24, 30, 60], [GestureSettings.ClickMethod.middleTap, .push])
func completeDemo(fps: Int, method: GestureSettings.ClickMethod) {
    var practice = Practice()
    var engine = GestureEngine(settings: .init(clickMethod: method))
    var actions: [PointerEvent.Kind] = []
    for frame in 0...(Int(Demo.duration) * fps) {
        let t = Double(frame) / Double(fps)
        let result = engine.step(Demo.hand(at: t, clickMethod: method), at: t)
        for event in result.events {
            practice.receive(event)
            if event.kind != .move && event.kind != .drag { actions.append(event.kind) }
        }
    }
    #expect(actions == [.click, .down, .up])
    #expect(practice.clicks == 1)
    #expect(practice.dropped && !practice.grabbed)
}

@Test func fingerPushWithThumbNextToKnuckleIsNotAPinch() {
    func tucked(_ amount: Double) -> Hand {
        var hand = Demo.pose(at: center, push: amount)
        let base = hand.points[.indexMCP]!
        hand.points[.thumbTip] = CGPoint(x: base.x - 0.016, y: base.y - 0.025)
        return hand
    }
    var run = Run(engine: GestureEngine(settings: .init(clickMethod: .push)))
    run.feed(tucked(0), 20)
    for i in 1...8 { run.feed(tucked(Double(i) / 8)) }
    run.feed(tucked(1), 5)
    #expect(run.actions == [.click])
}

@Test(arguments: [12, 24, 30, 60])
func realPinchTransitionFreezesTheTarget(fps: Int) {
    var run = Run()
    let dt = 1 / Double(fps)
    run.feed(pointing, fps, interval: dt)
    let steps = fps / 2
    for i in 1...steps {
        run.feed(Demo.pose(at: center, pinch: Double(i) / Double(steps)), interval: dt)
    }
    run.feed(closed, 4, interval: dt)
    #expect(run.actions.first == .down)
    #expect(!run.actions.contains(.click))
    let point = run.events.first { $0.kind == .down }?.point
    #expect((point?.distance(to: center) ?? 1) < 0.006)
}

@Test func sidewaysMotionWithSmallScaleChangesDoesNotStall() {
    var run = Run(engine: GestureEngine(settings: .init(clickMethod: .push, fineSpeed: 1)))
    run.feed(pointing, 20)
    for i in 1...16 {
        let target = CGPoint(x: 0.5 + 0.004 * Double(i), y: 0.5)
        run.feed(Demo.pose(at: target, scale: 1.035))
    }
    #expect(run.actions.isEmpty)
    #expect((run.events.last?.point.x ?? 0) > 0.55)
}

@Test func aHoldAtNewDistanceCanResumePointing() {
    var run = Run(engine: GestureEngine(settings: .init(clickMethod: .push)))
    run.feed(pointing, 20)
    run.feed(Demo.pose(at: center, scale: 1.08), 18)
    #expect(run.phase == .pointing)
    #expect(run.actions.isEmpty)
}

@Test func aPinchDoesNotRequireTheOtherFingersToStayFolded() {
    var run = Run()
    let openPinch = Demo.pose(at: center, open: 1, pinch: 1)
    run.feed(openPinch, 30)
    #expect(run.events.isEmpty)
    run.feed(pointing, 20)
    run.feed(openPinch, 6)
    run.feed(Demo.pose(at: center, open: 1), 5)
    #expect(run.actions == [.down, .up])
}

@Test func missingJointNeitherClicksNorContinuesMoving() {
    var run = Run()
    run.feed(pointing, 15)
    var unknown = Demo.pose(at: center, push: 1)
    unknown.points[.wrist] = nil
    run.feed(unknown, 1)
    #expect(run.phase == .pointing)
    run.feed(unknown, 5)
    #expect(run.phase == .resting)
    #expect(run.events.count == 1)
}

@Test func openingMidPinchAndSidewaysJumpsAreSafe() {
    var run = Run()
    run.feed(pointing, 25)
    run.feed(closed, 1)
    run.feed(pointing, 10)
    #expect(run.actions.isEmpty)
    run.feed(closed, 8)
    run.feed(Demo.pose(at: CGPoint(x: 0.97, y: 0.3), pinch: 1), 8)
    #expect(run.actions == [.down, .up])
}

@Test(arguments: [0.0, 0.5, 1.0])
func reachesBothScreenEdges(range: Double) {
    var run = Run(engine: GestureEngine(settings: GestureSettings(range: range)))
    run.feed(pointing, 20)
    for i in 1...25 {
        let v = 0.50 - 0.027 * Double(i)
        run.feed(Demo.pose(at: CGPoint(x: v, y: v)))
    }
    #expect(run.events.last?.point == .zero)
    for i in 1...50 {
        let v = -0.175 + 0.027 * Double(i)
        run.feed(Demo.pose(at: CGPoint(x: v, y: 0.5)))
    }
    #expect(run.events.last?.point.x == 1)
    #expect(run.actions.isEmpty)
}

@Test func tuningChangesThePushThreshold() {
    var low = Run(engine: GestureEngine(settings: GestureSettings(clickMethod: .push, sensitivity: 0)))
    var high = Run(engine: GestureEngine(settings: GestureSettings(clickMethod: .push, sensitivity: 1)))
    low.feed(pointing, 20)
    high.feed(pointing, 20)
    low.feed(Demo.pose(at: center, scale: 1.12), 6)
    high.feed(Demo.pose(at: center, scale: 1.12), 6)
    #expect(low.actions.isEmpty)
    #expect(high.actions == [.click])
}
