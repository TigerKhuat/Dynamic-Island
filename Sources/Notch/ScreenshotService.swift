import AppKit
import Darwin
import ImageIO

@MainActor
final class ScreenshotService: NSObject {
    var onCapture: ((CapturedScreenshot, URL) -> Void)?
    var onKept: ((UUID) -> Void)?
    var onDelivered: ((UUID, URL) -> Void)?
    var onEnabled: ((Bool) -> Void)?
    var onError: ((String) -> Void)?

    private var store: ScreenshotStore?
    private var routing: ScreenshotRouting?
    private var watcher: DispatchSourceFileSystemObject?
    private var scanTask: Task<Void, Never>?
    private var timer: Timer?
    private var holding: Set<UUID> = []
    private var observed: [URL: (size: Int, modified: Date)] = [:]
    private var lastScan = Date.distantPast
    private var lastError = Date.distantPast
    private var enabled = false
    private var recoveryGuard: Process?
    private var deliveryRetry: [UUID: Date] = [:]

    func start() {
        do {
            let root = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                   appropriateFor: nil, create: true)
                .appendingPathComponent("Notch/Screenshots", isDirectory: true)
            let desktop = try FileManager.default.url(for: .desktopDirectory, in: .userDomainMask,
                                                      appropriateFor: nil, create: false)
            let store = try ScreenshotStore(root: root, desktop: desktop)
            self.store = store
            routing = ScreenshotRouting(incoming: store.incoming, backup: root.appendingPathComponent("routing-backup.json"))
            let timer = Timer(timeInterval: 0.2, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
            self.timer = timer
            RunLoop.main.add(timer, forMode: .common)
            for capture in store.captures where capture.showInShelf {
                onCapture?(capture, store.url(for: capture))
            }
            if UserDefaults.standard.object(forKey: "collectScreenshots") as? Bool != false {
                try enable()
            } else {
                try routing?.restore()
            }
            tick()
        } catch {
            onEnabled?(false)
            onError?("Couldn't enable screenshot shelf. Images remain in their folders.")
        }
    }

    func setEnabled(_ value: Bool) {
        do {
            if value {
                try enable()
            } else {
                try disable()
            }
            UserDefaults.standard.set(value, forKey: "collectScreenshots")
        } catch {
            onError?("Couldn't update screenshot settings")
        }
    }

    private func enable() throws {
        guard let store, let routing else { throw CocoaError(.fileNoSuchFile) }
        if recoveryGuard?.isRunning != true {
            let helper = Bundle.main.bundleURL.appendingPathComponent("Contents/MacOS/NotchScreenshotRecovery")
            let process = Process()
            process.executableURL = helper
            process.arguments = [String(ProcessInfo.processInfo.processIdentifier), store.root.path, routing.lease]
            process.standardInput = FileHandle.nullDevice
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            try process.run()
            recoveryGuard = process
        }
        if watcher == nil {
            let descriptor = open(store.incoming.path, O_EVTONLY)
            guard descriptor >= 0 else { throw CocoaError(.fileReadNoPermission) }
            let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor,
                eventMask: [.write, .rename, .delete, .attrib], queue: .main)
            source.setEventHandler { [weak self] in
                MainActor.assumeIsolated { self?.requestScan() }
            }
            source.setCancelHandler { close(descriptor) }
            watcher = source
            source.resume()
        }
        do {
            try routing.enable()
            enabled = true
            onEnabled?(true)
            requestScan()
        } catch {
            watcher?.cancel()
            watcher = nil
            throw error
        }
    }

    private func disable() throws {
        // Intake is stopped only after restoring the system's destination.
        try routing?.restore()
        enabled = false
        if recoveryGuard?.isRunning == true { recoveryGuard?.terminate() }
        recoveryGuard = nil
        watcher?.cancel()
        watcher = nil
        scanTask?.cancel()
        onEnabled?(false)
        scan(flush: true)
        deliverDue(at: .distantFuture)
    }

    func stop() {
        timer?.invalidate()
        scanTask?.cancel()
        do { try disable() }
        catch { onError?("Screenshot settings could not be restored; check Screenshot Options") }
    }

    func keep(_ id: UUID) {
        guard let store else { return }
        do {
            if try store.markUsed(id) != nil { onKept?(id) }
        } catch {
            // The in-memory used flag is already set, so the countdown stays cancelled.
            onKept?(id)
            report("Image kept, but its recovery record couldn't be updated")
        }
    }

    func beginDrag(_ id: UUID) { holding.insert(id) }

    func endDrag(_ id: UUID, used: Bool) {
        holding.remove(id)
        if used { keep(id) }
        else { deliverDue(at: Date()) }
    }

    func removeShelfReference(_ id: UUID) {
        do { try store?.removeShelfReference(id) }
        catch { report("Couldn't update screenshot recovery record") }
    }

    func openFolder() {
        if let store { NSWorkspace.shared.open(store.staging) }
    }

    private func requestScan() {
        guard scanTask == nil else { return }
        scanTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(140))
            guard !Task.isCancelled, let self else { return }
            self.scanTask = nil
            self.scan()
        }
    }

    private func scan(flush: Bool = false) {
        guard let store else { return }
        lastScan = Date()
        do {
            let urls = try FileManager.default.contentsOfDirectory(at: store.incoming,
                includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey, .contentModificationDateKey], options: .skipsHiddenFiles)
            var nextObserved: [URL: (size: Int, modified: Date)] = [:]
            for url in urls {
                let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey, .contentModificationDateKey])
                guard values.isRegularFile == true, values.isSymbolicLink != true,
                      let size = values.fileSize, size > 0 else { continue }
                let modified = values.contentModificationDate ?? Date()
                let previous = observed[url]
                let stable = previous?.size == size && previous?.modified == modified
                guard stable || flush else {
                    nextObserved[url] = (size, modified)
                    continue
                }
                if ScreenshotStore.imageExtensions.contains(url.pathExtension.lowercased()) {
                    // Do not import an image before its encoder has finished writing it.
                    if url.pathExtension.lowercased() != "pdf" {
                        guard let image = CGImageSourceCreateWithURL(url as CFURL, nil),
                              CGImageSourceGetStatus(image) == .statusComplete else {
                            nextObserved[url] = (size, modified)
                            continue
                        }
                    }
                    let capture = try store.ingest(url, at: Date())
                    onCapture?(capture, store.url(for: capture))
                } else {
                    // Screen recordings share this system destination; pass them through.
                    _ = try store.moveWithoutOverwriting(url, to: store.desktop)
                }
            }
            observed = nextObserved
            if !observed.isEmpty, enabled { requestScan() }
        } catch {
            report("Couldn't collect screenshot. It remains in the screenshot folder.")
        }
    }

    @objc private func tick() {
        if enabled, Date().timeIntervalSince(lastScan) > 2 {
            if routing?.ownsDestination == false {
                // Respect a later location choice in macOS Screenshot Options.
                enabled = false
                UserDefaults.standard.set(false, forKey: "collectScreenshots")
                watcher?.cancel()
                watcher = nil
                onEnabled?(false)
                report("Screenshot destination changed; collection paused")
            } else {
                scan()
            }
        }
        deliverDue(at: Date())
    }

    private func deliverDue(at now: Date) {
        guard let store else { return }
        for capture in store.due(at: now, holding: holding) {
            if let retry = deliveryRetry[capture.id], retry > now { continue }
            do {
                let url = try store.deliver(capture)
                deliveryRetry.removeValue(forKey: capture.id)
                onDelivered?(capture.id, url)
            } catch {
                deliveryRetry[capture.id] = Date().addingTimeInterval(5)
                report("Couldn't save to Desktop. Your screenshot is still kept in Notch.")
            }
        }
    }

    private func report(_ message: String) {
        guard Date().timeIntervalSince(lastError) >= 5 else { return }
        lastError = Date()
        onError?(message)
    }
}
