import CoreGraphics
import Testing
@testable import HandControl

@Test @MainActor func quartzEventsAreOrderedAndStayOnScreen() {
    var received: [CGEvent] = []
    let mouse = Mouse(display: { CGRect(x: -100, y: 0, width: 201, height: 101) }, send: { received.append($0) })
    let start = CGPoint(x: 0.5, y: 0.5)
    let end = CGPoint(x: 1.5, y: -0.3)
    #expect(mouse.lastPosition == nil)
    #expect(mouse.receive(PointerEvent(.move, start)))
    #expect(mouse.lastPosition == received.last?.location)
    #expect(mouse.receive(PointerEvent(.click, start)))
    #expect(mouse.receive(PointerEvent(.down, start)))
    #expect(!mouse.receive(PointerEvent(.click, end)))
    #expect(mouse.lastPosition == CGPoint(x: 0, y: 50))
    #expect(mouse.receive(PointerEvent(.drag, end)))
    #expect(mouse.isDown)
    #expect(mouse.release())
    #expect(mouse.release())
    #expect(!mouse.isDown)
    #expect(!mouse.receive(PointerEvent(.drag, end)))
    #expect(received.map(\.type) == [.mouseMoved, .leftMouseDown, .leftMouseUp, .leftMouseDown,
                                     .leftMouseDragged, .leftMouseUp])
    #expect(received.first?.location == CGPoint(x: 0, y: 50))
    #expect(received.last?.location == CGPoint(x: 100, y: 0))
    #expect(received[1].getIntegerValueField(.mouseEventClickState) == 1)
}

@Test @MainActor func demoThroughQuartz() {
    var events = [CGEvent]()
    let mouse = Mouse(display: { CGRect(x: 0, y: 0, width: 2056, height: 1329) },
                      send: { events.append($0) })
    var engine = GestureEngine()
    var tracker = HandTracker()
    var target: CGPoint?
    for i in 0...300 {
        let time = Double(i) / 30
        let hands = [Demo.partialHand(at: time), Demo.hand(at: time)].compactMap { $0 }
        let frame = engine.step(tracker.select(hands, at: time), at: time)
        for event in frame.events {
            #expect(mouse.receive(event))
        }
        if i == 85 {
            #expect(frame.targetLocked)
            target = events.last?.location
        }
        if (86...119).contains(i) {
            #expect(events.last?.location == target)
            #expect(mouse.lastPosition == target)
        }
    }
    let received = events.map(\.type)
    #expect(received.first == .mouseMoved)
    #expect(received.contains(.leftMouseDragged))
    #expect(received.filter { $0 == .leftMouseDown || $0 == .leftMouseUp }
        == [.leftMouseDown, .leftMouseUp, .leftMouseDown, .leftMouseUp])
    #expect(target != nil)
    #expect(events.first { $0.type == .leftMouseDown }?.location == target)
    #expect(events.first { $0.type == .leftMouseUp }?.location == target)
    #expect(!mouse.isDown)
}
