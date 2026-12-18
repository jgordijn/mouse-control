import Foundation
import CoreGraphics
import Testing
@testable import HandControl

private let start = CGPoint(x: 0.35, y: 0.43)
private let width = 2055.0

private struct Path {
    var engine: GestureEngine
    let fps: Int
    var tick = 0
    var pointer = start
    var points = [CGPoint]()
    var fine = false
    var actions = [PointerEvent]()
    var locked = false

    init(fps: Int, speed: Double = 0.5, method: GestureSettings.ClickMethod = .middleTap) {
        engine = GestureEngine(settings: .init(clickMethod: method, fineSpeed: speed))
        self.fps = fps
        for _ in 0..<fps { feed(0) }
        points.removeAll()
    }

    mutating func feed(_ dx: Double, dy: Double = 0, tap: Double = 0) {
        let target = CGPoint(x: start.x + dx / 742.4, y: start.y + dy / 360)
        let result = engine.step(Demo.pose(at: target, tap: tap), at: Double(tick) / Double(fps))
        fine = fine || result.fineMovement
        locked = result.targetLocked
        for event in result.events {
            if event.kind == .move { points.append(event.point) } else { actions.append(event) }
            pointer = event.point
        }
        tick += 1
    }

    mutating func travel(_ pixels: Double, in seconds: Double) {
        let steps = max(1, Int((seconds * Double(fps)).rounded()))
        for i in 1...steps { feed(pixels * Double(i) / Double(steps)) }
        for _ in 0..<fps { feed(pixels) }
    }

    var horizontal: Double { (pointer.x - start.x) * width }
}

@Test(arguments: [12, 24, 30, 60], [GestureSettings.ClickMethod.middleTap, .push])
func sameDistanceGivesFineTravelOrABroadSwipe(fps: Int, method: GestureSettings.ClickMethod) {
    var slow = Path(fps: fps, method: method)
    var fast = Path(fps: fps, method: method)
    slow.travel(48, in: 1.0)
    fast.travel(48, in: 0.16)
    #expect(slow.fine)
    #expect((25...46).contains(slow.horizontal))
    #expect((104...134).contains(fast.horizontal))
    #expect(slow.locked && fast.locked)
    #expect(slow.actions.isEmpty && fast.actions.isEmpty)
}

@Test(arguments: [12, 24, 30, 60])
func fineAdjustmentsAreSmoothAndDoNotDriftOrSnapBack(fps: Int) {
    var path = Path(fps: fps)
    path.travel(32, in: 1.0)
    let target = path.pointer
    let moves = zip([start] + path.points, path.points).map { ($1.x - $0.x) * width }
    #expect(moves.count >= 5)
    #expect(moves.allSatisfy { $0 > 0 && $0 < 6.5 })
    #expect((19...26).contains(path.horizontal))
    for _ in 0..<fps { path.feed(32) }
    #expect(path.pointer == target)
    for _ in 0..<fps { path.feed(36, tap: 1) }
    for _ in 0..<fps { path.feed(32) }
    #expect(path.actions == [PointerEvent(.click, target)])
    #expect(path.pointer == target)
}

@Test func slowSpeedSliderChangesOnlyTheFineResponse() {
    var slow = Path(fps: 30, speed: 0)
    var direct = Path(fps: 30, speed: 1)
    slow.travel(32, in: 1)
    direct.travel(32, in: 1)
    #expect((6...11).contains(slow.horizontal))
    #expect((84...90).contains(direct.horizontal))
    var swipe = Path(fps: 30, speed: 0)
    swipe.travel(200, in: 0.5)
    #expect(swipe.horizontal > 530)
}

@Test func rapidAlternatingJitterDoesNotMoveALockedTarget() {
    var path = Path(fps: 30)
    for i in 0..<90 {
        path.feed(3 * sin(Double(i) * 1.8), dy: 1.3 * cos(Double(i) * 1.8))
    }
    #expect(path.points.isEmpty)
    #expect(path.actions.isEmpty)
}

@Test func directionChangesAfterFineMotionCannotCauseAnOppositeOrSidewaysJump() {
    var path = Path(fps: 30)
    path.travel(64, in: 1.8)
    let x = path.pointer.x
    for i in 1...8 {
        path.feed(64, dy: Double(i) * 10)
        #expect(abs(path.pointer.x - x) * width < 0.5)
    }
    for i in 1...14 {
        let prior = path.pointer.x
        path.feed(64 - Double(i) * 12, dy: 80)
        #expect(path.pointer.x <= prior + 0.0001)
    }
    #expect(path.pointer.x < start.x)
}

@Test func smallControlledMoveGetsAPreciseClick() {
    var path = Path(fps: 30)
    path.travel(8, in: 0.30)
    #expect((4...7).contains(path.horizontal))
    let point = path.pointer
    for _ in 0..<8 { path.feed(13, tap: 1) }
    #expect(path.actions == [PointerEvent(.click, point)])
}
