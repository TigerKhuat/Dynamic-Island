import AppKit
import Observation
import UniformTypeIdentifiers

enum IslandTab: String, CaseIterable, Identifiable {
    case music = "Music"
    case files = "Files"
    var id: Self { self }
    var symbol: String { self == .music ? "waveform" : "tray" }
}

struct DemoTrack: Equatable {
    let title: String
    let artist: String
    let duration: TimeInterval
    static let playlist = [
        DemoTrack(title: "Weightless", artist: "The Night Sessions", duration: 224),
        DemoTrack(title: "Golden Hour", artist: "Sunday Radio", duration: 198),
        DemoTrack(title: "A Little Further", artist: "Quiet Company", duration: 247)
    ]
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
    var isPlaying = true
    var trackIndex = 0
    var playback: TimeInterval = 68
    var power = PowerStatus.disconnected
    private(set) var files: [ShelfFile] = []
    var isDropTargeted = false
    var statusMessage: String?
    var reduceMotion = false

    @ObservationIgnored var onPresentationChange: (() -> Void)?
    @ObservationIgnored private var closeTask: Task<Void, Never>?
    @ObservationIgnored private var messageTask: Task<Void, Never>?
    @ObservationIgnored private var clockTask: Task<Void, Never>?
    @ObservationIgnored private var lastTick = Date()

    var track: DemoTrack { DemoTrack.playlist[trackIndex] }
    var playbackTime: String { Self.timeString(playback) }
    var remainingTime: String { "−" + Self.timeString(track.duration - playback) }

    func startClock() {
        guard clockTask == nil else { return }
        lastTick = Date()
        clockTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, let self else { return }
                let now = Date()
                let elapsed = max(0, now.timeIntervalSince(self.lastTick))
                self.lastTick = now
                if self.isPlaying {
                    self.playback = min(self.track.duration, self.playback + elapsed)
                    if self.playback >= self.track.duration { self.skipTrack(1) }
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
        trackIndex = (trackIndex + direction + DemoTrack.playlist.count) % DemoTrack.playlist.count
        playback = 0
        lastTick = Date()
    }

    func togglePlayback() {
        isPlaying.toggle()
        lastTick = Date()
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
