import AppKit
import Testing
@testable import Notch

struct MediaEventFramerTests {
    @Test func fragmentedUTF8AndMultipleEventsRemainIntact() {
        var framer = MediaEventFramer()
        let first = Data("{\"title\":\"Nhạc\"}".utf8)
        #expect(framer.append(first.prefix(13)).isEmpty)
        var tail = Data(first.dropFirst(13))
        tail.append(contentsOf: "\n{\"title\":\"Next\"}\npartial".utf8)
        #expect(framer.append(tail) == [first, Data("{\"title\":\"Next\"}".utf8)])
        #expect(framer.append(Data(" end\n".utf8)) == [Data("partial end".utf8)])
    }

    @Test func oversizedEventsAreDroppedAndTheNextEventIsRecovered() {
        var framer = MediaEventFramer(limit: 8)
        #expect(framer.append(Data("12345678".utf8)).isEmpty)
        #expect(framer.append(Data("9ignored\nok\n12345678\n".utf8)) == [Data("ok".utf8), Data("12345678".utf8)])
        #expect(framer.append(Data("\n\nvalid\n".utf8)) == [Data("valid".utf8)])
    }

    @Test func aPipeDeliversAShortEventWithoutWaitingForAFullReadBuffer() throws {
        let pipe = Pipe()
        try pipe.fileHandleForWriting.write(contentsOf: Data("event\n".utf8))
        // Keep the writer open: metadata must arrive immediately rather than
        // waiting for 64 KB or for the player's long-lived stream to end.
        let read = try MediaPipeReader.readChunk(from: pipe.fileHandleForReading)
        let data = try #require(read)
        var framer = MediaEventFramer()
        #expect(framer.append(data) == [Data("event".utf8)])
        try pipe.fileHandleForWriting.close()
        try pipe.fileHandleForReading.close()
    }
}

@MainActor
struct MusicCommandLatencyTests {
    @Test func nativeDispatchUnlocksControlsWithoutWaitingForNewMetadata() async throws {
        let sender = RecordingMediaSender(succeeds: true)
        let service = NowPlayingService(commandSender: sender)
        var pending = false
        var errors: [String] = []
        service.onCommandPending = { pending = $0 }
        service.onError = { errors.append($0) }
        service.start()
        defer { service.stop() }
        service.send(.next)
        #expect(pending)
        for _ in 0..<100 where pending { try await Task.sleep(for: .milliseconds(5)) }
        #expect(!pending)
        service.send(.previous)
        for _ in 0..<100 where pending { try await Task.sleep(for: .milliseconds(5)) }
        #expect(!pending)
        #expect(sender.actions == [.next, .previous])
        #expect(errors.isEmpty)
    }

    @Test func aRejectedCommandIsReportedOnceWithoutSendingAnExtraSkip() async throws {
        let sender = RecordingMediaSender(succeeds: false)
        let service = NowPlayingService(commandSender: sender)
        var errors: [String] = []
        service.onError = { errors.append($0) }
        service.start()
        defer { service.stop() }
        service.send(.next)
        for _ in 0..<100 where errors.isEmpty { try await Task.sleep(for: .milliseconds(5)) }
        #expect(sender.actions == [.next])
        #expect(errors.count == 1)
    }

    @Test func trackButtonsAcceptTheFirstClickAndRespectUnavailableActions() {
        _ = NSApplication.shared
        let button = FirstClickTrackButton(frame: .zero)
        #expect(button.acceptsFirstMouse(for: nil))
        #expect(!button.needsPanelToBecomeKey)
        var requests = 0
        let view = TrackSkipButton(isNext: true, isEnabled: true) { requests += 1 }
        let coordinator = view.makeCoordinator()
        button.target = coordinator
        button.action = #selector(TrackSkipButton.Coordinator.pressed(_:))
        button.performClick(nil)
        #expect(requests == 1)
        coordinator.parent = TrackSkipButton(isNext: true, isEnabled: false) { requests += 1 }
        button.performClick(nil)
        #expect(requests == 1)
    }
}

private final class RecordingMediaSender: MediaCommandSending, @unchecked Sendable {
    private let lock = NSLock()
    private var recorded: [MediaAction] = []
    let succeeds: Bool
    init(succeeds: Bool) { self.succeeds = succeeds }
    var actions: [MediaAction] { lock.withLock { recorded } }
    func send(_ action: MediaAction) -> Bool {
        lock.withLock { recorded.append(action) }
        return succeeds
    }
}
