import Foundation

enum MediaAction: Int, Sendable {
    case play = 0, pause = 1, toggle = 2, next = 4, previous = 5
}

struct MediaCommand: Decodable, Equatable, Sendable {
    let id: Int
    let enabled: Bool?
    let options: Options?

    struct Options: Decodable, Equatable, Sendable {
        let canScrub: Bool?
        enum CodingKeys: String, CodingKey {
            case canScrub = "kMRMediaRemoteCommandInfoCanBeControlledByScrubbingKey"
        }
    }
}

struct NowPlayingSnapshot: Decodable, Equatable, Sendable {
    let title: String?
    let artist: String?
    let album: String?
    let bundleIdentifier: String?
    let parentApplicationBundleIdentifier: String?
    let playing: Bool?
    let durationMicros: Double?
    let elapsedTimeMicros: Double?
    let timestampEpochMicros: Double?
    let playbackRate: Double?
    let artworkData: Data?
    let supportedCommands: [MediaCommand]?

    var hasMedia: Bool { !(title?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) }
    var sourceBundleID: String? { parentApplicationBundleIdentifier ?? bundleIdentifier }
    var duration: TimeInterval {
        guard let durationMicros, durationMicros.isFinite, durationMicros > 0 else { return 0 }
        return durationMicros / 1_000_000
    }
    var playbackIdentity: [String?] { [sourceBundleID, title, artist, album] }

    func supports(_ action: MediaAction) -> Bool {
        guard hasMedia else { return false }
        guard let supportedCommands else { return true }
        return supportedCommands.contains { $0.id == action.rawValue && $0.enabled == true }
    }

    var playPauseAction: MediaAction? {
        if supports(.toggle) { return .toggle }
        let direct: MediaAction = playing == true ? .pause : .play
        return supports(direct) ? direct : nil
    }

    var canSeek: Bool {
        guard hasMedia, duration > 0 else { return false }
        guard let supportedCommands else { return true }
        // 24 is MediaRemote's SeekToPlaybackPosition command.
        guard let command = supportedCommands.first(where: { $0.id == 24 }) else { return false }
        // The UI sends one absolute seek on release. A player can disable continuous
        // scrubbing while still advertising a working SeekToPlaybackPosition command.
        return command.enabled == true
    }

    func elapsed(at now: Date, receivedAt: Date) -> TimeInterval {
        let base = max(0, (elapsedTimeMicros ?? 0) / 1_000_000)
        let timestamp = timestampEpochMicros.map { Date(timeIntervalSince1970: $0 / 1_000_000) } ?? receivedAt
        let advance = playing == true ? max(0, now.timeIntervalSince(timestamp)) * max(0, playbackRate ?? 1) : 0
        let position = base + advance
        return duration > 0 ? min(duration, position) : position
    }
}

struct NowPlayingEvent: Decodable, Sendable {
    let type: String
    let diff: Bool
    let payload: NowPlayingSnapshot

    static func decode(_ data: Data) throws -> NowPlayingSnapshot {
        let event = try JSONDecoder().decode(Self.self, from: data)
        guard event.type == "data", !event.diff else { throw MediaStreamError.unexpectedEvent }
        return event.payload
    }
}

enum MediaStreamError: Error { case unexpectedEvent }
