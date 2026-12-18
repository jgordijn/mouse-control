import HandControl
import SwiftUI

struct PracticeView: View {
    let model: Controller

    private var practice: Practice { model.practice }

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let w = size.width * Practice.size.width
            let h = size.height * Practice.size.height
            ZStack {
                LinearGradient(colors: [Color(hex: 0x195754), Color(hex: 0x0C393B), Color(hex: 0x0C3034)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                dotGrid
                if !practice.dropped {
                    destination.frame(width: w, height: h)
                        .position(x: size.width * Practice.destination.x, y: size.height * Practice.destination.y)
                    if !practice.grabbed && practice.center.x < 0.33 {
                        Image(systemName: "arrow.right")
                            .font(.system(size: 20, weight: .medium)).foregroundStyle(.white.opacity(0.60))
                            .position(x: size.width * 0.505, y: size.height / 2)
                    }
                }
                VStack(spacing: 0) {
                    HStack {
                        Text("Oefenvlak").font(.system(size: 16, weight: .semibold))
                        if model.demoActive {
                            Text("DEMO").tracking(1).font(.system(size: 10, weight: .bold))
                                .foregroundStyle(Color.mint).padding(.horizontal, 8).frame(height: 20)
                                .background(Color.mint.opacity(0.12), in: Capsule())
                        }
                        Spacer()
                        Button(action: model.resetPractice) {
                            Image(systemName: "arrow.counterclockwise")
                                .font(.system(size: 14, weight: .semibold))
                                .frame(width: 32, height: 32)
                                .background(.white.opacity(0.12), in: Circle())
                        }
                        .buttonStyle(.plain).help("Zet de oefening terug").accessibilityLabel("Opnieuw oefenen")
                    }.foregroundStyle(.white)
                    Spacer()
                    instruction
                }.padding(21)
                miniature(barHeight: Practice.bar * size.height)
                    .frame(width: w, height: h)
                    .background(.white, in: RoundedRectangle(cornerRadius: 15))
                    .clipShape(RoundedRectangle(cornerRadius: 15))
                    .overlay(RoundedRectangle(cornerRadius: 15).stroke(practice.grabbed ? Color.amber : .clear, lineWidth: 3))
                    .shadow(color: .black.opacity(0.21), radius: 16, y: 9)
                    .position(x: size.width * practice.center.x, y: size.height * practice.center.y)
                if let p = practice.cursor, model.phase != .absent, model.phase != .resting {
                    cursor.position(x: p.x * size.width, y: p.y * size.height)
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 21))
        .accessibilityElement(children: .contain)
    }

    private var dotGrid: some View {
        Canvas { context, size in
            var dots = Path()
            for x in stride(from: 9.0, to: size.width, by: 22) {
                for y in stride(from: 9.0, to: size.height, by: 22) {
                    dots.addEllipse(in: CGRect(x: x, y: y, width: 1.7, height: 1.7))
                }
            }
            context.fill(dots, with: .color(.white.opacity(0.15)))
        }
    }

    private var destination: some View {
        VStack(spacing: 12) {
            Image(systemName: "arrow.down.to.line.compact")
                .font(.system(size: 26, weight: .medium))
            Text("Sleep hierheen").font(.system(size: 14, weight: .medium))
        }
        .foregroundStyle(practice.grabbed ? Color.mint : .white.opacity(0.8))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.mint.opacity(practice.grabbed ? 0.12 : 0.03), in: RoundedRectangle(cornerRadius: 15))
        .overlay(RoundedRectangle(cornerRadius: 15)
            .strokeBorder(practice.grabbed ? Color.mint : .white.opacity(0.45),
                          style: StrokeStyle(lineWidth: 1.7, lineCap: .round, dash: [6, 6])))
    }

    private func miniature(barHeight: CGFloat) -> some View {
        VStack(spacing: 0) {
            ZStack {
                HStack(spacing: 5) {
                    ForEach([0xFF7F70, 0xF9BD50, 0x56C995] as [UInt32], id: \.self) { color in
                        Circle().fill(Color(hex: color)).frame(width: 9, height: 9)
                    }
                    Spacer()
                }.padding(.horizontal, 13)
                Capsule().fill(Color.ink.opacity(0.28)).frame(width: 33, height: 4)
            }
            .frame(height: barHeight)
            .background(practice.grabbed ? Color.amber : Color(hex: 0xEAF0EF))
            VStack(spacing: 10) {
                Image(systemName: practice.clicks > 0 ? "checkmark" : "cursorarrow.click.2")
                    .font(.system(size: 25, weight: .semibold))
                    .foregroundStyle(practice.clicks > 0 ? Color.teal : Color(hex: 0x78440F))
                    .frame(width: 53, height: 53)
                    .background(practice.clicks > 0 ? Color.softTeal : Color(hex: 0xFFE6BE), in: Circle())
                Text(practice.clicks > 0 ? "Geklikt · \(practice.clicks)×" : "Klik hier")
                    .font(.system(size: 16, weight: .semibold)).foregroundStyle(Color.ink)
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var instruction: some View {
        let done = practice.dropped && practice.clicks > 0
        let text = if done { "Gelukt! Je hebt geklikt en gesleept." }
            else if practice.grabbed { "Laat in het kader los." }
            else if practice.clicks > 0 { "Pak de bovenbalk met duim en wijsvinger." }
            else if model.needsSeparation { "Houd je duim los van je middelvinger en wijs." }
            else if model.targetLocked, let cursor = practice.cursor, practice.frame.contains(cursor),
                    cursor.y >= practice.frame.minY + Practice.bar {
                model.settings.clickMethod == .middleTap
                    ? "Klikpunt vast. Tik met je duim tegen je middelvinger."
                    : "Klikpunt vast. Duw nu kort naar voren."
            }
            else if model.fineMovement { "Beweeg langzaam voor kleine stapjes." }
            else { "Wijs naar het venster en houd je vinger even stil." }
        return HStack(spacing: 10) {
            Image(systemName: done ? "checkmark.circle.fill" : (practice.clicks == 0 ? "1.circle.fill" : "2.circle.fill"))
                .font(.system(size: 20)).foregroundStyle(Color.mint)
            Text(text).font(.system(size: 13.5, weight: .medium)).foregroundStyle(.white)
        }
        .padding(.vertical, 10)
    }

    private var cursor: some View {
        ZStack {
            if model.targetLocked {
                Circle().stroke(Color.teal, lineWidth: 2)
                    .frame(width: 32, height: 32)
                    .background(Circle().stroke(.white.opacity(0.92), lineWidth: 4))
            }
            if model.progress > 0 {
                Circle().trim(from: 0, to: model.progress).stroke(Color.amber, lineWidth: 3)
                    .rotationEffect(.degrees(-90)).frame(width: 42, height: 42)
            }
            Circle().fill(Color.amber.opacity(0.34)).frame(width: 30, height: 30)
            Image(systemName: "cursorarrow").font(.system(size: 26, weight: .bold))
                .foregroundStyle(Color.ink).offset(x: 8, y: 11)
                .shadow(color: .white, radius: 1)
        }
        .frame(width: 50, height: 50).allowsHitTesting(false)
    }
}
