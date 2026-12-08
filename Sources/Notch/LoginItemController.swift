import Foundation
import Observation
import ServiceManagement

@MainActor @Observable
final class LoginItemController {
    private(set) var status = SMAppService.mainApp.status
    @ObservationIgnored var onError: ((String) -> Void)?

    var isEnabled: Bool { status == .enabled }
    var needsApproval: Bool { status == .requiresApproval }

    func refresh() { status = SMAppService.mainApp.status }

    func setEnabled(_ enabled: Bool) {
        refresh()
        do {
            if enabled {
                let path = Bundle.main.bundleURL.path
                guard path.hasPrefix("/Applications/") || path.hasPrefix(NSHomeDirectory() + "/Applications/") else {
                    onError?("Move Notch to Applications before enabling launch at login")
                    return
                }
                if status != .enabled { try SMAppService.mainApp.register() }
            } else if status != .notRegistered {
                try SMAppService.mainApp.unregister()
            }
            refresh()
            if needsApproval { SMAppService.openSystemSettingsLoginItems() }
        } catch {
            refresh()
            if needsApproval { SMAppService.openSystemSettingsLoginItems() }
            else { onError?("Couldn't update launch at login. Check Login Items in System Settings.") }
        }
    }

    func openSettings() { SMAppService.openSystemSettingsLoginItems() }
}
