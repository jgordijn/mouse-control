import CoreGraphics
import Testing
@testable import HandControl

@Test @MainActor func quartzEventsAreOrderedAndStayOnScreen() {
    var received: [CGEvent] = []
    let mouse = Mouse(display: { CGRect(x: -100, y: 0, width: 201, height: 101) }, send: { received.append($0) })
    let start = CGPoint(x: 0.5, y: 0.5)
    let end = CGPoint(x: 1.5, y: -0.3)
    #expect(mouse.receive(PointerEvent(.move, start)))
    #expect(mouse.receive(PointerEvent(.click, start)))
    #expect(mouse.receive(PointerEvent(.down, start)))
    #expect(!mouse.receive(PointerEvent(.click, start)))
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
    var received: [CGEventType] = []
    let mouse = Mouse(send: { received.append($0.type) })
    var engine = GestureEngine()
    for i in 0...300 {
        let time = Double(i) / 30
        for event in engine.step(Demo.hand(at: time), at: time).events {
            #expect(mouse.receive(event))
        }
    }
    #expect(received.first == .mouseMoved)
    #expect(received.contains(.leftMouseDragged))
    #expect(received.filter { $0 == .leftMouseDown || $0 == .leftMouseUp }
        == [.leftMouseDown, .leftMouseUp, .leftMouseDown, .leftMouseUp])
    #expect(!mouse.isDown)
}
