import CoreGraphics
import Foundation
import Testing
@testable import HandControl

private let center = CGPoint(x: 0.43, y: 0.48)
private let pointing = Demo.pose(at: center)
private let touching = Demo.pose(at: center, tap: 1)

/// Offset the whole hand in 720p camera pixels, independent of the selected cursor range.
private func sample(_ pixels: Double, tap: Double = 0, pinch: Double = 0) -> Hand {
    var hand = Demo.pose(at: center, pinch: pinch, tap: tap)
    hand.points = hand.points.mapValues { CGPoint(x: $0.x + pixels / 1280, y: $0.y) }
    return hand
}

private struct Session {
    let fps: Int
    var engine: GestureEngine
    var events = [PointerEvent]()
    var frame = 0
    var locked = false

    init(fps: Int = 30, settings: GestureSettings = .init()) {
        self.fps = fps
        self.engine = GestureEngine(settings: settings)
    }

    mutating func feed(_ hand: Hand?, seconds: Double = 0) {
        for _ in 0..<max(1, Int((seconds * Double(fps)).rounded())) {
            let result = engine.step(hand, at: Double(frame) / Double(fps))
            frame += 1
            locked = result.targetLocked
            events += result.events
        }
    }

    var clicks: [PointerEvent] { events.filter { $0.kind == .click } }
}

@Test(arguments: [12, 24, 30, 60], [0.0, 0.5, 1.0])
func middleTapFreezesThePointBeforeContactAndUntilRelease(fps: Int, range: Double) throws {
    var s = Session(fps: fps, settings: .init(range: range))
    s.feed(pointing, seconds: 0.68)
    #expect(s.locked)
    let target = try #require(s.events.last?.point)
    s.events.removeAll()
    // Reproduce the reported drift before the fingers actually start to close.
    s.feed(sample(8), seconds: 0.233)
    s.feed(sample(9, tap: 0.58), seconds: 0.08)
    s.feed(sample(12, tap: 1), seconds: 1.0)
    s.feed(sample(9, tap: 0.52), seconds: 0.08)
    s.feed(sample(5), seconds: 0.07)
    s.feed(pointing, seconds: 0.4)
    #expect(s.events == [PointerEvent(.click, target)])
    s.feed(touching, seconds: 0.2)
    #expect(s.events == [PointerEvent(.click, target), PointerEvent(.click, target)])
}

@Test func noClickOnEntryOrOnForwardMotion() {
    var s = Session()
    s.feed(touching, seconds: 1)
    s.feed(pointing, seconds: 0.6)
    for i in 1...9 { s.feed(Demo.pose(at: center, push: Double(i) / 9)) }
    s.feed(pointing, seconds: 0.6)
    for i in 1...9 { s.feed(Demo.pose(at: center, scale: 1 + 0.025 * Double(i))) }
    #expect(s.events.allSatisfy { $0.kind == .move })
    #expect(s.clicks.isEmpty)
}

@Test func closedFingersOnEntryPromptForSeparationBeforeAiming() {
    var engine = GestureEngine()
    let closed = (0...16).map { engine.step(touching, at: Double($0) / 30) }
    #expect(closed.last?.needsSeparation == true)
    #expect(closed.allSatisfy { !$0.targetLocked })
    let opened = (17...32).map { engine.step(pointing, at: Double($0) / 30) }
    #expect(opened.last?.needsSeparation == false)
    #expect(opened.last?.targetLocked == true)
    #expect((closed + opened).flatMap(\.events).allSatisfy { $0.kind == .move })
}

@Test func tapSensitivityChangesTheGapForContact() throws {
    var strict = Session(settings: .init(tapSensitivity: 0))
    var relaxed = Session(settings: .init(tapSensitivity: 1))
    let near = Demo.pose(at: center, tap: 0.8)
    let gap = try #require(Pose(near)?.middleGap)
    #expect((0.13...0.26).contains(gap))
    for (hand, seconds) in [(pointing, 0.6), (near, 0.2)] {
        strict.feed(hand, seconds: seconds)
        relaxed.feed(hand, seconds: seconds)
    }
    #expect(strict.clicks.isEmpty)
    #expect(relaxed.clicks.count == 1)
    strict.feed(touching, seconds: 0.2)
    #expect(strict.clicks.count == 1)
}

@Test func tapCannotBeConfirmedByOneFrameOrMissingLandmarks() {
    for joint in [Hand.Joint.middleTip, .thumbTip, .indexTip, .wrist] {
        var s = Session()
        s.feed(pointing, seconds: 0.65)
        s.feed(touching)
        var lost = touching
        lost.points[joint] = nil
        s.feed(lost)
        s.feed(touching, seconds: 0.4)
        #expect(s.clicks.isEmpty)
        s.feed(pointing, seconds: 0.5)
        s.feed(touching, seconds: 0.2)
        #expect(s.clicks.count == 1)
    }
}

@Test func tapRequiresSeparationEvenAfterFlicker() {
    var s = Session()
    s.feed(pointing, seconds: 0.6)
    s.feed(touching, seconds: 0.3)
    s.feed(pointing)
    s.feed(touching, seconds: 0.24)
    s.feed(nil)
    s.feed(touching, seconds: 0.35)
    #expect(s.clicks.count == 1)
    #expect(s.events.map(\.kind) == [.move, .click])
}

@Test func movingOrChangingTheTargetDuringATapCancelsIt() {
    var s = Session()
    s.feed(pointing, seconds: 0.6)
    for i in 1...9 { s.feed(sample(Double(i) * 5)) }
    s.feed(sample(45, tap: 1), seconds: 0.2)
    s.feed(sample(45), seconds: 0.5)
    s.feed(sample(45, tap: 0.65))
    s.feed(sample(0, tap: 1), seconds: 0.2)
    #expect(s.events.count > 1)
    #expect(s.clicks.isEmpty)
    s.feed(pointing, seconds: 0.7)
    let target = s.events.last?.point
    s.feed(touching, seconds: 0.2)
    #expect(s.clicks.count == 1)
    #expect(s.clicks.first?.point == target)
}

@Test func progressiveDriftJustBeforeContactPreservesTheTarget() throws {
    var session = Session()
    session.feed(pointing, seconds: 0.7)
    let target = try #require(session.events.last?.point)
    session.events.removeAll()
    // At 30 fps small lateral travel can precede a detectable change in finger gap by four frames.
    for (dx, tap) in [(1.5, 0.0), (3.6, 0.0), (5.9, 0.0), (8.6, 0.06), (7.8, 0.2),
                      (7.5, 0.42), (7.3, 0.6), (7.8, 0.8), (8.4, 0.90), (9.3, 1.0)] {
        session.feed(sample(dx, tap: tap))
    }
    session.feed(sample(8, tap: 1), seconds: 0.24)
    session.feed(pointing, seconds: 0.3)
    #expect(session.events == [PointerEvent(.click, target)])
}

@Test func tappingDoesNotStartADragAndGrippingDoesNotClick() {
    var s = Session()
    s.feed(pointing, seconds: 0.65)
    for i in 1...8 { s.feed(sample(0, tap: Double(i)/8)) }
    s.feed(touching, seconds: 0.16)
    s.feed(pointing, seconds: 0.55)
    for i in 1...10 { s.feed(sample(0, pinch: Double(i)/10)) }
    s.feed(sample(0, pinch: 1), seconds: 0.2)
    s.feed(sample(32, pinch: 1), seconds: 0.3)
    s.feed(sample(32), seconds: 0.1)
    #expect(s.events.filter { $0.kind != .drag }.map(\.kind) == [.move, .click, .down, .up])
    #expect(s.events.contains { $0.kind == .drag })
}

@Test func middleContactMustBeDeliberateAndSeparateFromTheIndex() {
    var s = Session()
    s.feed(pointing, seconds: 0.65)
    s.feed(Demo.pose(at: center, tap: 0.62), seconds: 0.9)
    s.feed(touching, seconds: 0.3)
    #expect(s.clicks.isEmpty)
    s.feed(pointing, seconds: 0.6)
    var threeTogether = Demo.pose(at: center, pinch: 1)
    threeTogether.points[.middleTip] = threeTogether.points[.thumbTip]
    s.feed(threeTogether, seconds: 0.22)
    #expect(s.clicks.isEmpty)
}

@Test func explicitPushModeIgnoresMiddleTaps() {
    var s = Session(settings: .init(clickMethod: .push))
    s.feed(pointing, seconds: 0.6)
    s.feed(touching, seconds: 0.2)
    #expect(s.events.map(\.kind) == [.move])
}

@Test func thumbMiddleDistanceWorksAcrossHandsAndCameraShapes() {
    for aspect in [4.0/3.0, 16.0/9.0] {
        for scale in [0.6, 1.0, 1.24] {
            for side: Hand.Side in [.left, .right] {
                func hand(_ amount: Double) -> Hand {
                    let source = Demo.pose(at: center, tap: amount, scale: scale, aspect: aspect)
                    let points = source.points.mapValues { CGPoint(x: side == .left ? 1 - $0.x : $0.x, y: $0.y) }
                    return Hand(points: points, aspect: aspect, side: side)
                }
                var s = Session()
                s.feed(hand(0), seconds: 0.6)
                s.feed(hand(1), seconds: 0.25)
                #expect(s.events.map(\.kind) == [.move, .click])
                #expect(s.events.last?.point == s.events.first?.point)
            }
        }
    }
}
