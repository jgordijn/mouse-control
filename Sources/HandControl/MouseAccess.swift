import CoreGraphics
import Foundation

/// Mouse uses CGEvent.post. Checking the accessibility tree is neither necessary nor
/// sufficient to establish that the current process may post system-wide events.
package enum MouseAccess {
    package static var allowed: Bool { CGPreflightPostEventAccess() }

    package static func request() {
        if !allowed { _ = CGRequestPostEventAccess() }
    }

    /// The process that requested access can continue to report the old value.
    /// Only a new positive preflight can move the setup screen to "ready".
    package enum Check {
        case waiting, ready, restarting, stillMissing, restartFailed, settingsFailed

        package init(allowed: Bool, afterRestart: Bool = false) {
            if allowed { self = .ready }
            else { self = afterRestart ? .stillMissing : .waiting }
        }

        package mutating func refresh(allowed: Bool) {
            guard self != .restarting else { return }
            if allowed { self = .ready }
            else if self == .ready { self = .waiting }
        }

        /// Called only from the explicit restart button. A permission change may
        /// already be visible, in which case there is no reason to stop the camera.
        package mutating func beginRestart(allowed: Bool) -> Bool {
            guard self != .restarting else { return false }
            if allowed { self = .ready; return false }
            self = .restarting
            return true
        }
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
