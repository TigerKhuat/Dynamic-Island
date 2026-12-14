import Foundation
import Testing
@testable import Notch

struct NowPlayingTests {
    private func snapshot(_ fields: [String: Any]) throws -> NowPlayingSnapshot {
        let envelope: [String: Any] = ["type": "data", "diff": false, "payload": fields]
        return try NowPlayingEvent.decode(JSONSerialization.data(withJSONObject: envelope))
    }

    @Test func browserMetadataAndArtworkAreDecoded() throws {
        let bytes = Data([1, 2, 3, 4])
        let state = try snapshot([
            "title": "Nhạc buổi tối", "artist": "YouTube channel", "playing": true,
            "bundleIdentifier": "com.apple.WebKit.GPU",
            "parentApplicationBundleIdentifier": "com.apple.Safari",
            "artworkData": bytes.base64EncodedString(), "durationMicros": 180_000_000
        ])
        #expect(state.hasMedia)
        #expect(state.title == "Nhạc buổi tối")
        #expect(state.sourceBundleID == "com.apple.Safari")
        #expect(state.artworkData == bytes)
        #expect(state.duration == 180)
    }

    @Test func emptyPlayerAndNewTrackClearOldArtwork() throws {
        let old = try snapshot(["title": "First", "artworkData": "AQID"])
        let next = try snapshot(["title": "Second"])
        let empty = try snapshot([:])
        #expect(old.artworkData != nil)
        #expect(next.artworkData == nil)
        #expect(!empty.hasMedia)
        #expect(!empty.supports(.toggle))
    }

    @Test func playbackPositionUsesTimestampAndRateAndClampsAfterSleep() throws {
        let received = Date(timeIntervalSince1970: 1_000)
        let playing = try snapshot([
            "title": "Track", "playing": true, "durationMicros": 120_000_000,
            "elapsedTimeMicros": 30_000_000, "timestampEpochMicros": 1_000_000_000,
            "playbackRate": 2
        ])
        #expect(playing.elapsed(at: received.addingTimeInterval(5), receivedAt: received) == 40)
        #expect(playing.elapsed(at: received.addingTimeInterval(600), receivedAt: received) == 120)
        let paused = try snapshot(["title": "Track", "playing": false, "elapsedTimeMicros": 30_000_000])
        #expect(paused.elapsed(at: received.addingTimeInterval(600), receivedAt: received) == 30)
    }

    @Test func controlsFollowPlayerCapabilities() throws {
        let playing = try snapshot([
            "title": "Video", "playing": true,
            "supportedCommands": [["id": 1, "enabled": true], ["id": 4, "enabled": false]]
        ])
        #expect(playing.playPauseAction == .pause)
        #expect(!playing.supports(.next))
        #expect(!playing.supports(.previous))
        let toggle = try snapshot(["title": "Track", "supportedCommands": [["id": 2, "enabled": true]]])
        #expect(toggle.playPauseAction == .toggle)
    }

    @Test func diffPayloadIsRejectedRatherThanShowingStaleMetadata() {
        let data = Data(#"{"type":"data","diff":true,"payload":{"title":"Partial"}}"#.utf8)
        #expect(throws: MediaStreamError.self) { try NowPlayingEvent.decode(data) }
    }

    @Test func absoluteSeekWorksWhenContinuousScrubbingIsDisabled() throws {
        let state = try snapshot([
            "title": "Video", "durationMicros": 120_000_000,
            "supportedCommands": [["id": 24, "enabled": true, "options": ["kMRMediaRemoteCommandInfoCanBeControlledByScrubbingKey": false]]]
        ])
        #expect(state.canSeek)
        let disabled = try snapshot(["title": "Video", "durationMicros": 120_000_000,
                                     "supportedCommands": [["id": 24, "enabled": false]]])
        #expect(!disabled.canSeek)
        let unsupported = try snapshot(["title": "Video", "durationMicros": 120_000_000,
                                        "supportedCommands": [["id": 2, "enabled": true]]])
        #expect(!unsupported.canSeek)
        let live = try snapshot(["title": "Live", "durationMicros": 0])
        #expect(!live.canSeek)
    }
}
