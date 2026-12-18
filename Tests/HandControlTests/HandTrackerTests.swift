import CoreGraphics
import Foundation
import Testing
@testable import HandControl

private func sample(_ side: Hand.Side, x: Double, open: Double = 0, pinch: Double = 0,
                    push: Double = 0, scale: Double = 1) -> Hand {
    let pose = Demo.pose(at: CGPoint(x: x, y: 0.39), open: open, pinch: pinch, push: push, scale: scale)
    return Hand(points: pose.points, aspect: pose.aspect, side: side)
}

private struct Session {
    var tracker = HandTracker()
    var engine = GestureEngine()
    var events = [PointerEvent]()
    var hand: Hand?
    var frame = 0

    mutating func feed(_ hands: [Hand], count: Int = 1) {
        for _ in 0..<count {
            let time = Double(frame) / 30
            hand = tracker.select(hands, at: time)
            events += engine.step(hand, at: time).events
            frame += 1
        }
    }
}

@Test func partialHandCannotTakeOrBlockControl() {
    var session = Session(engine: GestureEngine(settings: .init(clickMethod: .push)))
    var partial = sample(.left, x: 0.77, scale: 1.3)
    partial.points[.wrist] = nil
    session.feed([partial], count: 10)
    #expect(session.events.isEmpty)
    let main = sample(.right, x: 0.36)
    for i in 0..<20 {
        session.feed(i.isMultiple(of: 2) ? [partial, main] : [main, partial])
        #expect(session.hand?.side == .right)
    }
    session.feed([partial, sample(.right, x: 0.36, push: 1)], count: 6)
    #expect(session.events.map(\.kind) == [.move, .click])
    #expect(session.events.first?.point == session.events.last?.point)
}

@Test func firstPointerWinsEvenWhenALargerHandAppears() {
    var session = Session()
    let main = sample(.left, x: 0.27)
    let other = sample(.right, x: 0.79, scale: 1.35)
    session.feed([sample(.right, x: 0.79, open: 1)], count: 12)
    session.feed([sample(.right, x: 0.79, open: 1), main], count: 20)
    session.feed([other, main], count: 10)
    #expect(session.hand?.side == .left)
    session.feed([other, sample(.left, x: 0.27, open: 1)], count: 30)
    #expect(session.hand?.side == .left)
    #expect(session.events.count == 1)
    #expect(abs((session.events.first?.point.x ?? 0) - 0.27) < 0.0001)
}

@Test func handsCanCrossWithoutTransferringThePointer() {
    var session = Session()
    session.feed([sample(.right, x: 0.25)], count: 16)
    for frame in 0...40 {
        let x = 0.25 + Double(frame) / 80
        let a = sample(.right, x: x)
        let b = sample(.left, x: 1 - x, pinch: 1)
        session.feed(frame.isMultiple(of: 2) ? [a, b] : [b, a])
        #expect(session.hand?.side == .right)
    }
    #expect(session.events.allSatisfy { $0.kind == .move })
    #expect((session.events.last?.point.x ?? 0) > 0.71)
}

@Test func locationMaintainsControlWithoutSideInformation() {
    var session = Session()
    session.feed([sample(.unknown, x: 0.3)], count: 15)
    for frame in 0...18 {
        let x = 0.3 + Double(frame) / 100
        let a = sample(.unknown, x: x)
        let b = sample(.unknown, x: 0.84, scale: 1.2)
        session.feed([b, a])
        #expect(session.hand?.points[.wrist] == a.points[.wrist])
    }
    #expect(session.events.allSatisfy { $0.kind == .move && $0.point.x <= 0.49 })
}

@Test func oneLostFrameDuringDragKeepsTheOriginalButtonDown() {
    var session = Session()
    let other = sample(.right, x: 0.31)
    let main = sample(.left, x: 0.3, pinch: 1)
    session.feed([sample(.left, x: 0.3)], count: 20)
    session.feed([main, other], count: 5)
    session.feed([other], count: 1)
    session.feed([other, main], count: 3)
    #expect(session.events.map(\.kind) == [.move, .down])
    session.feed([other, sample(.left, x: 0.37, pinch: 1)], count: 7)
    session.feed([sample(.left, x: 0.37), other], count: 4)
    #expect(session.events.contains { $0.kind == .drag })
    #expect(session.events.filter { $0.kind == .up }.count == 1)
    #expect(session.events.last?.kind == .up)
}

@Test func missingWristAsSecondHandEntersCannotUnlockClickPoint() {
    var session = Session(engine: GestureEngine(settings: .init(clickMethod: .push)))
    let other = sample(.right, x: 0.79)
    let main = sample(.left, x: 0.35)
    session.feed([main], count: 25)
    var occluded = main
    occluded.points[.wrist] = nil
    session.feed([occluded, other])
    #expect(session.hand == nil)
    for frame in 1...8 {
        let pushing = sample(.left, x: 0.363, scale: 1 + Double(frame) * 0.028)
        session.feed([other, pushing])
    }
    session.feed([main, other], count: 16)
    #expect(session.events.map(\.kind) == [.move, .click])
    #expect(session.events.first?.point == session.events.last?.point)
}

@Test func unobservedHandCannotFinishAPushOrPinch() {
    for hand in [sample(.left, x: 0.3, push: 1), sample(.left, x: 0.3, pinch: 1)] {
        var session = Session(engine: GestureEngine(settings: .init(clickMethod: .push)))
        let target = sample(.left, x: 0.3)
        session.feed([target], count: 20)
        for _ in 0..<4 {
            session.feed([hand])
            session.feed([])
        }
        session.feed([target], count: 10)
        #expect(session.events.map(\.kind) == [.move])
    }
}

@Test func losingPrimaryDropsOnceAndAnotherHandMustRearm() {
    var session = Session()
    let other = sample(.right, x: 0.72)
    session.feed([sample(.left, x: 0.3)], count: 18)
    session.feed([other, sample(.left, x: 0.3, pinch: 1)], count: 6)
    session.feed([other], count: 50)
    #expect(session.events.map(\.kind) == [.move, .down, .up])
    #expect(session.events.first?.point == session.events.last?.point)
    #expect(session.tracker.waitingForRest)
    session.feed([])
    session.feed([other], count: 16)
    #expect(session.tracker.waitingForRest)
    #expect(session.events.count == 3)
    session.feed([sample(.right, x: 0.72, open: 1)], count: 10)
    session.feed([other], count: 10)
    #expect(!session.tracker.waitingForRest)
    #expect(session.events.map(\.kind) == [.move, .down, .up, .move])
    #expect(abs((session.events.last?.point.x ?? 0) - 0.72) < 0.001)
}

@Test func clearingTheViewAllowsANewPointingHand() {
    var session = Session()
    session.feed([sample(.left, x: 0.25)], count: 16)
    #expect(session.tracker.hasActiveHand)
    session.feed([], count: 30)
    #expect(!session.tracker.hasActiveHand && !session.tracker.waitingForRest)
    session.feed([sample(.right, x: 0.77)], count: 10)
    #expect(session.events.map(\.kind) == [.move, .move])
    #expect(abs((session.events.last?.point.x ?? 0) - 0.77) < 0.001)
}

@Test func ambiguousOverlapWithoutSideInformationPausesAndRecovers() {
    var session = Session()
    let main = sample(.unknown, x: 0.5)
    session.feed([main], count: 15)
    session.feed([main, sample(.unknown, x: 0.5, pinch: 1)], count: 9)
    #expect(session.hand == nil)
    #expect(session.tracker.hasActiveHand)
    #expect(session.events.map(\.kind) == [.move])
    session.feed([sample(.unknown, x: 0.67, pinch: 1), main], count: 7)
    #expect(session.hand?.points[.indexTip] == main.points[.indexTip])
    #expect(session.events.map(\.kind) == [.move, .move])
}

@Test(arguments: [12, 24, 30, 60])
func secondHandDuringDemoDoesNotChangeAnyEvent(fps: Int) {
    var tracker = HandTracker()
    var baseline = GestureEngine()
    var actual = GestureEngine()
    var practice = Practice()
    var simultaneous = 0
    for frame in 0...(Int(Demo.duration) * fps) {
        let time = Double(frame) / Double(fps)
        let primary = Demo.hand(at: time)
        let hands = [Demo.partialHand(at: time), primary].compactMap { $0 }
        if hands.count == 2 { simultaneous += 1 }
        let selected = tracker.select(hands, at: time)
        let output = actual.step(selected, at: time)
        let reference = baseline.step(primary, at: time)
        #expect(output.events == reference.events)
        for event in output.events { practice.receive(event) }
    }
    #expect(simultaneous > 2 * fps)
    #expect(practice.clicks == 1 && practice.dropped)
}
