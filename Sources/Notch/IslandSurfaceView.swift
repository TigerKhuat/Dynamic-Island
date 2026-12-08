import AppKit
import QuartzCore
import SwiftUI

/// A native backing surface stays attached to the screen while SwiftUI relayouts.
@MainActor
final class IslandSurfaceView: NSView {
    private let surface = CAShapeLayer()
    private let contentMask = CAShapeLayer()
    private let hosting: NSHostingView<IslandView>

    override var isFlipped: Bool { true }

    init(model: IslandModel, geometry: IslandGeometry) {
        hosting = NSHostingView(rootView: IslandView(model: model, geometry: geometry))
        super.init(frame: .zero)
        wantsLayer = true
        layer?.masksToBounds = true
        surface.fillColor = NSColor.black.cgColor
        surface.strokeColor = NSColor.white.withAlphaComponent(0.065).cgColor
        surface.lineWidth = 0.7
        layer?.addSublayer(surface)
        hosting.sizingOptions = []
        hosting.wantsLayer = true
        hosting.layer?.mask = contentMask
        addSubview(hosting)
    }

    required init?(coder: NSCoder) { nil }

    func updateFrame(_ frame: CGRect) {
        self.frame = frame
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        surface.frame = bounds
        surface.path = Self.path(in: bounds)
        hosting.frame = bounds
        contentMask.frame = bounds
        contentMask.path = surface.path
        CATransaction.commit()
        hosting.layoutSubtreeIfNeeded()
        needsDisplay = true
    }

    override func layout() {
        super.layout()
        updateFrame(frame)
    }

    private static func path(in rect: CGRect) -> CGPath {
        let p = CGMutablePath()
        let shoulder: CGFloat = 10
        let radius = min(24, rect.height * 0.44)
        p.move(to: .zero)
        p.addLine(to: CGPoint(x: rect.width, y: 0))
        p.addQuadCurve(to: CGPoint(x: rect.width - shoulder, y: shoulder), control: CGPoint(x: rect.width - shoulder, y: 0))
        p.addLine(to: CGPoint(x: rect.width - shoulder, y: rect.height - radius))
        p.addQuadCurve(to: CGPoint(x: rect.width - shoulder - radius, y: rect.height), control: CGPoint(x: rect.width - shoulder, y: rect.height))
        p.addLine(to: CGPoint(x: shoulder + radius, y: rect.height))
        p.addQuadCurve(to: CGPoint(x: shoulder, y: rect.height - radius), control: CGPoint(x: shoulder, y: rect.height))
        p.addLine(to: CGPoint(x: shoulder, y: shoulder))
        p.addQuadCurve(to: .zero, control: CGPoint(x: shoulder, y: 0))
        p.closeSubpath()
        return p
    }
}
