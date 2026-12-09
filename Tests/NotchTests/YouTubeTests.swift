import Foundation
import Testing
@testable import Notch

struct YouTubeTests {
    let now = Date(timeIntervalSince1970: 10000)
    func tab(_ id: Int = 1, title: String = "Music", audible: Bool = true, skippable: Bool = true) -> YouTubeTab {
        YouTubeTab(tabID: id, videoID: "abcdefghijk", documentID: UUID(), title: title,
                   audible: audible, playing: true, skippable: skippable)
    }
    func session(_ tabs: [YouTubeTab], age: Double = 0, others: Int = 0) -> YouTubeSession {
        YouTubeSession(clientID: UUID(), updatedAt: now.addingTimeInterval(-age),
                       state: YouTubeMessage(kind: "state", tabs: tabs, otherAudibleCount: others, requestID: nil, success: nil),
                       result: nil, stateAt: now.addingTimeInterval(-age))
    }
    func select(_ sessions: [YouTubeSession], source: String = "com.google.Chrome", title: String = "Music") -> YouTubeCandidate? {
        YouTubeCandidate.select(sessions: sessions, source: source, title: title, now: now)
    }

    @Test func onlyMatchingFreshChromeTabCanBeSkipped() {
        let target = tab(), state = session([target])
        #expect(select([state])?.tab == target)
        #expect(select([state], source: "com.apple.Safari") == nil)
        #expect(select([session([target], age: 4.01)]) == nil)
        #expect(select([session([target], age: -1)]) == nil)
        #expect(select([session([tab(skippable: false)])]) == nil)
        #expect(select([session([tab(audible: false)])], title: "Another app") == nil)
    }
    @Test func duplicatesAndAmbiguousAudioFailClosed() {
        #expect(select([session([tab(1), tab(2)])]) == nil)
        #expect(select([session([tab(1)]), session([tab(2)])]) == nil)
        let ad = tab(title: "Original video")
        #expect(select([session([ad])], title: "Advertisement")?.tab == ad)
        #expect(select([session([ad], others: 1)], title: "Advertisement") == nil)
        #expect(select([session([ad]), session([tab(2, title: "Other video")])], title: "Advertisement") == nil)
    }
    @Test func invalidMessagesAndDuplicateIDsAreRejected() {
        #expect(!YouTubeProtocol.videoIDIsValid("../filename"))
        #expect(!YouTubeProtocol.videoIDIsValid("abcdefghij!"))
        #expect(!session([tab(), tab()]).state!.isValid)
        #expect(!session([tab()], others: -1).state!.isValid)
        #expect(!YouTubeMessage(kind: "execute", tabs: nil, otherAudibleCount: nil, requestID: UUID(), success: true).isValid)
        #expect(select([session([tab(), tab()])]) == nil)
    }
    @Test func resultReasonsSurviveHostDecodeAndStayBounded() throws {
        let data = try JSONSerialization.data(withJSONObject: ["kind": "result", "requestID": UUID().uuidString,
                                                                "success": false, "reason": "permission-required"])
        let result = try JSONDecoder().decode(YouTubeMessage.self, from: data)
        #expect(result.isValid)
        #expect(result.reason == "permission-required")
        var excessive = result
        excessive.reason = String(repeating: "x", count: 81)
        #expect(!excessive.isValid)
    }
    @Test func framingHandlesFragmentedAndBatchedInput() throws {
        let a = Data("{\"kind\":\"state\"}".utf8), b = Data("{\"kind\":\"result\"}".utf8)
        let stream = NativeMessageFrames.encode(a) + NativeMessageFrames.encode(b)
        var frames = NativeMessageFrames()
        #expect(try frames.append(stream.prefix(2)).isEmpty)
        #expect(try frames.append(stream.dropFirst(2).prefix(5)).isEmpty)
        #expect(try frames.append(stream.dropFirst(7)) == [a, b])
        #expect(try frames.append(Data()).isEmpty)
    }
    @Test func excessiveAndZeroSizeFramesAreRejected() {
        var frames = NativeMessageFrames()
        #expect(throws: (any Error).self) { try frames.append(Data([1, 0, 1, 0])) }
        var empty = NativeMessageFrames()
        #expect(throws: (any Error).self) { try empty.append(Data([0, 0, 0, 0])) }
    }
    @Test func documentAndExpirySurviveCommandRoundTrip() throws {
        let command = YouTubeSkipCommand(kind: "skip", requestID: UUID(), tabID: 8, videoID: "abcdefghijk",
                                         documentID: UUID(), expiresAt: now.timeIntervalSince1970 + 3)
        #expect(command.isValid)
        #expect(try JSONDecoder().decode(YouTubeSkipCommand.self, from: JSONEncoder().encode(command)) == command)
    }
}
