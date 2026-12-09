import AppKit

@MainActor
final class YouTubeAdBridge {
    private var timer: Timer?
    private var candidate: YouTubeCandidate?
    private var pending: (id: UUID, client: UUID, deadline: Date)?
    private weak var model: IslandModel?

    func start(model: IslandModel) {
        self.model = model
        try? YouTubeProtocol.prepareDirectory()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        model.onSkipAd = { [weak self] in self?.skip() }
        refresh()
    }
    func stop() { timer?.invalidate(); timer = nil; model?.canSkipAd = false; model?.isSkippingAd = false }

    private func refresh() {
        let now = Date()
        let urls = (try? FileManager.default.contentsOfDirectory(at: YouTubeProtocol.directory,
                                                               includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        let sessions = urls.filter { $0.pathExtension == "json" && UUID(uuidString: $0.deletingPathExtension().lastPathComponent) != nil }
            .prefix(32).compactMap { url -> YouTubeSession? in
                guard let session = YouTubeProtocol.read(YouTubeSession.self, from: url),
                      session.clientID.uuidString == url.deletingPathExtension().lastPathComponent else { return nil }
                if now.timeIntervalSince(session.updatedAt) > 60 {
                    try? FileManager.default.removeItem(at: url)
                    try? FileManager.default.removeItem(at: url.deletingPathExtension().appendingPathExtension("command"))
                    return nil
                }
                return session
            }
        if let pending {
            let result = sessions.first { $0.clientID == pending.client }?.result
            if result?.requestID == pending.id || now >= pending.deadline {
                self.pending = nil
                model?.isSkippingAd = false
                if result?.requestID != pending.id || result?.success != true {
                    model?.showMessage(result?.reason == "permission-required"
                        ? "This ad needs the updated Chrome extension with debugger permission."
                        : "Ad changed or could not be skipped. Try again when Skip Ad appears.")
                }
            }
        }
        candidate = YouTubeCandidate.select(sessions: sessions, source: model?.nowPlaying?.sourceBundleID,
                                            title: model?.nowPlaying?.title, now: now)
        model?.canSkipAd = candidate != nil
    }

    private func skip() {
        guard pending == nil else { return }
        refresh() // Recheck freshness/source at the moment of the user's click.
        guard let candidate else { return }
        let id = UUID(), deadline = Date().addingTimeInterval(3)
        let command = YouTubeSkipCommand(kind: "skip", requestID: id, tabID: candidate.tab.tabID,
                                        videoID: candidate.tab.videoID, documentID: candidate.tab.documentID,
                                        expiresAt: deadline.timeIntervalSince1970)
        do {
            try YouTubeProtocol.write(command, to: YouTubeProtocol.directory.appendingPathComponent("\(candidate.clientID.uuidString).command"))
            pending = (id, candidate.clientID, deadline)
            model?.isSkippingAd = true
        } catch { model?.showMessage("Could not connect to the YouTube extension.") }
    }

    // Called only from an explicit menu action. Browser installation remains a visible Chrome step.
    func prepareExtension() {
        do {
            let bundle = Bundle.main
            guard bundle.bundleURL.path == "/Applications/Notch.app",
                  let source = bundle.resourceURL?.appendingPathComponent("YouTubeExtension"),
                  FileManager.default.fileExists(atPath: source.path) else {
                throw NSError(domain: "Notch", code: 1, userInfo: [NSLocalizedDescriptionKey: "Install Notch in /Applications first."])
            }
            let consent = NSAlert()
            consent.messageText = "Allow YouTube Skip Ad debugger access?"
            consent.informativeText = "This extension version requires Chrome's debugger permission, which can inspect and control browser tabs beyond YouTube. Notch's code uses it only for one click on the matching YouTube Skip Ad button, then disconnects. Chrome may display a warning bar. Disable or remove the extension to revoke this permission."
            consent.addButton(withTitle: "Prepare extension")
            consent.addButton(withTitle: "Cancel")
            guard consent.runModal() == .alertFirstButtonReturn else { return }
            let support = YouTubeProtocol.directory.deletingLastPathComponent()
            let destination = support.appendingPathComponent("YouTubeExtension")
            if FileManager.default.fileExists(atPath: destination.path) { try FileManager.default.removeItem(at: destination) }
            try FileManager.default.copyItem(at: source, to: destination)
            let id = try String(contentsOf: source.appendingPathComponent("extension-id.txt"), encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
            let hosts = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Google/Chrome/NativeMessagingHosts")
            try FileManager.default.createDirectory(at: hosts, withIntermediateDirectories: true)
            let manifest = hosts.appendingPathComponent("\(YouTubeProtocol.hostName).json")
            let executable = bundle.bundleURL.appendingPathComponent("Contents/MacOS/NotchYouTubeHost").path
            if let existing = try? Data(contentsOf: manifest),
               let json = try JSONSerialization.jsonObject(with: existing) as? [String: Any],
               json["path"] as? String != executable {
                throw NSError(domain: "Notch", code: 2, userInfo: [NSLocalizedDescriptionKey: "An existing native host uses a different path. It was left unchanged."])
            }
            let json: [String: Any] = ["name": YouTubeProtocol.hostName, "description": "Notch YouTube Skip Ad bridge", "path": executable,
                                       "type": "stdio", "allowed_origins": ["chrome-extension://\(id)/"]]
            try JSONSerialization.data(withJSONObject: json, options: .prettyPrinted).write(to: manifest, options: .atomic)
            NSWorkspace.shared.open(destination)
            let alert = NSAlert()
            alert.messageText = "Connect YouTube Skip Ad"
            alert.informativeText = "In Chrome, open chrome://extensions, enable Developer mode, then choose Load unpacked and select:\n\n\(destination.path)\n\nReload your YouTube tabs afterward. The extension requires debugger permission, which can inspect and control browser tabs. Notch uses it only for a matching YouTube Skip Ad button and then disconnects."
            alert.addButton(withTitle: "OK")
            alert.runModal()
        } catch { model?.showMessage(error.localizedDescription) }
    }
}
