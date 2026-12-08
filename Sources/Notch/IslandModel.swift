import Foundation
import Observation

enum IslandTab: String, CaseIterable, Identifiable {
    case music = "Music"
    case focus = "Focus"
    case power = "Power"

    var id: Self { self }
    var symbol: String {
        switch self {
        case .music: "waveform"
        case .focus: "timer"
        case .power: "bolt.fill"
        }
    }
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

/// Dates are the source of truth: timers remain correct after sleep or a delayed tick.
struct Countdown {
    var duration: TimeInterval = 25 * 60
    private(set) var remaining: TimeInterval = 25 * 60
    private(set) var deadline: Date?

    var isRunning: Bool { deadline != nil }
    var progress: Double { duration > 0 ? 1 - remaining / duration : 0 }

    mutating func toggle(at date: Date) {
        if deadline != nil {
            update(at: date)
            deadline = nil
        } else {
            if remaining <= 0 { remaining = duration }
            deadline = date.addingTimeInterval(remaining)
        }
    }

    @discardableResult
    mutating func update(at date: Date) -> Bool {
        guard let deadline else { return false }
        remaining = max(0, deadline.timeIntervalSince(date))
        if remaining == 0 {
            self.deadline = nil
            return true
        }
        return false
    }

    mutating func reset(minutes: Int? = nil) {
        if let minutes { duration = TimeInterval(max(1, minutes) * 60) }
        remaining = duration
        deadline = nil
    }
}

@MainActor @Observable
final class IslandModel {
    var selectedTab: IslandTab = .music
    var isExpanded = false
    var isPinned = false
    var isPlaying = true
    var trackIndex = 0
    var playback: TimeInterval = 68
    var volume = 0.65
    var battery = 82.0
    var isCharging = true
    var countdown = Countdown()
    var statusMessage: String?
    var reduceMotion = false

    @ObservationIgnored var onPresentationChange: (() -> Void)?
    @ObservationIgnored private var closeTask: Task<Void, Never>?
    @ObservationIgnored private var messageTask: Task<Void, Never>?
    @ObservationIgnored private var clockTask: Task<Void, Never>?
    @ObservationIgnored private var lastTick = Date()

    var track: DemoTrack { DemoTrack.playlist[trackIndex] }
    var focusTime: String { Self.timeString(countdown.remaining, roundUp: true) }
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
                if self.countdown.update(at: now) {
                    self.showMessage("Focus session complete. Take a breath.")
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
        guard !isPinned else { return }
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

    func toggleCharging() {
        isCharging.toggle()
        showMessage(isCharging ? "Power connected · \(Int(battery))%" : "Running on battery · \(Int(battery))%")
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

    static func timeString(_ seconds: TimeInterval, roundUp: Bool = false) -> String {
        let value = max(0, Int(roundUp ? ceil(seconds) : floor(seconds)))
        return String(format: "%d:%02d", value / 60, value % 60)
    }
}
