import Foundation
import Darwin

/// A process-bound rollback guard, not a launch agent or persistent service.
@main
struct ScreenshotRecoveryMain {
    static func main() {
        let arguments = CommandLine.arguments
        guard arguments.count == 4, let parent = Int32(arguments[1]), parent > 1 else { exit(2) }
        let root = URL(fileURLWithPath: arguments[2], isDirectory: true)
        let routing = ScreenshotRouting(incoming: root.appendingPathComponent("Incoming", isDirectory: true),
                                        backup: root.appendingPathComponent("routing-backup.json"))
        let lease = arguments[3]
        let source = DispatchSource.makeProcessSource(identifier: parent, eventMask: .exit, queue: .main)
        source.setEventHandler {
            do {
                try routing.restore(ifLease: lease)
                exit(0)
            } catch { exit(1) }
        }
        source.resume()
        if kill(parent, 0) != 0 {
            do { try routing.restore(ifLease: lease); exit(0) }
            catch { exit(1) }
        }
        dispatchMain()
    }
}
