import HandControl
import SwiftUI

struct MouseSetup: View {
    let model: Controller
    private let panel = MouseAccess.Panel()
    private let dutch = Locale.preferredLanguages.first?.hasPrefix("nl") == true
    @Environment(\.dismiss) private var dismiss
    @State private var allowed = MouseAccess.allowed
    @State private var checked = false
    @State private var openFailed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 19) {
            HStack(spacing: 13) {
                Image(systemName: allowed ? "checkmark.circle.fill" : "cursorarrow")
                    .font(.system(size: 22, weight: .semibold)).foregroundStyle(Color.teal)
                    .frame(width: 46, height: 46).background(Color.softTeal, in: RoundedRectangle(cornerRadius: 13))
                VStack(alignment: .leading, spacing: 3) {
                    Text("Mac bedienen").font(.system(size: 21, weight: .bold, design: .rounded))
                    Text(status).font(.system(size: 13, weight: .medium))
                        .foregroundStyle(allowed ? Color.teal : Color.secondaryInk)
                }
            }
            if allowed {
                Text(model.cameraActive
                    ? "Open je hand nadat je de bediening hebt aangezet. Met ⌃⌥M stop je de camera en de bediening."
                    : "Start de camera. Je begint in de oefenstand. Kies daarna ‘Mac bedienen’ om de cursor op het hoofdscherm te besturen.")
            } else {
                instructions
            }
            Divider()
            HStack(spacing: 11) {
                Button("Sluit") { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                if allowed {
                    Button(model.cameraActive ? "Mac bedienen" : "Start camera") {
                        dismiss()
                        if model.cameraActive { model.enableControl() } else { model.startCamera() }
                    }.buttonStyle(ActionStyle(fill: .teal, ink: .white, outlined: false))
                } else {
                    Button("Controleer opnieuw") { check() }.buttonStyle(ActionStyle())
                    Button {
                        MouseAccess.request()
                        check()
                        if !allowed { openFailed = !NSWorkspace.shared.open(panel.url) }
                    } label: {
                        Label("Open instellingen", systemImage: "arrow.up.right.square")
                    }.buttonStyle(ActionStyle(fill: .teal, ink: .white, outlined: false))
                }
            }
        }
        .font(.system(size: 14))
        .foregroundStyle(Color.ink)
        .padding(26).frame(width: 544)
        .background(Color.paper)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            check()
        }
    }

    private var status: String {
        if allowed { return "Toestemming voor de systeemcursor is in orde." }
        if openFailed { return "Open Systeeminstellingen zelf en volg de stappen." }
        if checked { return "macOS staat bediening van de systeemcursor nog niet toe." }
        return "Geef Mouse Control toestemming om de cursor te bedienen."
    }

    private func check() {
        allowed = MouseAccess.allowed
        checked = true
    }

    @ViewBuilder private var instructions: some View {
        let privacy = dutch ? "Privacy en beveiliging" : "Privacy & Security"
        let recent = dutch ? "Recent aangevraagd" : "Recently Requested"
        let restricted = dutch ? "Kies apps" : "Choose Apps"
        let global = dutch ? "Negeer systeembeveiligingen" : "Bypass System Protections"
        VStack(alignment: .leading, spacing: 14) {
            step(1, "Open \(privacy) → \(panel.name(dutch: dutch)).")
            if panel == .protectionOverride {
                step(2, "Kies Mouse Control. Ontbreekt de app? Klik op + en kijk bij ‘\(recent)’.")
                step(3, "Kies zelf welke toegang je toestaat. Kom daarna terug naar dit venster.")
            } else {
                step(2, "Schakel Mouse Control in. Gebruik + als de app nog ontbreekt.")
                step(3, "Kom terug naar dit venster om de toestemming te controleren.")
            }
        }
        .padding(17).frame(maxWidth: .infinity, alignment: .leading)
        .background(.white, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.line))
        if panel == .protectionOverride {
            Label {
                Text("Met ‘\(restricted)’ kan de systeemcursor geblokkeerd blijven. ‘\(global)’ geeft de app volledige controle over je Mac en toegang tot je gegevens. Geef die alleen als je de app vertrouwt.")
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "lock.shield")
            }
            .font(.system(size: 13)).foregroundStyle(Color.secondaryInk)
        }
    }

    private func step(_ index: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 11) {
            Text("\(index)").font(.system(size: 12, weight: .bold)).foregroundStyle(Color.teal)
                .frame(width: 22, height: 22).background(Color.softTeal, in: Circle())
            Text(text).fixedSize(horizontal: false, vertical: true).padding(.top, 2)
        }
    }
}
