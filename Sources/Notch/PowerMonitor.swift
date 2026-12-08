import AppKit
import IOKit.ps

struct PowerStatus: Equatable, Sendable {
    let isConnected: Bool
    let isCharging: Bool
    let percentage: Int?

    static let disconnected = PowerStatus(isConnected: false, isCharging: false, percentage: nil)

    var label: String {
        (isCharging ? "Charging" : "Power connected") + (percentage.map { " · \($0)%" } ?? "")
    }

    static func read(_ descriptions: [[String: Any]], providingPower: String? = nil) -> PowerStatus {
        guard let battery = descriptions.first(where: {
            ($0[kIOPSTypeKey] as? String) == kIOPSInternalBatteryType && ($0[kIOPSIsPresentKey] as? Bool) != false
        }) else { return .disconnected }
        // A Mac may use battery power while the adapter remains connected.
        // Prefer the system-wide source over the individual battery description.
        let connected = (providingPower ?? battery[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue
        let current = battery[kIOPSCurrentCapacityKey] as? Int
        let maximum = battery[kIOPSMaxCapacityKey] as? Int
        let percentage: Int?
        if let current, let maximum, maximum > 0 {
            percentage = min(100, max(0, Int((Double(current) / Double(maximum) * 100).rounded())))
        } else {
            percentage = nil
        }
        return PowerStatus(isConnected: connected,
                           isCharging: connected && (battery[kIOPSIsChargingKey] as? Bool) == true,
                           percentage: percentage)
    }
}

/// Receive system events instead of polling or inventing battery values.
@MainActor
final class PowerMonitor {
    private var source: CFRunLoopSource?
    private var hasReadInitialState = false
    var onChange: ((PowerStatus, Bool) -> Void)?

    func start() {
        guard source == nil else { return }
        refresh()
        source = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            // This source is installed on the main run loop below.
            MainActor.assumeIsolated {
                Unmanaged<PowerMonitor>.fromOpaque(context).takeUnretainedValue().refresh()
            }
        }, Unmanaged.passUnretained(self).toOpaque())?.takeRetainedValue()
        if let source { CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes) }
    }

    func stop() {
        if let source {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            CFRunLoopSourceInvalidate(source)
        }
        source = nil
    }

    private func refresh() {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return }
        let descriptions = list.compactMap { item -> [String: Any]? in
            IOPSGetPowerSourceDescription(info, item)?.takeUnretainedValue() as? [String: Any]
        }
        let providingPower = IOPSGetProvidingPowerSourceType(info).map { $0.takeUnretainedValue() as String }
        onChange?(PowerStatus.read(descriptions, providingPower: providingPower), hasReadInitialState)
        hasReadInitialState = true
    }
}
