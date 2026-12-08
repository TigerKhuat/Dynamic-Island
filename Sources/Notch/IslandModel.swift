import AppKit
import ImageIO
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
    var playback: TimeInterval = 0
    var isScrubbing = false
    var isCommandPending = false
    var musicAvailability: String? = "Connecting to music…"
    var power = PowerStatus.disconnected
    private(set) var files: [ShelfFile] = []
    var isDropTargeted = false
    var statusMessage: String?
    var reduceMotion = false

    @ObservationIgnored var onPresentationChange: (() -> Void)?
    @ObservationIgnored var onMediaAction: ((MediaAction) -> Void)?
    @ObservationIgnored var onSeek: ((TimeInterval) -> Void)?
    @ObservationIgnored private var closeTask: Task<Void, Never>?
    @ObservationIgnored private var messageTask: Task<Void, Never>?
    @ObservationIgnored private var clockTask: Task<Void, Never>?
    @ObservationIgnored private var receivedAt = Date()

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
        if snapshot?.artworkData != nowPlaying?.artworkData {
            artwork = snapshot?.artworkData.flatMap(Self.decodeArtwork)
        }
        nowPlaying = snapshot
        receivedAt = Date()
        if !isScrubbing { playback = snapshot?.elapsed(at: receivedAt, receivedAt: receivedAt) ?? 0 }
    }

    private static func decodeArtwork(_ data: Data) -> NSImage? {
        guard data.count <= 8 * 1_024 * 1_024,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: 256,
                kCGImageSourceCreateThumbnailWithTransform: true
              ] as CFDictionary) else { return nil }
        return NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height))
    }

    func startClock() {
        guard clockTask == nil else { return }
        clockTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, let self else { return }
                let now = Date()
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
        guard !isPinned, !isDropTargeted else { return }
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

    func finishSeeking() {
        isScrubbing = false
        guard nowPlaying?.canSeek == true, !isCommandPending else { return }
        onSeek?(min(duration, max(0, playback)))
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

    func removeFile(_ file: ShelfFile) { files.removeAll { $0.id == file.id } }
    func clearFiles() { files.removeAll() }

    func openFile(_ file: ShelfFile) {
        guard FileManager.default.fileExists(atPath: file.url.path), NSWorkspace.shared.open(file.url) else {
            showMessage("File unavailable. It may have moved.")
            return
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
