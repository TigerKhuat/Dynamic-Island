import Foundation
import Testing
@testable import Notch

struct ScreenshotTests {
    private func fixture() throws -> (URL, ScreenshotStore) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("NotchCaptureTests-\(UUID())", isDirectory: true)
        let desktop = root.appendingPathComponent("Desktop", isDirectory: true)
        try FileManager.default.createDirectory(at: desktop, withIntermediateDirectories: true)
        return (root, try ScreenshotStore(root: root.appendingPathComponent("Managed"), desktop: desktop))
    }

    private func shot(_ name: String, store: ScreenshotStore) throws -> URL {
        let url = store.incoming.appendingPathComponent(name)
        try Data("screenshot fixture".utf8).write(to: url)
        return url
    }

    @Test func unusedImageReachesDesktopAfterTenSecondsOnly() throws {
        let (root, store) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let now = Date(timeIntervalSince1970: 1_000)
        let capture = try store.ingest(shot("Screenshot.png", store: store), at: now)
        #expect(store.due(at: now.addingTimeInterval(9.999)).isEmpty)
        #expect(try FileManager.default.contentsOfDirectory(atPath: store.desktop.path).isEmpty)
        #expect(store.due(at: now.addingTimeInterval(10)).map(\.id) == [capture.id])
        let destination = try store.deliver(capture)
        #expect(FileManager.default.fileExists(atPath: destination.path))
        #expect(!FileManager.default.fileExists(atPath: store.url(for: capture).path))
        #expect(store.captures.isEmpty)
    }

    @Test func usedImageStaysInManagedShelfAcrossRelaunch() throws {
        let (root, store) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let capture = try store.ingest(shot("Kept.png", store: store), at: Date(timeIntervalSince1970: 1_000))
        try store.markUsed(capture.id)
        let restored = try ScreenshotStore(root: store.root, desktop: store.desktop)
        #expect(restored.due(at: .distantFuture).isEmpty)
        #expect(restored.captures.first?.used == true)
        #expect(FileManager.default.fileExists(atPath: restored.url(for: capture).path))
    }

    @Test func activeDragHoldsTimeoutButCancelledDragDoesNotCountAsUse() throws {
        let (root, store) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let capture = try store.ingest(shot("Drag.png", store: store), at: Date(timeIntervalSince1970: 1_000))
        #expect(store.due(at: .distantFuture, holding: [capture.id]).isEmpty)
        #expect(store.due(at: .distantFuture).map(\.id) == [capture.id])
        #expect(store.captures.first?.used == false)
    }

    @Test func eachImageHasItsOwnDeadlineAndExistingDesktopFileIsPreserved() throws {
        let (root, store) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let now = Date(timeIntervalSince1970: 1_000)
        let first = try store.ingest(shot("Same.png", store: store), at: now)
        let second = try store.ingest(shot("Second.png", store: store), at: now.addingTimeInterval(5))
        let existing = store.desktop.appendingPathComponent("Same.png")
        try Data("original".utf8).write(to: existing)
        #expect(store.due(at: now.addingTimeInterval(10)).map(\.id) == [first.id])
        let delivered = try store.deliver(first)
        #expect(delivered.lastPathComponent == "Same (2).png")
        #expect(try String(contentsOf: existing, encoding: .utf8) == "original")
        #expect(store.due(at: now.addingTimeInterval(15)).map(\.id) == [second.id])
    }

    @Test func removingShelfReferenceNeverDeletesScreenshotOrCancelsUnusedDelivery() throws {
        let (root, store) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let capture = try store.ingest(shot("Removed.png", store: store), at: Date())
        try store.removeShelfReference(capture.id)
        #expect(store.captures.first?.showInShelf == false)
        #expect(FileManager.default.fileExists(atPath: store.url(for: capture).path))
        #expect(store.due(at: .distantFuture).map(\.id) == [capture.id])
    }

    @Test func failedDesktopWriteKeepsOriginalStaged() throws {
        let (root, store) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let capture = try store.ingest(shot("Safe.png", store: store), at: Date())
        try FileManager.default.removeItem(at: store.desktop)
        #expect(throws: (any Error).self) { try store.deliver(capture) }
        #expect(FileManager.default.fileExists(atPath: store.url(for: capture).path))
        #expect(store.captures.map(\.id) == [capture.id])
    }

    @Test func crashOrphanIsRecoveredFromOwnedFolder() throws {
        let (root, store) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let id = UUID()
        let folder = store.staging.appendingPathComponent(id.uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("recovered image".utf8).write(to: folder.appendingPathComponent("Orphan.png"))
        let restored = try ScreenshotStore(root: store.root, desktop: store.desktop)
        #expect(restored.captures.map(\.id) == [id])
        #expect(restored.due(at: .distantFuture).count == 1)
    }

    @Test func journalFailureDoesNotHideAnIncomingImage() throws {
        let (root, store) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let journal = store.root.appendingPathComponent("captures.json")
        try FileManager.default.removeItem(at: journal)
        try FileManager.default.createDirectory(at: journal, withIntermediateDirectories: true)
        let capture = try store.ingest(shot("Visible.png", store: store), at: Date())
        #expect(store.captures.map(\.id) == [capture.id])
        #expect(FileManager.default.fileExists(atPath: store.url(for: capture).path))
    }

    @Test func journalFailureAfterMoveIsStillSuccessfulDesktopDelivery() throws {
        let (root, store) = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let capture = try store.ingest(shot("Delivered.png", store: store), at: Date())
        let journal = store.root.appendingPathComponent("captures.json")
        try FileManager.default.removeItem(at: journal)
        try FileManager.default.createDirectory(at: journal, withIntermediateDirectories: true)
        let destination = try store.deliver(capture)
        #expect(FileManager.default.fileExists(atPath: destination.path))
        #expect(store.captures.isEmpty)
    }
}

private final class MemoryScreenshotPreferences: ScreenshotPreferenceAccess {
    var value: ScreenshotPreferences
    init(_ value: ScreenshotPreferences) { self.value = value }
    func read() -> ScreenshotPreferences { value }
    func write(_ preferences: ScreenshotPreferences) throws { value = preferences }
}

struct ScreenshotRoutingTests {
    @Test func restoresOriginalSettingsAndSurvivesRestartedOwnership() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("NotchRouting-\(UUID())")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let original = ScreenshotPreferences(location: "/custom/screenshots", showThumbnail: true, target: "clipboard")
        let preferences = MemoryScreenshotPreferences(original)
        let inbox = root.appendingPathComponent("Incoming")
        let backup = root.appendingPathComponent("backup.json")
        let first = ScreenshotRouting(incoming: inbox, backup: backup, preferences: preferences)
        try first.enable()
        #expect(preferences.value.location == inbox.path)
        #expect(preferences.value.showThumbnail == false)
        let second = ScreenshotRouting(incoming: inbox, backup: backup, preferences: preferences)
        try second.enable()
        // An old crash guard cannot restore settings over a new running instance.
        try first.restore(ifLease: first.lease)
        #expect(preferences.value.location == inbox.path)
        try second.restore()
        #expect(preferences.value == original)
    }

    @Test func laterUserDestinationChoiceIsNotOverwritten() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("NotchRouting-\(UUID())")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let preferences = MemoryScreenshotPreferences(ScreenshotPreferences())
        let routing = ScreenshotRouting(incoming: root.appendingPathComponent("Incoming"), backup: root.appendingPathComponent("backup.json"), preferences: preferences)
        try routing.enable()
        preferences.value.location = "/user/changed/location"
        try routing.restore()
        #expect(preferences.value.location == "/user/changed/location")
    }
}
