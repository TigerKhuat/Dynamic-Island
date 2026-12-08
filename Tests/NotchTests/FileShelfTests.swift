import AppKit
import Testing
@testable import Notch

@MainActor
struct FileShelfTests {
    @Test func duplicatesAndRemovalDoNotChangeOriginalFile() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("NotchShelf-\(UUID())", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("Bản nháp.txt")
        let contents = Data("keep this file".utf8)
        try contents.write(to: file)
        let model = IslandModel()
        defer { model.stop() }
        model.addFiles([file, file])
        #expect(model.files.count == 1)
        #expect(model.selectedTab == .files)
        #expect(model.isExpanded && model.isPinned)
        model.removeFile(try #require(model.files.first))
        #expect(model.files.isEmpty)
        #expect(try Data(contentsOf: file) == contents)
        model.addFiles([file])
        model.clearFiles()
        #expect(model.files.isEmpty)
        #expect(FileManager.default.fileExists(atPath: file.path))
    }

    @Test func missingFilesAreNotAdded() {
        let model = IslandModel()
        defer { model.stop() }
        model.addFiles([URL(fileURLWithPath: "/tmp/Notch-missing-\(UUID()).txt")])
        #expect(model.files.isEmpty)
        #expect(model.statusMessage != nil)
    }

    @Test func fileURLDragProviderRoundTripsThroughShelf() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("Notch drop \(UUID()).txt")
        try Data("drag fixture".utf8).write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        let model = IslandModel()
        defer { model.stop() }
        let accepted = model.receiveFiles([NSItemProvider(object: file as NSURL)])
        #expect(accepted)
        for _ in 0..<100 {
            if !model.files.isEmpty { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(model.files.first?.url == file.resolvingSymlinksInPath())
    }
}
