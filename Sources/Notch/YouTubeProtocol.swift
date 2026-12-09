import Foundation

// Shared by the app and Chrome's native host. Only a bounded Skip Ad protocol.
enum YouTubeProtocol {
    static let hostName = "com.tigerkhuat.notch.youtube"
    static let maxBytes = 65_536
    static var directory: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Notch/YouTubeBridge")
    }
    static func prepareDirectory() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                               attributes: [.posixPermissions: 0o700])
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
    }
    static func write<T: Encodable>(_ value: T, to url: URL) throws {
        let data = try JSONEncoder().encode(value)
        guard data.count <= maxBytes else { throw CocoaError(.fileWriteOutOfSpace) }
        try data.write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
    static func read<T: Decodable>(_ type: T.Type, from url: URL) -> T? {
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
              size <= maxBytes, let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
    static func videoIDIsValid(_ value: String) -> Bool {
        value.count == 11 && value.utf8.allSatisfy {
            (65...90).contains($0) || (97...122).contains($0) || (48...57).contains($0) || $0 == 45 || $0 == 95
        }
    }
}

struct YouTubeTab: Codable, Equatable, Sendable {
    let tabID: Int
    let videoID: String
    let documentID: UUID
    let title: String
    let audible: Bool
    let playing: Bool
    let skippable: Bool
    var isValid: Bool { tabID >= 0 && YouTubeProtocol.videoIDIsValid(videoID) && title.utf8.count <= 2048 }
}

struct YouTubeMessage: Codable, Sendable {
    let kind: String
    let tabs: [YouTubeTab]?
    let otherAudibleCount: Int?
    let requestID: UUID?
    let success: Bool?
    var reason: String? = nil
    var isValid: Bool {
        if kind == "state", let tabs, let otherAudibleCount {
            return tabs.count <= 32 && Set(tabs.map(\.tabID)).count == tabs.count && tabs.allSatisfy(\.isValid)
                && (0...1000).contains(otherAudibleCount)
        }
        return kind == "result" && requestID != nil && success != nil && (reason?.utf8.count ?? 0) <= 80
    }
}

struct YouTubeSession: Codable, Sendable {
    let clientID: UUID
    var updatedAt: Date
    var state: YouTubeMessage?
    var result: YouTubeMessage?
    var stateAt: Date
    func isFresh(at now: Date) -> Bool {
        (0...4).contains(now.timeIntervalSince(updatedAt)) && (0...4).contains(now.timeIntervalSince(stateAt))
    }
}

struct YouTubeSkipCommand: Codable, Equatable, Sendable {
    let kind: String
    let requestID: UUID
    let tabID: Int
    let videoID: String
    let documentID: UUID
    let expiresAt: Double
    var isValid: Bool { kind == "skip" && tabID >= 0 && YouTubeProtocol.videoIDIsValid(videoID) }
}

struct YouTubeCandidate: Equatable, Sendable {
    let clientID: UUID
    let tab: YouTubeTab

    static func select(sessions: [YouTubeSession], source: String?, title: String?, now: Date) -> Self? {
        guard source == "com.google.Chrome" else { return nil }
        let fresh = sessions.filter { $0.isFresh(at: now) && $0.state?.isValid == true }
        let candidates = fresh.flatMap { session in
            (session.state?.tabs ?? []).filter { $0.skippable && $0.playing }.map { Self(clientID: session.clientID, tab: $0) }
        }
        func normalized(_ value: String) -> String {
            value.replacingOccurrences(of: " - YouTube", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let matches = candidates.filter { !normalized($0.tab.title).isEmpty && normalized($0.tab.title) == normalized(title ?? "") }
        if matches.count == 1 { return matches[0] }
        if !matches.isEmpty { return nil }
        // Ad titles can replace Media Session metadata. Fall back only with a single audible tab across all profiles.
        let allTabs: [YouTubeTab] = fresh.flatMap { $0.state?.tabs ?? [] }
        let otherAudible: Int = fresh.reduce(0) { $0 + ($1.state?.otherAudibleCount ?? 0) }
        let audible = allTabs.filter { $0.audible }.count + otherAudible
        let playing = candidates.filter { $0.tab.audible }
        return audible == 1 && playing.count == 1 ? playing[0] : nil
    }
}

struct NativeMessageFrames {
    private var buffer = Data()
    mutating func append(_ bytes: Data) throws -> [Data] {
        buffer.append(bytes)
        var frames: [Data] = []
        while buffer.count >= 4 {
            let count = buffer.prefix(4).enumerated().reduce(0) { $0 | (Int($1.element) << (8 * $1.offset)) }
            guard count > 0 && count <= YouTubeProtocol.maxBytes else { throw CocoaError(.fileReadCorruptFile) }
            guard buffer.count >= count + 4 else { break }
            frames.append(Data(buffer.dropFirst(4).prefix(count)))
            buffer = Data(buffer.dropFirst(count + 4))
        }
        return frames
    }
    static func encode(_ data: Data) -> Data {
        var count = UInt32(data.count).littleEndian
        var frame = withUnsafeBytes(of: &count) { Data($0) }
        frame.append(data)
        return frame
    }
}
