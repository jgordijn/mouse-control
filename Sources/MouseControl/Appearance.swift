import SwiftUI
import HandControl

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double(hex >> 16) / 255, green: Double((hex >> 8) & 255) / 255,
                  blue: Double(hex & 255) / 255)
    }
    static let ink = Color(hex: 0x182F31)
    static let secondaryInk = Color(hex: 0x526B6A)
    static let paper = Color(hex: 0xF5F7F4)
    static let teal = Color(hex: 0x006D60)
    static let softTeal = Color(hex: 0xE2F3EC)
    static let mint = Color(hex: 0x96F4C9)
    static let amber = Color(hex: 0xFFBD6C)
    static let line = Color(hex: 0xDCE4DF)
    static let warning = Color(hex: 0xA2382B)
}

struct ActionStyle: ButtonStyle {
    var fill: Color = .white
    var ink: Color = .ink
    var outlined = true
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .padding(.horizontal, 17)
            .frame(height: 43)
            .foregroundStyle(ink)
            .background(fill, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(outlined ? Color.line : .clear))
            .brightness(configuration.isPressed ? -0.07 : 0)
            .opacity(enabled ? 1 : 0.48)
            .contentShape(Rectangle())
    }
}

struct BrandMark: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(LinearGradient(colors: [.teal, Color(hex: 0x034C45)], startPoint: .top, endPoint: .bottom))
            Image(systemName: "hand.point.up.left.fill")
                .font(.system(size: 21, weight: .medium)).foregroundStyle(.white)
                .offset(x: 2, y: 2)
            Circle().fill(Color.amber).frame(width: 6, height: 6).offset(x: -10, y: -10)
        }
        .frame(width: 38, height: 38)
        .accessibilityHidden(true)
    }
}

struct TrackingBadge: View {
    let model: Controller

    var body: some View {
        HStack(spacing: 7) {
            Circle().fill(model.cameraActive || model.demoActive ? Color.mint : Color.white.opacity(0.55))
                .frame(width: 7, height: 7)
            Text(model.feedback).font(.system(size: 12, weight: .semibold))
        }
        .padding(.horizontal, 11).frame(height: 27)
        .foregroundStyle(.white)
        .background(Color(hex: 0x102D2E).opacity(0.88), in: Capsule())
    }
}

struct Gestures: View {
    let phase: Phase
    let method: GestureSettings.ClickMethod

    var body: some View {
        VStack(spacing: 3) {
            row("hand.raised.fill", "Rust", "Open je hand.", phase == .resting)
            row("hand.point.up.fill", "Aanwijzen", "Strek alleen je wijsvinger.", [.aiming, .pointing].contains(phase))
            row("hand.tap.fill", "Klikken",
                method == .middleTap ? "Tik je duim tegen je middelvinger." : "Duw kort en trek terug.",
                [.tapping, .pushing, .clicked].contains(phase))
            row("hand.pinch.fill", "Slepen", "Knijp met duim en wijsvinger.", [.gripping, .dragging].contains(phase))
        }
        .padding(9)
    }

    private func row(_ symbol: String, _ title: String, _ hint: String, _ active: Bool) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 19, weight: .medium)).frame(width: 30)
                .foregroundStyle(active ? Color.teal : Color.secondaryInk)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.ink)
                Text(hint).font(.system(size: 12.5)).foregroundStyle(Color.secondaryInk)
            }
            .fixedSize(horizontal: true, vertical: false)
            Spacer(minLength: 0)
            if active { Circle().fill(Color.teal).frame(width: 7, height: 7) }
        }
        .padding(.horizontal, 12).frame(maxHeight: .infinity)
        .background(active ? Color.softTeal : .clear, in: RoundedRectangle(cornerRadius: 11))
    }
}
