import AppKit

struct IslandGeometry {
    let screenFrame: CGRect
    let cameraWidth: CGFloat
    let topInset: CGFloat
    let hasNotch: Bool

    init(screenFrame: CGRect, topInset: CGFloat, leftArea: CGRect?, rightArea: CGRect?) {
        self.screenFrame = screenFrame
        hasNotch = topInset > 0 && leftArea != nil && rightArea != nil
        self.topInset = hasNotch ? topInset : max(32, topInset)
        if hasNotch, let leftArea, let rightArea {
            cameraWidth = max(0, rightArea.minX - leftArea.maxX)
        } else {
            cameraWidth = 120
        }
    }

    @MainActor init(screen: NSScreen) {
        self.init(
            screenFrame: screen.frame,
            topInset: screen.safeAreaInsets.top,
            leftArea: screen.auxiliaryTopLeftArea,
            rightArea: screen.auxiliaryTopRightArea
        )
    }

    var compactWidth: CGFloat { max(284, cameraWidth + 140) }
    // End at the physical camera area's lower edge; only displays without a
    // notch need the extra height of the floating pill fallback.
    var compactHeight: CGFloat { hasNotch ? topInset : topInset + 9 }
    // About half the previous expanded area, preserving the physical camera gap.
    var expandedWidth: CGFloat { min(max(400, compactWidth), screenFrame.width - 32) }
    var expandedHeight: CGFloat { compactHeight + 145 }

    func frame(expanded: Bool) -> CGRect {
        let size = CGSize(
            width: expanded ? expandedWidth : compactWidth,
            height: expanded ? expandedHeight : compactHeight
        )
        return frame(size: size)
    }

    func frame(size: CGSize) -> CGRect {
        CGRect(x: screenFrame.midX - size.width / 2,
                      y: screenFrame.maxY - size.height,
               width: size.width, height: size.height)
    }
}
