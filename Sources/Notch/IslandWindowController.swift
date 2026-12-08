import AppKit
import QuartzCore
import SwiftUI

@MainActor
final class IslandWindowController: NSObject {
    let model = IslandModel()
    private var panel: IslandPanel?
    private var screenID: NSNumber?
    private let powerMonitor = PowerMonitor()

    override init() {
        super.init()
        model.onPresentationChange = { [weak self] in self?.resize() }
        powerMonitor.onChange = { [weak model] status, announce in
            model?.updatePower(status, announce: announce)
        }
        NotificationCenter.default.addObserver(
            self, selector: #selector(screenConfigurationChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil
        )
    }

    func show() {
        guard let screen = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? NSScreen.screens.first else { return }
        mount(on: screen)
        model.startClock()
        powerMonitor.start()
    }

    func stop() {
        model.stop()
        powerMonitor.stop()
    }

    func open() { model.expand(pin: true) }

    func moveToActiveDisplay() {
        let point = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(point) }) else { return }
        mount(on: screen)
    }

    @objc private func screenConfigurationChanged() {
        guard let screen = selectedScreen ?? NSScreen.screens.first else { return }
        mount(on: screen)
    }

    private var selectedScreen: NSScreen? {
        NSScreen.screens.first { ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber) == screenID }
    }

    private func mount(on screen: NSScreen) {
        screenID = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
        let geometry = IslandGeometry(screen: screen)
        if panel == nil {
            let window = IslandPanel(
                contentRect: geometry.frame(expanded: model.isExpanded),
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered, defer: false
            )
            window.backgroundColor = .clear
            window.isOpaque = false
            window.hasShadow = false
            window.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            window.isMovable = false
            window.hidesOnDeactivate = false
            window.isReleasedWhenClosed = false
            window.animationBehavior = .none
            window.setAccessibilityLabel("Notch prototype island")
            window.onEscape = { [weak model] in model?.collapse() }
            panel = window
        }
        // Use the actual visible size rather than a large invisible overlay that blocks clicks.
        let hostingView = NSHostingView(rootView: IslandView(model: model, geometry: geometry))
        hostingView.sizingOptions = []
        panel?.contentView = hostingView
        panel?.setFrame(geometry.frame(expanded: model.isExpanded), display: true)
        panel?.orderFrontRegardless()
    }

    private func resize() {
        guard let panel, let screen = selectedScreen else { return }
        let geometry = IslandGeometry(screen: screen)
        let reduceMotion = model.reduceMotion || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        NSAnimationContext.runAnimationGroup { context in
            context.duration = reduceMotion ? 0 : 0.36
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 0.8, 0.24, 1)
            panel.animator().setFrame(geometry.frame(expanded: model.isExpanded), display: true)
        }
    }
}

@MainActor
private final class IslandPanel: NSPanel {
    var onEscape: (() -> Void)?
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) { onEscape?() }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { onEscape?() } else { super.keyDown(with: event) }
    }
}
