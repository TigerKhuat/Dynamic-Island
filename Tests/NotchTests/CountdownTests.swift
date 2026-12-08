import Foundation
import Testing
@testable import Notch

struct CountdownTests {
    @Test func delayedTickUsesElapsedTime() {
        var timer = Countdown()
        let start = Date(timeIntervalSince1970: 1_000)
        timer.toggle(at: start)
        let completed = timer.update(at: start.addingTimeInterval(90))
        #expect(!completed)
        #expect(timer.remaining == 1_410)
        #expect(timer.isRunning)
    }

    @Test func pauseAndResumePreserveRemainingTime() {
        var timer = Countdown()
        let start = Date(timeIntervalSince1970: 1_000)
        timer.toggle(at: start)
        timer.toggle(at: start.addingTimeInterval(100))
        #expect(!timer.isRunning)
        timer.toggle(at: start.addingTimeInterval(500))
        timer.update(at: start.addingTimeInterval(550))
        #expect(timer.remaining == 1_350)
    }

    @Test func completionOnlyFiresOnceAfterSleep() {
        var timer = Countdown()
        let start = Date(timeIntervalSince1970: 1_000)
        timer.toggle(at: start)
        let completed = timer.update(at: start.addingTimeInterval(2_000))
        #expect(completed)
        #expect(timer.remaining == 0)
        #expect(!timer.isRunning)
        let completedAgain = timer.update(at: start.addingTimeInterval(2_001))
        #expect(!completedAgain)
        timer.toggle(at: start.addingTimeInterval(2_002))
        #expect(timer.remaining == 1_500)
        #expect(timer.isRunning)
    }

    @Test func changingPresetStopsAndResetsSession() {
        var timer = Countdown()
        timer.toggle(at: Date())
        timer.reset(minutes: 15)
        #expect(timer.remaining == 900)
        #expect(timer.progress == 0)
        #expect(!timer.isRunning)
    }
}
