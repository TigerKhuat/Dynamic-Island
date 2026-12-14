import Foundation

@MainActor
final class NowPlayingService {
    var onUpdate: ((NowPlayingSnapshot?) -> Void)?
    var onAvailability: ((String?) -> Void)?
    var onCommandPending: ((Bool) -> Void)?
    var onError: ((String) -> Void)?

    private var stream: Process?
    private var reader: Task<Void, Never>?
    private var restart: Task<Void, Never>?
    private var watchdog: Task<Void, Never>?
    private var commandTimeout: Task<Void, Never>?
    private var nativeCommand: Task<Void, Never>?
    private var emptyUpdate: Task<Void, Never>?
    private var metadataHoldUntil = Date.distantPast
    private let commandSender: (any MediaCommandSending)?
    private var commandProcess: Process?
    private var commandID: UUID?
    private var commandCompletion: ((Bool) -> Void)?
    private var generation = 0
    private var attempts = 0
    private var launchedAt = Date()
    private var stopped = true

    init(commandSender: (any MediaCommandSending)? = NativeMediaCommandSender()) {
        self.commandSender = commandSender
    }

    private var paths: (script: URL, framework: URL)? {
        guard let resources = Bundle.main.resourceURL,
              let frameworks = Bundle.main.privateFrameworksURL else { return nil }
        let script = resources.appendingPathComponent("MediaRemote/mediaremote-adapter.pl")
        let framework = frameworks.appendingPathComponent("MediaRemoteAdapter.framework")
        guard FileManager.default.fileExists(atPath: script.path),
              FileManager.default.fileExists(atPath: framework.path) else { return nil }
        return (script, framework)
    }

    func start() {
        stop()
        stopped = false
        attempts = 0
        launchStream()
    }

    func stop() {
        stopped = true
        generation += 1
        restart?.cancel()
        watchdog?.cancel()
        reader?.cancel()
        commandTimeout?.cancel()
        nativeCommand?.cancel()
        nativeCommand = nil
        emptyUpdate?.cancel()
        emptyUpdate = nil
        metadataHoldUntil = .distantPast
        commandProcess?.terminationHandler = nil
        if commandProcess?.isRunning == true { commandProcess?.terminate() }
        commandProcess = nil
        commandID = nil
        commandCompletion = nil
        if stream?.isRunning == true { stream?.terminate() }
        stream = nil
        onCommandPending?(false)
    }

    private func makeProcess(_ arguments: [String]) -> Process? {
        guard let paths else { return nil }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        process.arguments = [paths.script.path, paths.framework.path] + arguments
        process.standardInput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        return process
    }

    private func launchStream() {
        guard !stopped, let process = makeProcess(["stream", "--no-diff", "--micros", "--debounce=15"]) else {
            onAvailability?("Music connection unavailable")
            return
        }
        generation += 1
        let currentGeneration = generation
        let output = Pipe()
        process.standardOutput = output
        stream = process
        launchedAt = Date()
        onAvailability?("Connecting to music…")
        do {
            try process.run()
            try? output.fileHandleForWriting.close()
        } catch {
            streamEnded(currentGeneration)
            return
        }
        let handle = output.fileHandleForReading
        reader = Task.detached(priority: .userInitiated) { [weak self] in
            do {
                var framer = MediaEventFramer()
                while !Task.isCancelled, let chunk = try MediaPipeReader.readChunk(from: handle) {
                    for line in framer.append(chunk) {
                        guard !Task.isCancelled else { break }
                        // Cover art is supplied by the player; never fetch arbitrary URLs.
                        guard let snapshot = try? NowPlayingEvent.decode(line) else { continue }
                        await self?.receive(snapshot, generation: currentGeneration)
                    }
                }
            } catch { /* A terminated child closes the pipe. */ }
            try? handle.close()
            await self?.streamEnded(currentGeneration)
        }
        watchdog = Task { [weak self] in
            try? await Task.sleep(for: .seconds(8))
            guard !Task.isCancelled, let self, self.generation == currentGeneration else { return }
            self.stream?.terminate()
        }
    }

    private func receive(_ snapshot: NowPlayingSnapshot, generation: Int) {
        guard self.generation == generation, !stopped else { return }
        watchdog?.cancel()
        onAvailability?(nil)
        if snapshot.hasMedia {
            emptyUpdate?.cancel()
            emptyUpdate = nil
            onUpdate?(snapshot)
        } else if emptyUpdate == nil {
            // Players briefly clear metadata between tracks. Keep the island
            // stable during that gap, but still clear a genuinely closed player.
            let delay = max(0.18, metadataHoldUntil.timeIntervalSinceNow)
            emptyUpdate = Task { [weak self] in
                try? await Task.sleep(for: .seconds(delay))
                guard !Task.isCancelled, let self, !self.stopped, self.generation == generation else { return }
                self.emptyUpdate = nil
                self.onUpdate?(nil)
            }
        }
    }

    private func streamEnded(_ generation: Int) {
        guard self.generation == generation, !stopped else { return }
        watchdog?.cancel()
        emptyUpdate?.cancel()
        emptyUpdate = nil
        stream = nil
        onUpdate?(nil)
        if Date().timeIntervalSince(launchedAt) >= 30 { attempts = 0 }
        attempts += 1
        guard attempts <= 5 else {
            onAvailability?("Music connection unavailable · reconnect from menu")
            return
        }
        onAvailability?("Reconnecting to music…")
        let delay = min(15, 1 << attempts)
        restart = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            self?.launchStream()
        }
    }

    func send(_ action: MediaAction) {
        guard !stopped, commandID == nil else { return }
        if action == .next || action == .previous {
            // A browser can clear Now Playing while loading the next document.
            // This only delays clearing; real metadata still publishes immediately.
            metadataHoldUntil = Date().addingTimeInterval(3)
        }
        guard let commandSender else {
            // Capabilities are already checked against the latest snapshot by
            // IslandModel; avoid another synchronous capabilities query here.
            runCommand(["send", String(action.rawValue), "--force"])
            return
        }
        let id = UUID()
        commandID = id
        onCommandPending?(true)
        nativeCommand = Task.detached(priority: .userInitiated) { [weak self] in
            guard !Task.isCancelled else { return }
            let succeeded = commandSender.send(action)
            await self?.commandFinished(id, succeeded: succeeded)
        }
        startCommandTimeout(id)
    }

    func seek(to seconds: TimeInterval, pauseAfterSeeking: (() -> Bool)? = nil) {
        guard seconds.isFinite, seconds >= 0 else { return }
        let micros = Int64(min(seconds, Double(Int64.max / 1_000_000)) * 1_000_000)
        runCommand(["seek", String(micros)]) { [weak self] succeeded in
            // Some browser players resume when receiving an absolute seek. Preserve a paused
            // track, provided the caller confirms that the same media is still active.
            if succeeded, pauseAfterSeeking?() == true { self?.send(.pause) }
        }
    }

    private func runCommand(_ arguments: [String], completion: ((Bool) -> Void)? = nil) {
        guard !stopped, commandID == nil, let process = makeProcess(arguments) else { return }
        let id = UUID()
        commandID = id
        commandCompletion = completion
        commandProcess = process
        process.standardOutput = FileHandle.nullDevice
        process.terminationHandler = { [weak self] child in
            let succeeded = child.terminationStatus == 0
            Task { @MainActor [weak self] in self?.commandFinished(id, succeeded: succeeded) }
        }
        onCommandPending?(true)
        do {
            try process.run()
        } catch {
            commandFinished(id, succeeded: false)
            return
        }
        startCommandTimeout(id)
    }

    private func startCommandTimeout(_ id: UUID) {
        commandTimeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled, let self, self.commandID == id else { return }
            self.commandProcess?.terminate()
            self.commandFinished(id, succeeded: false)
        }
    }

    private func commandFinished(_ id: UUID, succeeded: Bool) {
        guard commandID == id else { return }
        commandTimeout?.cancel()
        nativeCommand?.cancel()
        nativeCommand = nil
        commandID = nil
        commandProcess = nil
        let completion = commandCompletion
        commandCompletion = nil
        onCommandPending?(false)
        if !succeeded {
            metadataHoldUntil = .distantPast
            onError?("This action isn't available in the current player")
        }
        completion?(succeeded)
    }
}
