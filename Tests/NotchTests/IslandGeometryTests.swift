import Foundation
import Testing
@testable import Notch

struct IslandGeometryTests {
    @Test func everyAnimationFrameRemainsAttachedToScreenTop() {
        let geometry = IslandGeometry(screenFrame: CGRect(x: -1512, y: -200, width: 1512, height: 982), topInset: 37, leftArea: nil, rightArea: nil)
        let compact = geometry.frame(expanded: false).size
        let expanded = geometry.frame(expanded: true).size
        for step in 0...60 {
            let progress = Double(step) / 60
            let size = CGSize(width: compact.width + (expanded.width - compact.width) * progress,
                              height: compact.height + (expanded.height - compact.height) * progress)
            let frame = geometry.frame(size: size)
            #expect(abs(frame.maxY - geometry.screenFrame.maxY) < 0.0001)
            #expect(abs(frame.midX - geometry.screenFrame.midX) < 0.0001)
        }
    }

    @Test func expandedAreaIsAboutHalfTheOriginal() {
        let geometry = IslandGeometry(screenFrame: CGRect(x: 0, y: 0, width: 1512, height: 982), topInset: 0, leftArea: nil, rightArea: nil)
        let oldArea = 492.0 * (geometry.topInset + 294)
        let newArea = geometry.expandedWidth * geometry.expandedHeight
        #expect((0.45...0.55).contains(newArea / oldArea))
    }

    @Test func physicalNotchGapAndScreenTopArePreserved() {
        let geometry = IslandGeometry(
            screenFrame: CGRect(x: 1_920, y: -200, width: 1_512, height: 982),
            topInset: 37,
            leftArea: CGRect(x: 1_920, y: 745, width: 656, height: 37),
            rightArea: CGRect(x: 2_776, y: 745, width: 656, height: 37)
        )
        #expect(geometry.hasNotch)
        #expect(geometry.cameraWidth == 200)
        for expanded in [false, true] {
            let frame = geometry.frame(expanded: expanded)
            #expect(frame.maxY == 782)
            #expect(frame.midX == 2_676)
            #expect(geometry.screenFrame.contains(frame))
        }
    }

    @Test func externalDisplayUsesCompactPillFallback() {
        let geometry = IslandGeometry(screenFrame: CGRect(x: -1_920, y: 0, width: 1_920, height: 1_080), topInset: 0, leftArea: nil, rightArea: nil)
        #expect(!geometry.hasNotch)
        #expect(geometry.frame(expanded: false).maxY == 1_080)
        #expect(geometry.frame(expanded: true).midX == -960)
        #expect(geometry.expandedWidth > geometry.compactWidth)
    }
}
