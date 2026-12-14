import AppKit
import SwiftUI

/// Native tracking and accessibility keep clicks/drags working in the non-activating island panel.
struct PlaybackSlider: NSViewRepresentable {
    let position: TimeInterval
    let duration: TimeInterval
    let canSeek: Bool
    let tint: ArtworkTint
    let onBegin: () -> Bool
    let onPreview: (TimeInterval) -> Void
    let onCommit: () -> TimeInterval

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> PlaybackSliderControl {
        let slider = PlaybackSliderControl()
        slider.cell = PlaybackSliderCell()
        slider.isContinuous = true
        slider.controlSize = .small
        slider.focusRingType = .none
        slider.target = context.coordinator
        slider.action = #selector(Coordinator.changed(_:))
        slider.setAccessibilityLabel("Playback position")
        return slider
    }

    func updateNSView(_ slider: PlaybackSliderControl, context: Context) {
        context.coordinator.parent = self
        slider.minValue = 0
        slider.maxValue = duration.isFinite && duration > 0 ? duration : 1
        slider.latestPosition = PlaybackPosition.clamp(position, duration: duration)
        if !slider.isInteracting { slider.doubleValue = slider.latestPosition }
        slider.isEnabled = canSeek
        slider.toolTip = canSeek ? "Click or drag to seek · Arrow keys: 5 seconds" : "This player does not support seeking"
        slider.onBegin = onBegin
        slider.onPreview = onPreview
        slider.onCommit = onCommit
        if let cell = slider.cell as? PlaybackSliderCell {
            cell.tint = tint.nsColor
            cell.showsKnob = canSeek
        }
        slider.needsDisplay = true
    }

    @MainActor final class Coordinator: NSObject {
        var parent: PlaybackSlider
        init(_ parent: PlaybackSlider) { self.parent = parent }
        @objc func changed(_ sender: PlaybackSliderControl) {
            if sender.isInteracting { parent.onPreview(sender.doubleValue) }
            else if parent.onBegin() {
                // Keyboard and accessibility changes commit immediately; mouse drags commit on release.
                parent.onPreview(sender.doubleValue)
                sender.latestPosition = parent.onCommit()
                sender.doubleValue = sender.latestPosition
            }
        }
    }
}

@MainActor
final class PlaybackSliderControl: NSSlider {
    var onBegin: (() -> Bool)?
    var onPreview: ((TimeInterval) -> Void)?
    var onCommit: (() -> TimeInterval)?
    var isInteracting = false
    var latestPosition: TimeInterval = 0

    override var acceptsFirstResponder: Bool { isEnabled }
    override var needsPanelToBecomeKey: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        guard isEnabled, onBegin?() == true else { return }
        window?.makeKey()
        window?.makeFirstResponder(self)
        isInteracting = true
        super.mouseDown(with: event)
        onPreview?(doubleValue)
        isInteracting = false
        latestPosition = onCommit?() ?? latestPosition
        doubleValue = latestPosition
        needsDisplay = true
    }

    override func keyDown(with event: NSEvent) {
        guard isEnabled else { return }
        let step = event.modifierFlags.contains(.shift) ? 15.0 : 5.0
        switch event.keyCode {
        case 123, 125: doubleValue = max(minValue, doubleValue - step)
        case 124, 126: doubleValue = min(maxValue, doubleValue + step)
        case 115: doubleValue = minValue
        case 119: doubleValue = maxValue
        default: super.keyDown(with: event); return
        }
        sendAction(action, to: target)
    }
}

@MainActor
final class PlaybackSliderCell: NSSliderCell {
    var tint = ArtworkTint.fallback.nsColor
    var showsKnob = true
    override var knobThickness: CGFloat { 11 }

    override func barRect(flipped: Bool) -> NSRect {
        guard let view = controlView else { return .zero }
        return NSRect(x: 6, y: (view.bounds.height - 6) / 2, width: max(0, view.bounds.width - 12), height: 6)
    }

    private var fraction: Double { maxValue > minValue ? min(1, max(0, (doubleValue - minValue) / (maxValue - minValue))) : 0 }

    override func knobRect(flipped: Bool) -> NSRect {
        let bar = barRect(flipped: flipped)
        return NSRect(x: bar.minX + bar.width * fraction - 5.5, y: bar.midY - 5.5, width: 11, height: 11)
    }

    override func drawBar(inside rect: NSRect, flipped: Bool) {
        tint.withAlphaComponent(0.22).setFill()
        NSBezierPath(roundedRect: rect, xRadius: 3, yRadius: 3).fill()
        let filled = NSRect(x: rect.minX, y: rect.minY, width: rect.width * fraction, height: rect.height)
        tint.setFill()
        NSBezierPath(roundedRect: filled, xRadius: 3, yRadius: 3).fill()
    }

    override func drawKnob(_ knobRect: NSRect) {
        guard showsKnob else { return }
        let knob = NSBezierPath(ovalIn: knobRect.insetBy(dx: 0.75, dy: 0.75))
        tint.setFill(); knob.fill()
        NSColor.white.withAlphaComponent(0.95).setStroke()
        knob.lineWidth = 1.5; knob.stroke()
    }
}

enum PlaybackPosition {
    static func clamp(_ position: TimeInterval, duration: TimeInterval) -> TimeInterval {
        guard position.isFinite, duration.isFinite, duration > 0 else { return 0 }
        return min(duration, max(0, position))
    }
}
