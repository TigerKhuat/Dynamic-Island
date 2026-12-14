import AppKit
import Testing
@testable import Notch

@MainActor
struct SkipAdButtonTests {
    @Test func firstClickIsAcceptedWithoutRequiringThePanelToBecomeKey() {
        _ = NSApplication.shared
        let button = FirstClickSkipButton(frame: NSRect(x: 0, y: 0, width: 68, height: 26))
        #expect(button.acceptsFirstMouse(for: nil))
        #expect(!button.needsPanelToBecomeKey)
        var requests = 0
        let view = SkipAdButton(isPending: false, isEnabled: true, tint: .fallback) { requests += 1 }
        let coordinator = view.makeCoordinator()
        button.target = coordinator
        button.action = #selector(SkipAdButton.Coordinator.pressed(_:))
        button.performClick(nil)
        #expect(requests == 1)
    }

    @Test func pendingOrUnavailableActionsNeverSendAnotherSkip() {
        _ = NSApplication.shared
        var requests = 0
        let button = FirstClickSkipButton(frame: .zero)
        let pending = SkipAdButton(isPending: true, isEnabled: true, tint: .fallback) { requests += 1 }
        let coordinator = pending.makeCoordinator()
        button.target = coordinator
        button.action = #selector(SkipAdButton.Coordinator.pressed(_:))
        button.performClick(nil)
        #expect(requests == 0)
        coordinator.parent = SkipAdButton(isPending: false, isEnabled: false, tint: .fallback) { requests += 1 }
        button.performClick(nil)
        #expect(requests == 0)
        coordinator.parent = SkipAdButton(isPending: false, isEnabled: true, tint: .fallback) { requests += 1 }
        button.isEnabled = false
        button.performClick(nil)
        #expect(requests == 0)
    }
}
