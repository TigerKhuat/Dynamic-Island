import AppKit
import QuartzCore
import SwiftUI

@MainActor
final class IslandWindowController: NSObject {
    let model = IslandModel()
    private var panel: IslandPanel?
    private var screenID: NSNumber?
    private let powerMonitor = PowerMonitor()
    private let music = NowPlayingService()
    private let youtube = YouTubeAdBridge()
    private let screenshots = ScreenshotService()
    private var surfaceView: IslandSurfaceView?
    private var motionTimer: Timer?
    private var motion: (start: CGSize, target: CGSize, geometry: IslandGeometry, time: CFTimeInterval)?

    override init() {
        super.init()
        model.onPresentationChange = { [weak self] in self?.resize() }
        powerMonitor.onChange = { [weak model] status, announce in
            model?.updatePower(status, announce: announce)
        }
        music.onUpdate = { [weak model] in model?.updateNowPlaying($0) }
        music.onAvailability = { [weak model] in model?.musicAvailability = $0 }
        music.onCommandPending = { [weak model] in model?.isCommandPending = $0 }
        music.onError = { [weak model] in model?.showMessage($0) }
        model.onMediaAction = { [weak music] in music?.send($0) }
        model.onSeek = { [weak music, weak model] position in
            guard let model else { return }
            let identity = model.nowPlaying?.playbackIdentity
            let wasPaused = !model.isPlaying && model.nowPlaying?.supports(.pause) == true
            music?.seek(to: position, pauseAfterSeeking: { [weak model] in
                wasPaused && model?.nowPlaying?.playbackIdentity == identity
            })
        }
        screenshots.onCapture = { [weak model] in model?.addScreenshot($0, url: $1) }
        screenshots.onKept = { [weak model] in model?.screenshotKept($0) }
        screenshots.onDelivered = { [weak model] in model?.screenshotDelivered($0, to: $1) }
        screenshots.onEnabled = { [weak model] in model?.screenshotsEnabled = $0 }
        screenshots.onError = { [weak model] in model?.showMessage($0) }
        model.onCaptureUse = { [weak screenshots] in screenshots?.keep($0) }
        model.onCaptureDragBegin = { [weak screenshots] in screenshots?.beginDrag($0) }
        model.onCaptureDragEnd = { [weak screenshots] in screenshots?.endDrag($0, used: $1) }
        model.onCaptureRemoved = { [weak screenshots] in screenshots?.removeShelfReference($0) }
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
        music.start()
        youtube.start(model: model)
        screenshots.start()
    }

    func stop() {
        model.stop()
        powerMonitor.stop()
        music.stop()
        youtube.stop()
        screenshots.stop()
        motionTimer?.invalidate()
    }

    func prepareYouTubeExtension() { youtube.prepareExtension() }
    func reconnectMusic() { music.start() }
    func setScreenshotCollection(_ enabled: Bool) { screenshots.setEnabled(enabled) }
    func openScreenshotFolder() { screenshots.openFolder() }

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
            window.becomesKeyOnlyIfNeeded = true
            window.isReleasedWhenClosed = false
            window.animationBehavior = .none
            window.setAccessibilityLabel("Notch prototype island")
            window.onEscape = { [weak model] in model?.collapse() }
            panel = window
        }
        // Use the actual visible size rather than a large invisible overlay that blocks clicks.
        motionTimer?.invalidate()
        let surface = IslandSurfaceView(model: model, geometry: geometry)
        surfaceView = surface
        panel?.contentView = surface
        panel?.setFrame(geometry.frame(expanded: model.isExpanded), display: true)
        surface.updateFrame(CGRect(origin: .zero, size: geometry.frame(expanded: model.isExpanded).size))
        panel?.orderFrontRegardless()
    }

    private func resize() {
        guard let panel, let screen = selectedScreen else { return }
        let geometry = IslandGeometry(screen: screen)
        let reduceMotion = model.reduceMotion || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        motionTimer?.invalidate()
        let target = geometry.frame(expanded: model.isExpanded)
        let startSize = panel.frame.size
        guard !reduceMotion else {
            applyFrame(target)
            return
        }
        motion = (startSize, target.size, geometry, CACurrentMediaTime())
        let refreshRate = max(60, screen.maximumFramesPerSecond)
        let timer = Timer(timeInterval: 1 / Double(refreshRate), target: self,
                          selector: #selector(motionTick(_:)), userInfo: nil, repeats: true)
        timer.tolerance = 0.001
        motionTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    @objc private func motionTick(_ timer: Timer) {
        guard let motion else { timer.invalidate(); return }
        let t = min(1, (CACurrentMediaTime() - motion.time) / 0.30)
        let eased = 1 - pow(1 - t, 3)
        let size = CGSize(width: motion.start.width + (motion.target.width - motion.start.width) * eased,
                          height: motion.start.height + (motion.target.height - motion.start.height) * eased)
        // Recalculate origin from this same size each frame: maxY never moves.
        applyFrame(motion.geometry.frame(size: size))
        if t >= 1 {
            timer.invalidate()
            self.motion = nil
        }
    }

    private func applyFrame(_ frame: CGRect) {
        guard let panel else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        panel.setFrame(frame, display: false)
        surfaceView?.updateFrame(CGRect(origin: .zero, size: frame.size))
        panel.displayIfNeeded()
        CATransaction.commit()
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
