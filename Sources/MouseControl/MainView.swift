import AVFoundation
import HandControl
import SwiftUI

struct MainView: View {
    @Bindable var model: Controller
    @State private var tuning = false

    var body: some View {
        VStack(spacing: 21) {
            header
            HStack(spacing: 18) {
                if model.controlsMac {
                    CameraView(model: model).clipShape(RoundedRectangle(cornerRadius: 21))
                } else {
                    PracticeView(model: model)
                }
                VStack(spacing: 0) {
                    if model.controlsMac { emergency }
                    else { CameraView(model: model).frame(height: 175.5) }
                    Gestures(phase: model.phase, method: model.settings.clickMethod)
                }
                .frame(width: 312)
                .background(.white)
                .clipShape(RoundedRectangle(cornerRadius: 21))
                .overlay(RoundedRectangle(cornerRadius: 21).strokeBorder(Color.line))
            }
            controls
        }
        .padding(.horizontal, 26).padding(.bottom, 24).padding(.top, 32)
        .frame(minWidth: 900, minHeight: 605)
        .background(Color.paper.ignoresSafeArea())
        .foregroundStyle(Color.ink)
        .tint(Color.teal)
        .preferredColorScheme(.light)
        .sheet(isPresented: $model.showingMouseSetup) { MouseSetup(model: model) }
        .alert(item: $model.notice) { notice in
            if notice.cameraSettings {
                Alert(title: Text(notice.title), message: Text(notice.text),
                      primaryButton: .default(Text("Open instellingen")) { model.openCameraSettings() },
                      secondaryButton: .cancel(Text("Sluit")))
            } else {
                Alert(title: Text(notice.title), message: Text(notice.text),
                      dismissButton: .default(Text("Sluit")))
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: AVCaptureDevice.wasConnectedNotification)) { _ in
            model.reloadDevices()
        }
        .onReceive(NotificationCenter.default.publisher(for: AVCaptureDevice.wasDisconnectedNotification)) { note in
            if let camera = note.object as? AVCaptureDevice, camera.uniqueID == model.deviceID {
                model.stop()
            }
            model.reloadDevices()
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            BrandMark()
            Text("Mouse Control").font(.system(size: 22, weight: .bold, design: .rounded))
            Spacer()
            HStack(spacing: 2) {
                mode("Oefenen", symbol: "macwindow", selected: !model.controlsMac, action: model.endControl)
                mode("Mac bedienen", symbol: "cursorarrow", selected: model.controlsMac, action: model.enableControl)
                    .disabled(model.source == .demo || model.source == .starting)
                    .help(model.source == .live ? "Bedien de cursor op het hoofdscherm" : "Stel de muisbediening in")
            }
            .padding(4).background(Color(hex: 0xE5EBE7), in: RoundedRectangle(cornerRadius: 13))
            Button { tuning.toggle() } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 17, weight: .medium))
                    .frame(width: 41, height: 41)
                    .background(.white, in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.line))
            }
            .buttonStyle(.plain)
            .help("Kies je klikgebaar en stel de cursorsnelheid in tijdens het oefenen")
            .accessibilityLabel("Gevoeligheid")
            .disabled(model.controlsMac || model.source == .demo)
            .popover(isPresented: $tuning, arrowEdge: .bottom) {
                TuningView(model: model)
            }
        }
    }

    private func mode(_ title: String, symbol: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.system(size: 13, weight: .semibold))
                .padding(.horizontal, 14).frame(height: 33)
                .foregroundStyle(selected ? Color.teal : Color.secondaryInk)
                .background(selected ? Color.white : .clear, in: RoundedRectangle(cornerRadius: 9))
                .shadow(color: .black.opacity(selected ? 0.05 : 0), radius: 2, y: 1)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var emergency: some View {
        VStack(spacing: 9) {
            Label("Mac actief", systemImage: "cursorarrow.motionlines")
                .font(.system(size: 17, weight: .bold))
            Text("Stop vanuit elke app met").font(.system(size: 13))
            Text("⌃  ⌥  M").font(.system(size: 19, weight: .semibold))
                .padding(.horizontal, 14).padding(.vertical, 7)
                .background(.white.opacity(0.15), in: RoundedRectangle(cornerRadius: 8))
            Text("Control + Option + M").font(.system(size: 12))
        }
        .foregroundStyle(.white).frame(maxWidth: .infinity).frame(height: 175.5)
        .background(Color.teal)
    }

    private var cameraMenu: some View {
        VStack(alignment: .leading, spacing: 4) {
            Menu {
                Picker("Camera", selection: $model.deviceID) {
                    ForEach(model.devices) { camera in Text(camera.name).tag(camera.id) }
                }
                Button("Zoek camera’s opnieuw", action: model.reloadDevices)
            } label: {
                HStack(spacing: 6) {
                    Text(model.cameraName).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                    if !model.cameraActive {
                        Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold))
                    }
                }
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden)
            .fixedSize().disabled(model.cameraActive)
            Text(model.controlsMac ? "Bediening van het hoofdscherm" : "Beelden blijven op deze Mac")
                .font(.system(size: 12)).foregroundStyle(Color.secondaryInk)
        }
    }

    private var controls: some View {
        HStack(spacing: 11) {
            Image(systemName: "video.fill").font(.system(size: 17))
                .foregroundStyle(Color.teal).frame(width: 34, height: 34)
                .background(Color.softTeal, in: Circle())
            cameraMenu
            Spacer()
            if !model.cameraActive {
                Button {
                    if model.source == .demo { model.stop() } else { model.playDemo() }
                } label: {
                    Label(model.source == .demo ? "Stop demo" : "Speel demo",
                          systemImage: model.source == .demo ? "stop.fill" : "play.fill")
                }.buttonStyle(ActionStyle())
            } else if !model.controlsMac {
                Text("Alleen de oefencursor beweegt").font(.system(size: 13)).foregroundStyle(Color.secondaryInk)
            }
            Button {
                if model.cameraActive { model.stop() } else { model.startCamera() }
            } label: {
                Label(model.cameraActive ? "Stop camera" : "Start camera",
                      systemImage: model.cameraActive ? "stop.fill" : "video.fill")
            }
            .buttonStyle(ActionStyle(fill: model.cameraActive ? .warning : .teal, ink: .white, outlined: false))
        }
    }
}

private struct TuningView: View {
    let model: Controller

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Klikgebaar").font(.headline)
                Picker("Klikgebaar", selection: binding(\.clickMethod)) {
                    Text("Vingertik").tag(GestureSettings.ClickMethod.middleTap)
                    Text("Duwen").tag(GestureSettings.ClickMethod.push)
                }.pickerStyle(.segmented).labelsHidden()
                Text(model.settings.clickMethod == .middleTap
                     ? "Houd je duim los. Wacht op ‘Klikpunt vast’. Tik met je duim tegen je middelvinger en laat los."
                     : "Wacht op ‘Klikpunt vast’. Duw je wijsvinger kort naar de camera en trek hem terug.")
                    .font(.callout).foregroundStyle(Color.secondaryInk).fixedSize(horizontal: false, vertical: true)
            }
            if model.settings.clickMethod == .middleTap {
                slider("Tikafstand", low: "Dicht bij elkaar", high: "Meer ruimte", key: \.tapSensitivity)
            } else {
                slider("Duwafstand", low: "Stevige duw", high: "Lichte duw", key: \.sensitivity)
            }
            Divider()
            VStack(alignment: .leading, spacing: 5) {
                Text("Cursor").font(.headline)
                Text("Beweeg langzaam om precies te richten. Beweeg snel om het scherm over te steken.")
                    .font(.callout).foregroundStyle(Color.secondaryInk).fixedSize(horizontal: false, vertical: true)
            }
            slider("Fijn richten", low: "Langzamer", high: "Sneller", key: \.fineSpeed)
            slider("Handbeweging", low: "Groot", high: "Klein", key: \.range)
            Toggle("Toon klikring op de Mac", isOn: binding(\.showClickRing))
            Button("Herstel standaardwaarden") { model.configure(GestureSettings()) }
        }
        .padding(20).frame(width: 320).tint(Color.teal).background(Color.paper)
    }

    private func binding<Value>(_ key: WritableKeyPath<GestureSettings, Value>) -> Binding<Value> {
        Binding(get: { model.settings[keyPath: key] }, set: {
            var value = model.settings
            value[keyPath: key] = $0
            model.configure(value)
        })
    }

    private func slider(_ label: String, low: String, high: String, key: WritableKeyPath<GestureSettings, Double>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).fontWeight(.medium)
            Slider(value: binding(key), in: 0...1).accessibilityLabel(label)
            HStack { Text(low); Spacer(); Text(high) }.font(.caption).foregroundStyle(Color.secondaryInk)
        }
    }
}
