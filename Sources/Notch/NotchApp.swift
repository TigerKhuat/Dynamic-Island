import AppKit
import SwiftUI
import Observation

@main
struct NotchApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra("Notch Prototype", systemImage: "capsule.tophalf.filled") {
            Button("Open island") { delegate.controller?.open() }
            Button("Collapse island") { delegate.controller?.model.collapse() }
            Divider()
            ForEach(IslandTab.allCases) { tab in
                Button("Preview \(tab.rawValue)") {
                    delegate.controller?.model.selectedTab = tab
                    delegate.controller?.open()
                }
            }
            Divider()
            Button("Add files…") { delegate.controller?.model.chooseFiles() }
            Button("Reconnect music") { delegate.controller?.reconnectMusic() }
            Divider()
            ScreenshotMenu(delegate: delegate)
            Divider()
            Button("Move to active display") { delegate.controller?.moveToActiveDisplay() }
            Divider()
            Text("Now Playing · local file shelf")
            Button("Quit Notch") { NSApplication.shared.terminate(nil) }.keyboardShortcut("q")
        }
    }
}

private struct ScreenshotMenu: View {
    let delegate: AppDelegate

    var body: some View {
        if let controller = delegate.controller {
            Toggle("Collect screenshots · 10 seconds", isOn: Binding(
                get: { controller.model.screenshotsEnabled },
                set: { controller.setScreenshotCollection($0) }
            ))
            Button("Open kept screenshots") { controller.openScreenshotFolder() }
        }
    }
}

@MainActor
@Observable
final class AppDelegate: NSObject, NSApplicationDelegate {
    var controller: IslandWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApplication.shared.setActivationPolicy(.accessory)
        controller = IslandWindowController()
        controller?.show()
    }

    func applicationWillTerminate(_ notification: Notification) {
        controller?.stop()
    }
}
