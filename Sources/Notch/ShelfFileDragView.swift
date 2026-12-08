import AppKit
import SwiftUI

struct ShelfFileDragView: NSViewRepresentable {
    let file: ShelfFile
    let now: Date
    let onOpen: () -> Void
    let onCopy: () -> Void
    let onRemove: () -> Void
    let onDragBegin: () -> Void
    let onDragEnd: (Bool) -> Void

    func makeNSView(context: Context) -> ShelfDragHost {
        ShelfDragHost(rootView: ShelfCardContents(file: file, now: now))
    }

    func updateNSView(_ view: ShelfDragHost, context: Context) {
        view.rootView = ShelfCardContents(file: file, now: now)
        view.file = file
        view.onOpen = onOpen
        view.onCopy = onCopy
        view.onRemove = onRemove
        view.onDragBegin = onDragBegin
        view.onDragEnd = onDragEnd
        view.toolTip = file.name + " · Double-click to open · Drag to use"
        view.configureMenu()
    }
}

struct ShelfCardContents: View {
    let file: ShelfFile
    let now: Date

    var body: some View {
        VStack(spacing: 4) {
            Image(nsImage: file.preview ?? NSWorkspace.shared.icon(forFile: file.url.path))
                .resizable().scaledToFit().frame(width: 42, height: file.captureID == nil ? 32 : 36)
                .clipShape(RoundedRectangle(cornerRadius: 4))
            Text(file.name).font(.system(size: 9)).lineLimit(1).truncationMode(.middle)
            if let deadline = file.captureDeadline {
                Text("\(max(0, Int(ceil(deadline.timeIntervalSince(now)))))s → Desktop")
                    .font(.system(size: 7, weight: .medium, design: .monospaced))
                    .foregroundStyle(Color(red: 0.76, green: 0.96, blue: 0.48))
            } else if file.captureID != nil {
                Text("Kept").font(.system(size: 7)).foregroundStyle(.white.opacity(0.5))
            }
        }
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(.white).preferredColorScheme(.dark)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(file.name)
    }
}

/// Track accepted versus cancelled drops; merely starting a drag is not usage.
@MainActor
final class ShelfDragHost: NSView, NSDraggingSource {
    private let hosting: NSHostingView<ShelfCardContents>
    var rootView: ShelfCardContents {
        get { hosting.rootView }
        set { hosting.rootView = newValue }
    }
    var file: ShelfFile?
    var onOpen: (() -> Void)?
    var onCopy: (() -> Void)?
    var onRemove: (() -> Void)?
    var onDragBegin: (() -> Void)?
    var onDragEnd: ((Bool) -> Void)?
    private var dragging = false

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    init(rootView: ShelfCardContents) {
        hosting = NSHostingView(rootView: rootView)
        super.init(frame: .zero)
        hosting.sizingOptions = []
        addSubview(hosting)
    }

    required init?(coder: NSCoder) { nil }

    override func layout() {
        super.layout()
        hosting.frame = bounds
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        bounds.contains(convert(point, from: superview)) ? self : nil
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        if event.clickCount == 2 { onOpen?() }
    }

    override func keyDown(with event: NSEvent) {
        if event.modifierFlags.contains(.command), event.charactersIgnoringModifiers == "c" {
            onCopy?()
        } else if event.keyCode == 36 {
            onOpen?()
        } else {
            super.keyDown(with: event)
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard !dragging, let file else { return }
        dragging = true
        onDragBegin?()
        let item = NSDraggingItem(pasteboardWriter: file.url as NSURL)
        item.setDraggingFrame(NSRect(x: 11, y: 14, width: 48, height: 48),
                              contents: file.preview ?? NSWorkspace.shared.icon(forFile: file.url.path))
        let session = beginDraggingSession(with: [item], event: event, source: self)
        session.animatesToStartingPositionsOnCancelOrFail = true
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation { .copy }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        dragging = false
        let returnedToIsland = window?.frame.contains(screenPoint) == true
        onDragEnd?(!operation.isEmpty && operation != .delete && !returnedToIsland)
    }

    func configureMenu() {
        let menu = NSMenu()
        for (title, action) in [("Open", #selector(openFile)), ("Copy", #selector(copyFile)),
                                ("Show in Finder", #selector(revealFile)), ("Remove from shelf", #selector(removeFile))] {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = self
            menu.addItem(item)
        }
        self.menu = menu
    }

    @objc private func openFile() { onOpen?() }
    @objc private func copyFile() { onCopy?() }
    @objc private func revealFile() {
        if let file { NSWorkspace.shared.activateFileViewerSelecting([file.url]) }
    }
    @objc private func removeFile() { onRemove?() }
}
