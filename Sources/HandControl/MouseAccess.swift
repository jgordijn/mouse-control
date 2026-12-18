import CoreGraphics
import Foundation

/// Mouse uses CGEvent.post. Checking the accessibility tree is neither necessary nor
/// sufficient to establish that the current process may post system-wide events.
package enum MouseAccess {
    package static var allowed: Bool { CGPreflightPostEventAccess() }

    package static func request() {
        if !allowed { _ = CGRequestPostEventAccess() }
    }

    package enum Panel {
        case accessibility, deviceControl, protectionOverride

        package init(version: OperatingSystemVersion = ProcessInfo.processInfo.operatingSystemVersion) {
            switch (version.majorVersion, version.minorVersion) {
            case (..<27, _): self = .accessibility
            case (27, ..<3): self = .deviceControl
            default: self = .protectionOverride
            }
        }

        package func name(dutch: Bool) -> String {
            switch self {
            case .accessibility: return dutch ? "Toegankelijkheid" : "Accessibility"
            case .deviceControl: return dutch ? "Apparaatbediening en gegevenstoegang" : "Device Control and Data Access"
            case .protectionOverride:
                return dutch ? "Opheffing systeem- en appbeveiliging" : "System & App Protection Override"
            }
        }

        // macOS 27.3 kept the Privacy_Accessibility anchor for the override pane,
        // even though selecting the Accessibility row opens a different list.
        package var url: URL {
            URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Accessibility")!
        }
    }
}
