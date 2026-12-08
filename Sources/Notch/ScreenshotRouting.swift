import Foundation

struct ScreenshotPreferences: Codable, Equatable {
    var location: String?
    var showThumbnail: Bool?
    var target: String?
}

protocol ScreenshotPreferenceAccess {
    func read() -> ScreenshotPreferences
    func write(_ preferences: ScreenshotPreferences) throws
}

struct SystemScreenshotPreferences: ScreenshotPreferenceAccess {
    private let domain = "com.apple.screencapture" as CFString

    func read() -> ScreenshotPreferences {
        CFPreferencesAppSynchronize(domain)
        return ScreenshotPreferences(
            location: CFPreferencesCopyAppValue("location" as CFString, domain) as? String,
            showThumbnail: CFPreferencesCopyAppValue("show-thumbnail" as CFString, domain) as? Bool,
            target: CFPreferencesCopyAppValue("target" as CFString, domain) as? String
        )
    }

    func write(_ preferences: ScreenshotPreferences) throws {
        let location: CFPropertyList? = preferences.location.map { $0 as NSString }
        let thumbnail: CFPropertyList? = preferences.showThumbnail.map { NSNumber(value: $0) }
        let target: CFPropertyList? = preferences.target.map { $0 as NSString }
        CFPreferencesSetAppValue("location" as CFString, location, domain)
        CFPreferencesSetAppValue("show-thumbnail" as CFString, thumbnail, domain)
        CFPreferencesSetAppValue("target" as CFString, target, domain)
        guard CFPreferencesAppSynchronize(domain) else { throw CocoaError(.fileWriteNoPermission) }
    }
}

/// Save the original settings before acquiring the screenshot destination.
final class ScreenshotRouting {
    struct Backup: Codable {
        let original: ScreenshotPreferences
        let lease: String
    }

    let lease = UUID().uuidString
    private let preferences: any ScreenshotPreferenceAccess
    private let backup: URL
    let incoming: URL

    init(incoming: URL, backup: URL, preferences: any ScreenshotPreferenceAccess = SystemScreenshotPreferences()) {
        self.incoming = incoming
        self.backup = backup
        self.preferences = preferences
    }

    var ownsDestination: Bool { preferences.read().location == incoming.path }

    func enable() throws {
        let current = preferences.read()
        let original: ScreenshotPreferences
        if ownsDestination, FileManager.default.fileExists(atPath: backup.path) {
            original = try JSONDecoder().decode(Backup.self, from: Data(contentsOf: backup)).original
        } else if ownsDestination {
            // If a backup was removed externally, return to macOS defaults on quit.
            original = ScreenshotPreferences()
        } else {
            original = current
        }
        try JSONEncoder().encode(Backup(original: original, lease: lease)).write(to: backup, options: .atomic)
        do {
            try preferences.write(ScreenshotPreferences(location: incoming.path, showThumbnail: false, target: "file"))
        } catch {
            try? preferences.write(current)
            throw error
        }
    }

    func restore(ifLease expectedLease: String? = nil) throws {
        guard FileManager.default.fileExists(atPath: backup.path) else { return }
        let saved = try JSONDecoder().decode(Backup.self, from: Data(contentsOf: backup))
        guard expectedLease == nil || saved.lease == expectedLease else { return }
        // A later manual destination change belongs to the user; do not undo it.
        if ownsDestination {
            try preferences.write(saved.original)
        }
        try FileManager.default.removeItem(at: backup)
    }
}
