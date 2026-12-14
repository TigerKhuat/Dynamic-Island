import AppKit
import SwiftUI

/// An actual NSButton receives the first click even while Chrome remains the active app.
/// Plain SwiftUI buttons in a non-activating panel can otherwise spend that click on focus.
struct SkipAdButton: NSViewRepresentable {
    let isPending: Bool
    let isEnabled: Bool
    let tint: ArtworkTint
    let action: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> FirstClickSkipButton {
        let button = FirstClickSkipButton(frame: .zero)
        button.setButtonType(.momentaryPushIn)
        button.bezelStyle = .rounded
        button.isBordered = false
        button.focusRingType = .none
        button.wantsLayer = true
        button.layer?.cornerRadius = 13
        button.target = context.coordinator
        button.action = #selector(Coordinator.pressed(_:))
        return button
    }

    func updateNSView(_ button: FirstClickSkipButton, context: Context) {
        context.coordinator.parent = self
        let title = isPending ? "Skipping…" : "Skip Ad"
        button.title = title
        button.isEnabled = isEnabled && !isPending
        button.attributedTitle = NSAttributedString(string: title, attributes: [
            .font: NSFont.systemFont(ofSize: 10, weight: .semibold),
            .foregroundColor: tint.nsColor.withAlphaComponent(button.isEnabled ? 1 : 0.6)
        ])
        button.layer?.backgroundColor = tint.nsColor.withAlphaComponent(0.14).cgColor
        button.toolTip = "Skip the available YouTube ad without switching tabs"
        button.setAccessibilityLabel(title)
    }

    @MainActor final class Coordinator: NSObject {
        var parent: SkipAdButton
        init(_ parent: SkipAdButton) { self.parent = parent }
        @objc func pressed(_ sender: NSButton) {
            guard sender.isEnabled, parent.isEnabled, !parent.isPending else { return }
            parent.action()
        }
    }
}

@MainActor
final class FirstClickSkipButton: NSButton {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    // Skipping an ad should neither activate Notch nor steal Chrome's keyboard focus.
    override var needsPanelToBecomeKey: Bool { false }
}
