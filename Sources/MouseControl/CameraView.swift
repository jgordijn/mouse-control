import HandControl
import SwiftUI

struct CameraView: View {
    let model: Controller

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let aspect = model.preview.map { Double($0.width) / Double($0.height) } ?? 16.0 / 9.0
            let width = min(size.width, size.height * aspect)
            let height = width / aspect
            ZStack {
                LinearGradient(colors: [Color(hex: 0xC8E8DA), Color(hex: 0x93CBBE)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                if let preview = model.preview {
                    Color.black
                    Image(decorative: preview, scale: 1, orientation: .upMirrored)
                        .resizable().frame(width: width, height: height)
                }
                if model.source == .live {
                    let area = model.settings.region
                    RoundedRectangle(cornerRadius: 9)
                        .strokeBorder(.white.opacity(0.82), style: StrokeStyle(lineWidth: 1.4, dash: [5, 5]))
                        .frame(width: width * area.width, height: height * area.height)
                        .offset(x: (area.midX - 0.5) * width, y: (area.midY - 0.5) * height)
                        .shadow(color: .black.opacity(0.5), radius: 2)
                }
                if let partial = model.demoOtherHand {
                    Skeleton(hand: partial, live: false)
                        .frame(width: width, height: height)
                        .scaleEffect(1.65)
                        .opacity(0.32)
                }
                if let hand = model.hand {
                    Skeleton(hand: hand, live: model.source == .live,
                             middleClick: model.settings.clickMethod == .middleTap
                                && ![.gripping, .dragging].contains(model.phase),
                             locked: model.targetLocked)
                        .frame(width: width, height: height)
                        .scaleEffect(model.demoActive ? 1.65 : 1)
                } else if model.source != .live {
                    placeholder
                }
                VStack {
                    if model.ignoringOtherHand {
                        HStack {
                            Spacer()
                            Text("Tweede hand genegeerd")
                                .font(.system(size: 11, weight: .medium)).foregroundStyle(.white)
                                .padding(.horizontal, 10).frame(height: 23)
                                .background(Color.ink.opacity(0.82), in: Capsule())
                        }
                    }
                    Spacer()
                    HStack { TrackingBadge(model: model); Spacer() }
                }.padding(12)
            }
            .frame(width: size.width, height: size.height)
        }.clipped()
    }

    private var placeholder: some View {
        ZStack {
            ForEach([102.0, 144.0, 190.0], id: \.self) { diameter in
                Circle().stroke(Color.white.opacity(0.36), lineWidth: 1)
                    .frame(width: diameter, height: diameter)
            }
            Image(systemName: "viewfinder")
                .font(.system(size: 96, weight: .ultraLight)).foregroundStyle(Color.teal.opacity(0.48))
            if model.source == .starting {
                ProgressView().controlSize(.regular)
            } else {
                Image(systemName: model.source == .finished ? "checkmark" : "hand.raised.fill")
                    .font(.system(size: 52, weight: .medium)).foregroundStyle(Color.teal)
            }
        }
        .offset(y: -5)
        .accessibilityHidden(true)
    }
}

private struct Skeleton: View {
    let hand: Hand
    let live: Bool
    var middleClick = false
    var locked = false

    var body: some View {
        Canvas { context, size in
            func pixel(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x * size.width, y: p.y * size.height) }
            let color: Color = live ? .mint : .teal
            let weight = max(1.7, size.width / 185)
            var path = Path()
            for chain in Hand.Joint.chains {
                for (a, b) in zip(chain, chain.dropFirst()) {
                    guard let from = hand.points[a], let to = hand.points[b] else { continue }
                    path.move(to: pixel(from))
                    path.addLine(to: pixel(to))
                }
            }
            context.stroke(path, with: .color(Color.ink.opacity(0.22)),
                           style: StrokeStyle(lineWidth: weight * 2.4, lineCap: .round))
            context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: weight, lineCap: .round))
            if middleClick, locked, let thumb = hand.points[.thumbTip], let middle = hand.points[.middleTip] {
                var contact = Path()
                contact.move(to: pixel(thumb))
                contact.addLine(to: pixel(middle))
                context.stroke(contact, with: .color(.amber), style: StrokeStyle(lineWidth: weight, dash: [3, 2]))
            }
            for (key, p) in hand.points {
                let active = key == .thumbTip || key == (middleClick ? .middleTip : .indexTip)
                let radius = active || key == .indexTip ? weight * 2.7 : weight * 1.25
                let point = pixel(p)
                let circle = Path(ellipseIn: CGRect(x: point.x - radius, y: point.y - radius,
                                                    width: 2 * radius, height: 2 * radius))
                context.fill(circle, with: .color(active ? .amber : .white))
                context.stroke(circle, with: .color(live ? Color.ink : color), lineWidth: 1)
            }
        }
    }
}
