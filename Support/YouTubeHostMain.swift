import Foundation
import Darwin

@main
struct YouTubeHostMain {
    static func main() {
        let resources = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Resources/YouTubeExtension")
        guard let id = try? String(contentsOf: resources.appendingPathComponent("extension-id.txt"), encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines),
            CommandLine.arguments.count >= 2, CommandLine.arguments[1] == "chrome-extension://\(id)/" else { return }
        do { try run() } catch { /* Chrome owns stdout; never print diagnostics there. */ }
    }

    static func run() throws {
        try YouTubeProtocol.prepareDirectory()
        let client = UUID()
        let stateURL = YouTubeProtocol.directory.appendingPathComponent("\(client.uuidString).json")
        let commandURL = YouTubeProtocol.directory.appendingPathComponent("\(client.uuidString).command")
        defer {
            try? FileManager.default.removeItem(at: stateURL)
            try? FileManager.default.removeItem(at: commandURL)
        }
        var session = YouTubeSession(clientID: client, updatedAt: .distantPast, state: nil, result: nil, stateAt: .distantPast)
        var frames = NativeMessageFrames()
        var handled: UUID?
        var input = pollfd(fd: STDIN_FILENO, events: Int16(POLLIN), revents: 0)
        while true {
            let ready = poll(&input, 1, 150)
            guard ready >= 0 else { return }
            if input.revents & Int16(POLLIN) != 0 {
                var bytes = [UInt8](repeating: 0, count: 8192)
                let count = Darwin.read(STDIN_FILENO, &bytes, bytes.count)
                guard count > 0 else { return }
                for data in try frames.append(Data(bytes.prefix(count))) {
                    let message = try JSONDecoder().decode(YouTubeMessage.self, from: data)
                    guard message.isValid else { return }
                    session.updatedAt = Date()
                    if message.kind == "state" { session.state = message; session.stateAt = Date() }
                    else { session.result = message }
                    try YouTubeProtocol.write(session, to: stateURL)
                }
            } else if input.revents & Int16(POLLHUP | POLLERR | POLLNVAL) != 0 { return }
            if let command = YouTubeProtocol.read(YouTubeSkipCommand.self, from: commandURL),
               command.isValid, command.requestID != handled {
                handled = command.requestID
                guard command.expiresAt > Date().timeIntervalSince1970,
                      command.expiresAt < Date().timeIntervalSince1970 + 4,
                      session.isFresh(at: Date()),
                      session.state?.tabs?.contains(where: {
                          $0.tabID == command.tabID && $0.videoID == command.videoID && $0.documentID == command.documentID && $0.skippable
                      }) == true else { continue }
                try FileHandle.standardOutput.write(contentsOf: NativeMessageFrames.encode(JSONEncoder().encode(command)))
            }
        }
    }
}
