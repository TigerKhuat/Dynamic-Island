import AppKit
import Observation
import UniformTypeIdentifiers

enum IslandTab: String, CaseIterable, Identifiable {
    case music = "Music"
    case files = "Files"
    var id: Self { self }
    var symbol: String { self == .music ? "waveform" : "tray" }
}

struct ShelfFile: Identifiable, Equatable {
    let url: URL
    var captureID: UUID? = nil
    var captureDeadline: Date? = nil
    var preview: NSImage? = nil
    var id: URL { url }
    var name: String { url.lastPathComponent }
}

@MainActor @Observable
final class IslandModel {
    var selectedTab: IslandTab = .music
    var isExpanded = false
    var isPinned = false
    private(set) var nowPlaying: NowPlayingSnapshot?
    private(set) var artwork: NSImage?
    private(set) var musicTint = ArtworkTint.fallback
    var playback: TimeInterval = 0
    var isScrubbing = false
    var canSkipAd = false
    var isSkippingAd = false
    @ObservationIgnored var onSkipAd: (() -> Void)?
    var isCommandPending = false
    var musicAvailability: String? = "Connecting to music…"
    var power = PowerStatus.disconnected
    private(set) var files: [ShelfFile] = []
    var isDropTargeted = false
    var statusMessage: String?
    var reduceMotion = false
    var screenshotsEnabled = false
    var captureNow = Date()
    var isDraggingFile = false
    var isHovering = false
    @ObservationIgnored private var seekIdentity: [String?]?

    @ObservationIgnored var onPresentationChange: (() -> Void)?
    @ObservationIgnored var onMediaAction: ((MediaAction) -> Void)?
    @ObservationIgnored var onSeek: ((TimeInterval) -> Void)?
    @ObservationIgnored var onCaptureUse: ((UUID) -> Void)?
    @ObservationIgnored var onCaptureDragBegin: ((UUID) -> Void)?
    @ObservationIgnored var onCaptureDragEnd: ((UUID, Bool) -> Void)?
    @ObservationIgnored var onCaptureRemoved: ((UUID) -> Void)?
    @ObservationIgnored private var closeTask: Task<Void, Never>?
    @ObservationIgnored private var messageTask: Task<Void, Never>?
    @ObservationIgnored private var clockTask: Task<Void, Never>?
    @ObservationIgnored private var receivedAt = Date()
    @ObservationIgnored private var revealTask: Task<Void, Never>?
    @ObservationIgnored private var artworkTask: Task<Void, Never>?
    @ObservationIgnored private var artworkRevision = 0
    @ObservationIgnored private let artworkDecoder: @Sendable (Data) -> DecodedArtwork?

    init(artworkDecoder: @escaping @Sendable (Data) -> DecodedArtwork? = ArtworkDecoder.decode) {
        self.artworkDecoder = artworkDecoder
    }

    var isPlaying: Bool { nowPlaying?.playing == true }
    var hasMedia: Bool { nowPlaying?.hasMedia == true }
    var duration: TimeInterval { nowPlaying?.duration ?? 0 }
    var trackTitle: String { nowPlaying?.title ?? "Nothing playing" }
    var sourceName: String {
        guard let id = nowPlaying?.sourceBundleID else { return "Now Playing" }
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
            return url.deletingPathExtension().lastPathComponent
        }
        return "Now Playing"
    }
    var trackSubtitle: String {
        let artist = nowPlaying?.artist?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return artist.isEmpty ? sourceName : artist
    }
    var playbackTime: String { Self.timeString(playback) }
    var remainingTime: String { duration > 0 ? "−" + Self.timeString(duration - playback) : "LIVE" }

    func updateNowPlaying(_ snapshot: NowPlayingSnapshot?) {
        if snapshot?.playbackIdentity != nowPlaying?.playbackIdentity {
            isScrubbing = false
            seekIdentity = nil
        }
        if snapshot?.artworkData != nowPlaying?.artworkData {
            updateArtwork(snapshot?.artworkData)
        }
        nowPlaying = snapshot
        receivedAt = Date()
        if !isScrubbing { playback = snapshot?.elapsed(at: receivedAt, receivedAt: receivedAt) ?? 0 }
    }

    private func updateArtwork(_ data: Data?) {
        artworkTask?.cancel()
        artworkRevision += 1
        let revision = artworkRevision
        guard let data else {
            artwork = nil
            musicTint = .fallback
            return
        }
        let decode = artworkDecoder
        // Publish title/position immediately. Keep the old cover until the new
        // thumbnail is ready; decoding and color extraction never block AppKit.
        artworkTask = Task.detached(priority: .userInitiated) { [weak self] in
            guard !Task.isCancelled else { return }
            let decoded = decode(data)
            guard !Task.isCancelled else { return }
            await self?.applyArtwork(decoded, revision: revision)
        }
    }

    private func applyArtwork(_ decoded: DecodedArtwork?, revision: Int) {
        guard revision == artworkRevision else { return }
        artwork = decoded.map { NSImage(cgImage: $0.image, size: NSSize(width: $0.image.width, height: $0.image.height)) }
        musicTint = decoded?.tint ?? .fallback
    }

    func startClock() {
        guard clockTask == nil else { return }
        clockTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, let self else { return }
                let now = Date()
                if self.files.contains(where: { $0.captureDeadline != nil }) { self.captureNow = now }
                if !self.isScrubbing {
                    self.playback = self.nowPlaying?.elapsed(at: now, receivedAt: self.receivedAt) ?? 0
                }
            }
        }
    }

    func stop() {
        clockTask?.cancel()
        closeTask?.cancel()
        messageTask?.cancel()
        revealTask?.cancel()
        artworkTask?.cancel()
        artworkRevision += 1
    }

    func expand(pin: Bool = false) {
        closeTask?.cancel()
        if pin { isPinned = true }
        guard !isExpanded else { return }
        isExpanded = true
        onPresentationChange?()
    }

    func collapse() {
        closeTask?.cancel()
        isPinned = false
        guard isExpanded else { return }
        isExpanded = false
        onPresentationChange?()
    }

    func pointerExited() {
        guard !isPinned, !isDropTargeted, !isDraggingFile, !isHovering, !isScrubbing else { return }
        closeTask?.cancel()
        closeTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(550))
            guard !Task.isCancelled else { return }
            self?.collapse()
        }
    }

    func togglePin() {
        isPinned.toggle()
        if isPinned { expand() }
    }

    func skipTrack(_ direction: Int) {
        let action: MediaAction = direction < 0 ? .previous : .next
        guard !isCommandPending, nowPlaying?.supports(action) == true else { return }
        onMediaAction?(action)
    }

    func togglePlayback() {
        guard !isCommandPending, let action = nowPlaying?.playPauseAction else { return }
        onMediaAction?(action)
    }

    @discardableResult
    func beginSeeking() -> Bool {
        guard nowPlaying?.canSeek == true, !isCommandPending else { return false }
        closeTask?.cancel()
        seekIdentity = nowPlaying?.playbackIdentity
        isScrubbing = true
        return true
    }

    func previewSeeking(to position: TimeInterval) {
        guard isScrubbing, position.isFinite, seekIdentity == nowPlaying?.playbackIdentity else { return }
        playback = PlaybackPosition.clamp(position, duration: duration)
    }

    func finishSeeking() {
        let shouldCommit = isScrubbing && seekIdentity == nowPlaying?.playbackIdentity
        isScrubbing = false
        seekIdentity = nil
        defer { pointerExited() }
        guard shouldCommit, nowPlaying?.canSeek == true, !isCommandPending else { return }
        playback = PlaybackPosition.clamp(playback, duration: duration)
        onSeek?(playback)
    }

    func updatePower(_ status: PowerStatus, announce: Bool) {
        let justConnected = !power.isConnected && status.isConnected
        power = status
        if announce, justConnected {
            showMessage("Power connected" + (status.percentage.map { " · \($0)%" } ?? ""))
        }
    }

    /// Only references are kept. Removing an entry never moves or deletes its source.
    func addFiles(_ urls: [URL]) {
        var missing = 0
        for url in urls where url.isFileURL {
            let normalized = url.standardizedFileURL.resolvingSymlinksInPath()
            guard FileManager.default.fileExists(atPath: normalized.path) else {
                missing += 1
                continue
            }
            if !files.contains(where: { $0.url == normalized }) {
                files.append(ShelfFile(url: normalized))
            }
        }
        selectedTab = .files
        expand(pin: true)
        if missing > 0 { showMessage("Some files are no longer available") }
    }

    func addScreenshot(_ capture: CapturedScreenshot, url: URL) {
        guard !files.contains(where: { $0.captureID == capture.id }) else { return }
        var preview: NSImage?
        if let source = CGImageSourceCreateWithURL(url as CFURL, nil),
           let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
               kCGImageSourceCreateThumbnailFromImageAlways: true,
               kCGImageSourceThumbnailMaxPixelSize: 144,
               kCGImageSourceCreateThumbnailWithTransform: true
           ] as CFDictionary) {
            preview = NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height))
        }
        files.append(ShelfFile(url: url, captureID: capture.id, captureDeadline: capture.used ? nil : capture.deadline, preview: preview))
        captureNow = Date()
        selectedTab = .files
        expand()
        revealTask?.cancel()
        revealTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            self?.pointerExited()
        }
    }

    func screenshotKept(_ id: UUID) {
        guard let index = files.firstIndex(where: { $0.captureID == id }) else { return }
        files[index].captureDeadline = nil
    }

    func screenshotDelivered(_ id: UUID, to url: URL) {
        files.removeAll { $0.captureID == id }
        showMessage("Screenshot saved to Desktop")
    }

    func beginDragging(_ file: ShelfFile) {
        isDraggingFile = true
        closeTask?.cancel()
        if let id = file.captureID { onCaptureDragBegin?(id) }
    }

    func endDragging(_ file: ShelfFile, used: Bool) {
        isDraggingFile = false
        if let id = file.captureID { onCaptureDragEnd?(id, used) }
        pointerExited()
    }

    func removeFile(_ file: ShelfFile) {
        if let id = file.captureID { onCaptureRemoved?(id) }
        files.removeAll { $0.id == file.id }
    }

    func clearFiles() {
        for file in files { if let id = file.captureID { onCaptureRemoved?(id) } }
        files.removeAll()
    }

    func openFile(_ file: ShelfFile) {
        guard FileManager.default.fileExists(atPath: file.url.path), NSWorkspace.shared.open(file.url) else {
            showMessage("File unavailable. It may have moved.")
            return
        }
        if let id = file.captureID { onCaptureUse?(id) }
    }

    func copyFile(_ file: ShelfFile) {
        guard FileManager.default.fileExists(atPath: file.url.path) else {
            showMessage("File unavailable. It may have moved.")
            return
        }
        let item = NSPasteboardItem()
        item.setString(file.url.absoluteString, forType: .fileURL)
        if let type = UTType(filenameExtension: file.url.pathExtension), type.conforms(to: .image),
           let data = try? Data(contentsOf: file.url, options: .mappedIfSafe) {
            item.setData(data, forType: NSPasteboard.PasteboardType(type.identifier))
        }
        NSPasteboard.general.clearContents()
        if NSPasteboard.general.writeObjects([item]) {
            if let id = file.captureID { onCaptureUse?(id) }
            showMessage("Copied to clipboard")
        }
    }

    func chooseFiles() {
        expand(pin: true)
        selectedTab = .files
        let picker = NSOpenPanel()
        picker.title = "Add files to the temporary shelf"
        picker.prompt = "Add to shelf"
        picker.allowsMultipleSelection = true
        picker.canChooseDirectories = true
        picker.canChooseFiles = true
        picker.begin { [weak self] response in
            guard response == .OK else { return }
            self?.addFiles(picker.urls)
        }
    }

    @discardableResult
    func receiveFiles(_ providers: [NSItemProvider]) -> Bool {
        let accepted = providers.filter { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }
        guard !accepted.isEmpty else { return false }
        selectedTab = .files
        expand(pin: true)
        // Begin loading in the drop callback, as required by NSItemProvider.
        for provider in accepted {
            provider.loadDataRepresentation(forTypeIdentifier: UTType.fileURL.identifier) { [weak self] data, _ in
                let url = data.flatMap { URL(dataRepresentation: $0, relativeTo: nil) }
                Task { @MainActor [weak self] in
                    guard let url, url.isFileURL else {
                        self?.showMessage("Could not add this file")
                        return
                    }
                    self?.addFiles([url])
                }
            }
        }
        return true
    }

    func showMessage(_ message: String) {
        messageTask?.cancel()
        statusMessage = message
        messageTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            self?.statusMessage = nil
        }
    }

    static func timeString(_ seconds: TimeInterval) -> String {
        let value = max(0, Int(floor(seconds)))
        return String(format: "%d:%02d", value / 60, value % 60)
    }
}
