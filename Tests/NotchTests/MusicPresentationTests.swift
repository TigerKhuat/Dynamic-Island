import AppKit
import ImageIO
import Testing
@testable import Notch

struct ArtworkPaletteTests {
    private func image(_ pixels: [UInt8], width: Int, height: Int) throws -> CGImage {
        let provider = try #require(CGDataProvider(data: Data(pixels) as CFData))
        return try #require(CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                                   bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                   bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                                   provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent))
    }

    @Test func dominantHueSurvivesWhiteBordersAndRemainsReadableOnBlack() throws {
        // 50% red, 25% blue, 25% white border: choose red, rather than averaging to purple/gray.
        let cover = try image([220, 20, 30, 255, 220, 20, 30, 255, 10, 20, 230, 255, 255, 255, 255, 255], width: 4, height: 1)
        let tint = ArtworkPalette.tint(from: cover)
        #expect(tint.red > tint.green + 0.25)
        #expect(tint.red > tint.blue + 0.25)
        #expect(tint.luminance >= 0.2399)
        #expect(ArtworkPalette.tint(from: cover) == tint)
    }

    @Test func darkBlueIsBrightenedWithoutTurningIntoBrandGreen() throws {
        let tint = ArtworkPalette.tint(from: try image([4, 10, 100, 255], width: 1, height: 1))
        #expect(tint.blue > tint.red)
        #expect(tint.blue > tint.green)
        #expect(tint.luminance >= 0.2399)
    }

    @Test func transparentAndMonochromeCoversHaveNeutralReadableFallbacks() throws {
        let transparent = ArtworkPalette.tint(from: try image([0, 0, 0, 0], width: 1, height: 1))
        #expect(transparent == .fallback)
        let black = ArtworkPalette.tint(from: try image([0, 0, 0, 255], width: 1, height: 1))
        #expect(black == .fallback)
        let gray = ArtworkPalette.tint(from: try image([80, 80, 80, 255], width: 1, height: 1))
        #expect(abs(gray.red - gray.green) < 0.01)
        #expect(abs(gray.green - gray.blue) < 0.01)
        #expect(gray.luminance >= 0.2399)
    }
}

@MainActor
struct PlaybackInteractionTests {
    private func snapshot(title: String = "Track", elapsed: Double = 12, duration: Double = 180,
                          artwork: Data? = nil, seekEnabled: Bool = true) throws -> NowPlayingSnapshot {
        var values: [String: Any] = ["title": title, "artist": "Artist", "bundleIdentifier": "com.google.Chrome", "playing": false,
                                      "elapsedTimeMicros": elapsed * 1_000_000, "durationMicros": duration * 1_000_000,
                                      "supportedCommands": [["id": 24, "enabled": seekEnabled,
                                                             "options": ["kMRMediaRemoteCommandInfoCanBeControlledByScrubbingKey": false]]]]
        if let artwork { values["artworkData"] = artwork.base64EncodedString() }
        return try JSONDecoder().decode(NowPlayingSnapshot.self, from: JSONSerialization.data(withJSONObject: values))
    }

    @Test func dragPreviewsLocallyAndCommitsExactlyOnceOnRelease() throws {
        let model = IslandModel()
        defer { model.stop() }
        model.updateNowPlaying(try snapshot())
        var requests: [Double] = []
        model.onSeek = { requests.append($0) }
        #expect(model.beginSeeking())
        model.previewSeeking(to: 65)
        model.updateNowPlaying(try snapshot(elapsed: 13))
        #expect(model.playback == 65)
        #expect(requests.isEmpty)
        model.finishSeeking()
        model.finishSeeking()
        #expect(requests == [65])
        #expect(!model.isScrubbing)
    }

    @Test func aChangedTrackCancelsTheOldDragRatherThanSeekingTheNewTrack() throws {
        let model = IslandModel()
        defer { model.stop() }
        model.updateNowPlaying(try snapshot())
        var requests: [Double] = []
        model.onSeek = { requests.append($0) }
        #expect(model.beginSeeking())
        model.previewSeeking(to: 120)
        model.updateNowPlaying(try snapshot(title: "Next track", elapsed: 3))
        model.previewSeeking(to: 140)
        model.finishSeeking()
        #expect(model.playback == 3)
        #expect(requests.isEmpty)
    }

    @Test func seekBoundsDisabledPlayersAndPendingCommandsAreRespected() throws {
        #expect(PlaybackPosition.clamp(-1, duration: 100) == 0)
        #expect(PlaybackPosition.clamp(200, duration: 100) == 100)
        #expect(PlaybackPosition.clamp(.nan, duration: 100) == 0)
        #expect(PlaybackPosition.clamp(20, duration: .infinity) == 0)
        let model = IslandModel()
        defer { model.stop() }
        model.updateNowPlaying(try snapshot(seekEnabled: false))
        #expect(!model.beginSeeking())
        model.updateNowPlaying(try snapshot(duration: 0))
        #expect(!model.beginSeeking())
        model.updateNowPlaying(try snapshot())
        model.isCommandPending = true
        #expect(!model.beginSeeking())
        model.isCommandPending = false
        #expect(model.beginSeeking())
        model.previewSeeking(to: 999)
        #expect(model.playback == 180)
        model.finishSeeking()
    }

    @Test func artworkChangesUpdateThePaletteAndMissingArtworkClearsIt() async throws {
        let pixels = Data(Array(repeating: [UInt8(230), 31, 77, 255], count: 4).flatMap { $0 })
        let provider = try #require(CGDataProvider(data: pixels as CFData))
        let image = try #require(CGImage(width: 2, height: 2, bitsPerComponent: 8, bitsPerPixel: 32,
                                        bytesPerRow: 8, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                        bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                                        provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent))
        let encoded = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(encoded, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        #expect(CGImageDestinationFinalize(destination))
        let data = encoded as Data
        let model = IslandModel()
        defer { model.stop() }
        model.updateNowPlaying(try snapshot(artwork: data))
        for _ in 0..<100 where model.artwork == nil { try await Task.sleep(for: .milliseconds(10)) }
        #expect(model.artwork != nil)
        #expect(model.musicTint.red > model.musicTint.green)
        model.updateNowPlaying(try snapshot(title: "No cover"))
        #expect(model.artwork == nil)
        #expect(model.musicTint == .fallback)
    }

    @Test func slowCoverDecodingDoesNotDelayMetadataOrOverwriteANewerTrack() async throws {
        let gate = ArtworkDecodeGate()
        let model = IslandModel(artworkDecoder: { data in
            gate.decode(data)
        })
        defer { gate.release.signal(); model.stop() }
        model.updateNowPlaying(try snapshot(title: "Old cover", artwork: Data([1])))
        for _ in 0..<100 where !gate.hasStarted { try await Task.sleep(for: .milliseconds(10)) }
        #expect(gate.hasStarted)
        #expect(model.trackTitle == "Old cover")
        model.updateNowPlaying(try snapshot(title: "New track", elapsed: 7))
        #expect(model.trackTitle == "New track")
        #expect(model.playback == 7)
        #expect(model.artwork == nil)
        gate.release.signal()
        for _ in 0..<100 where !gate.hasFinished { try await Task.sleep(for: .milliseconds(10)) }
        try await Task.sleep(for: .milliseconds(30))
        #expect(model.artwork == nil)
        #expect(model.musicTint == .fallback)
    }
}

private final class ArtworkDecodeGate: @unchecked Sendable {
    let release = DispatchSemaphore(value: 0)
    private let lock = NSLock()
    private var started = false
    private var finished = false
    var hasStarted: Bool { lock.withLock { started } }
    var hasFinished: Bool { lock.withLock { finished } }

    func decode(_ data: Data) -> DecodedArtwork? {
        lock.withLock { started = true }
        release.wait()
        defer { lock.withLock { finished = true } }
        let pixels = Data([230, 30, 60, 255])
        guard let provider = CGDataProvider(data: pixels as CFData),
              let image = CGImage(width: 1, height: 1, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                                  provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent) else { return nil }
        return DecodedArtwork(image: image, tint: ArtworkTint(red: 1, green: 0, blue: 0))
    }
}
