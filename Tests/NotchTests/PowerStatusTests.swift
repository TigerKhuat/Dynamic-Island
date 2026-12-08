import IOKit.ps
import Testing
@testable import Notch

struct PowerStatusTests {
    private func battery(connected: Bool, charging: Bool) -> [String: Any] {
        [kIOPSTypeKey: kIOPSInternalBatteryType,
         kIOPSIsPresentKey: true,
         kIOPSPowerSourceStateKey: connected ? kIOPSACPowerValue : kIOPSBatteryPowerValue,
         kIOPSIsChargingKey: charging,
         kIOPSCurrentCapacityKey: 82,
         kIOPSMaxCapacityKey: 100]
    }

    @Test func pluggedInDoesNotAlwaysMeanCharging() {
        let held = PowerStatus.read([battery(connected: true, charging: false)])
        #expect(held.isConnected)
        #expect(!held.isCharging)
        #expect(held.label == "Power connected · 82%")
        let charging = PowerStatus.read([battery(connected: true, charging: true)])
        #expect(charging.isCharging)
        #expect(charging.label == "Charging · 82%")
    }

    @Test func disconnectedAndDesktopHaveNoChargingIndicator() {
        let unplugged = PowerStatus.read([battery(connected: false, charging: false)])
        #expect(!unplugged.isConnected && !unplugged.isCharging)
        #expect(PowerStatus.read([]) == .disconnected)
        #expect(PowerStatus.read([[kIOPSTypeKey: kIOPSUPSType]]) == .disconnected)
    }

    @Test func invalidCapacityDoesNotDivideByZero() {
        var description = battery(connected: true, charging: true)
        description[kIOPSMaxCapacityKey] = 0
        #expect(PowerStatus.read([description]).percentage == nil)
    }

    @Test func adapterCanBeConnectedWhileBatteryDischarges() {
        let status = PowerStatus.read([battery(connected: false, charging: false)], providingPower: kIOPSACPowerValue)
        #expect(status.isConnected)
        #expect(!status.isCharging)
        #expect(status.label == "Power connected · 82%")
    }
}
