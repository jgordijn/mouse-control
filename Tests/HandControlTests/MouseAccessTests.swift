import Foundation
import Testing
@testable import HandControl

@Test func settingsHelpUsesTheInstalledSystemVersion() {
    func pane(_ major: Int, _ minor: Int) -> MouseAccess.Panel {
        MouseAccess.Panel(version: .init(majorVersion: major, minorVersion: minor, patchVersion: 0))
    }
    #expect(pane(14, 0) == .accessibility)
    #expect(pane(26, 6).name(dutch: true) == "Toegankelijkheid")
    #expect(pane(27, 0) == .deviceControl)
    #expect(pane(27, 2).name(dutch: false) == "Device Control and Data Access")
    #expect(pane(27, 3) == .protectionOverride)
    #expect(pane(27, 3).name(dutch: false) == "System & App Protection Override")
    #expect(pane(27, 3).name(dutch: true) == "Opheffing systeem- en appbeveiliging")
    #expect(pane(28, 0) == .protectionOverride)
    #expect(pane(27, 3).url.absoluteString ==
        "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Accessibility")
}
