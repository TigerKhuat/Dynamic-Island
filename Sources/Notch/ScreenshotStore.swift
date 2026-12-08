import Foundation

struct CapturedScreenshot: Codable, Equatable, Identifiable {
    let id: UUID
    let name: String
    let createdAt: Date
    let deadline: Date
    var used = false
    var showInShelf = true
}

/// Owns screenshot files, unlike ordinary shelf entries which are only references.
final class ScreenshotStore {
    let root: URL
    let desktop: URL
    let incoming: URL
    let staging: URL
    private(set) var captures: [CapturedScreenshot]
    private let manager: FileManager
    private let journal: URL

    static let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "heic", "heif", "tif", "tiff", "gif", "bmp", "pdf"]

    init(root: URL, desktop: URL, manager: FileManager = .default) throws {
        self.root = root
        self.desktop = desktop
        self.manager = manager
        incoming = root.appendingPathComponent("Incoming", isDirectory: true)
        staging = root.appendingPathComponent("Shelf", isDirectory: true)
        journal = root.appendingPathComponent("captures.json")
        try manager.createDirectory(at: incoming, withIntermediateDirectories: true)
        try manager.createDirectory(at: staging, withIntermediateDirectories: true)
        if manager.fileExists(atPath: journal.path) {
            captures = try JSONDecoder().decode([CapturedScreenshot].self, from: Data(contentsOf: journal))
            guard captures.allSatisfy({ !$0.name.isEmpty && $0.name == URL(fileURLWithPath: $0.name).lastPathComponent && !$0.name.hasPrefix(".") }) else {
                throw CocoaError(.fileReadCorruptFile)
            }
        } else {
            captures = []
        }
        captures.removeAll { !manager.fileExists(atPath: url(for: $0).path) }
        // A crash between the file move and journal write must not strand an image.
        for folder in try manager.contentsOfDirectory(at: staging, includingPropertiesForKeys: nil, options: .skipsHiddenFiles) {
            guard let id = UUID(uuidString: folder.lastPathComponent), !captures.contains(where: { $0.id == id }) else { continue }
            for file in (try? manager.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.creationDateKey], options: .skipsHiddenFiles)) ?? [] {
                guard Self.imageExtensions.contains(file.pathExtension.lowercased()) else { continue }
                let date = (try? file.resourceValues(forKeys: [.creationDateKey]))?.creationDate ?? Date()
                captures.append(CapturedScreenshot(id: id, name: file.lastPathComponent, createdAt: date, deadline: date.addingTimeInterval(10)))
                break
            }
        }
        try save()
    }

    func url(for capture: CapturedScreenshot) -> URL {
        staging.appendingPathComponent(capture.id.uuidString, isDirectory: true).appendingPathComponent(capture.name)
    }

    @discardableResult
    func ingest(_ source: URL, at now: Date) throws -> CapturedScreenshot {
        let capture = CapturedScreenshot(id: UUID(), name: source.lastPathComponent, createdAt: now, deadline: now.addingTimeInterval(10))
        let destination = url(for: capture)
        try manager.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        try manager.moveItem(at: source, to: destination)
        captures.append(capture)
        // If journaling fails, orphan recovery still finds the staged original.
        // Intake must remain visible and timed while the file is safe in memory.
        try? save()
        return capture
    }

    @discardableResult
    func markUsed(_ id: UUID) throws -> CapturedScreenshot? {
        guard let index = captures.firstIndex(where: { $0.id == id }) else { return nil }
        captures[index].used = true
        // Cancel the timeout in memory even if a full disk prevents journaling.
        try save()
        return captures[index]
    }

    func removeShelfReference(_ id: UUID) throws {
        guard let index = captures.firstIndex(where: { $0.id == id }) else { return }
        captures[index].showInShelf = false
        try save()
    }

    func due(at now: Date, holding: Set<UUID> = []) -> [CapturedScreenshot] {
        captures.filter { !$0.used && !holding.contains($0.id) && $0.deadline <= now }
    }

    /// Never overwrites a Desktop file. Failed moves leave the screenshot staged.
    @discardableResult
    func deliver(_ capture: CapturedScreenshot) throws -> URL {
        let destination = try moveWithoutOverwriting(url(for: capture), to: desktop)
        captures.removeAll { $0.id == capture.id }
        // A stale on-disk record is pruned on relaunch because its source moved.
        // Do not report delivery failure after the file reached Desktop safely.
        try? save()
        let folder = url(for: capture).deletingLastPathComponent()
        if (try? manager.contentsOfDirectory(atPath: folder.path).isEmpty) == true {
            try? manager.removeItem(at: folder)
        }
        return destination
    }

    @discardableResult
    func moveWithoutOverwriting(_ source: URL, to folder: URL) throws -> URL {
        let base = source.deletingPathExtension().lastPathComponent
        let ext = source.pathExtension
        for index in 0..<10_000 {
            let suffix = index == 0 ? "" : " (\(index + 1))"
            let name = base + suffix + (ext.isEmpty ? "" : ".\(ext)")
            let destination = folder.appendingPathComponent(name)
            if manager.fileExists(atPath: destination.path) { continue }
            do {
                try manager.moveItem(at: source, to: destination)
                return destination
            } catch let error as CocoaError where error.code == .fileWriteFileExists {
                continue
            }
        }
        throw CocoaError(.fileWriteFileExists)
    }

    private func save() throws {
        try JSONEncoder().encode(captures).write(to: journal, options: .atomic)
    }
}
