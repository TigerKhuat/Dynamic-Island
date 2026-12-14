import AppKit
import SwiftUI

struct TrackSkipButton: NSViewRepresentable {
    let isNext: Bool
    let isEnabled: Bool
    let action: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> FirstClickTrackButton {
        let button = FirstClickTrackButton(frame: .zero)
        button.setButtonType(.momentaryPushIn)
        button.isBordered = false
        button.imagePosition = .imageOnly
        button.focusRingType = .none
        button.target = context.coordinator
        button.action = #selector(Coordinator.pressed(_:))
        return button
    }

    func updateNSView(_ button: FirstClickTrackButton, context: Context) {
        context.coordinator.parent = self
        let label = isNext ? "Next track" : "Previous track"
        button.image = NSImage(systemSymbolName: isNext ? "forward.fill" : "backward.fill", accessibilityDescription: label)?
            .withSymbolConfiguration(.init(pointSize: 12, weight: .semibold))
        button.contentTintColor = .white
        button.isEnabled = isEnabled
        button.toolTip = label
        button.setAccessibilityLabel(label)
    }

    @MainActor final class Coordinator: NSObject {
        var parent: TrackSkipButton
        init(_ parent: TrackSkipButton) { self.parent = parent }
        @objc func pressed(_ sender: NSButton) {
            guard sender.isEnabled, parent.isEnabled else { return }
            parent.action()
        }
    }
}

@MainActor
final class FirstClickTrackButton: NSButton {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var needsPanelToBecomeKey: Bool { false }
}
