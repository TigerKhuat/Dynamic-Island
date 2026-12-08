import AppKit
import SwiftUI
import UniformTypeIdentifiers

private let accent = Color(red: 0.76, green: 0.96, blue: 0.48)
private let muted = Color.white.opacity(0.42)

struct IslandView: View {
    @Bindable var model: IslandModel
    let geometry: IslandGeometry
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            header.frame(height: geometry.compactHeight)
            if model.isExpanded {
                VStack(spacing: 8) {
                    tabPicker
                    Group {
                        switch model.selectedTab {
                        case .music: musicContent
                        case .files: fileShelf
                        }
                    }
                    .frame(height: 96)
                    .id(model.selectedTab)
                    .transition(.opacity)
                    footer
                }
                .padding(.horizontal, 20)
                .padding(.top, 4)
                .padding(.bottom, 10)
                .transition(.opacity.combined(with: .offset(y: reduceMotion ? 0 : -5)))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(.black)
        .clipShape(IslandShape())
        .overlay {
            IslandShape().stroke(model.isDropTargeted ? accent.opacity(0.7) : .white.opacity(0.065), lineWidth: model.isDropTargeted ? 1.5 : 0.7)
                .allowsHitTesting(false)
        }
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
        .animation(reduceMotion ? .linear(duration: 0.12) : .spring(response: 0.42, dampingFraction: 0.83), value: model.isExpanded)
        .animation(.easeInOut(duration: 0.15), value: model.selectedTab)
        .onHover { inside in
            if inside { model.expand() } else { model.pointerExited() }
        }
        .onDrop(of: [UTType.fileURL], isTargeted: $model.isDropTargeted) { providers in
            model.receiveFiles(providers)
        }
        .onChange(of: model.isDropTargeted) { _, targeted in
            if targeted {
                model.selectedTab = .files
                model.expand()
            } else {
                model.pointerExited()
            }
        }
        .onAppear { model.reduceMotion = reduceMotion }
        .onChange(of: reduceMotion) { _, value in model.reduceMotion = value }
    }

    private var header: some View {
        HStack(spacing: 0) {
            Group {
                if model.isExpanded {
                    HStack(spacing: 6) {
                        Circle().fill(accent).frame(width: 4, height: 4)
                        Text("NOTCH").font(.system(size: 8, weight: .semibold, design: .rounded)).tracking(2)
                    }
                } else if !model.files.isEmpty {
                    HStack(spacing: 4) {
                        Image(systemName: "tray.fill")
                        Text("\(model.files.count)")
                    }.font(.system(size: 11, weight: .medium)).foregroundStyle(accent)
                } else {
                    AlbumArtwork().frame(width: 22, height: 22).clipShape(RoundedRectangle(cornerRadius: 6))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Color.clear.frame(width: geometry.cameraWidth).accessibilityHidden(true)

            HStack(spacing: 5) {
                if model.power.isConnected {
                    Image(systemName: model.power.isCharging ? "bolt.fill" : "powerplug.fill")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(model.power.isCharging ? accent : muted)
                        .help(model.power.label).accessibilityLabel(model.power.label)
                }
                if model.isExpanded {
                    IslandIconButton(symbol: model.isPinned ? "pin.fill" : "pin", label: model.isPinned ? "Unpin island" : "Keep island open", tint: model.isPinned ? accent : muted) {
                        model.togglePin()
                    }
                    IslandIconButton(symbol: "chevron.up", label: "Collapse island", tint: muted) { model.collapse() }
                } else if model.power.isConnected {
                    if let percentage = model.power.percentage {
                        Text("\(percentage)%").font(.system(size: 9, weight: .medium, design: .monospaced)).foregroundStyle(accent)
                    }
                } else {
                    AudioBars(isPlaying: model.isPlaying, reduceMotion: reduceMotion).frame(width: 21, height: 18)
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, 24)
        .contentShape(Rectangle())
        .onTapGesture { model.expand(pin: true) }
        .help(model.isExpanded ? "Click to keep open" : "Hover to preview · Drop files to add")
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Notch island")
    }

    private var tabPicker: some View {
        HStack(spacing: 4) {
            ForEach(IslandTab.allCases) { tab in
                Button { model.selectedTab = tab } label: {
                    HStack(spacing: 5) {
                        Image(systemName: tab.symbol)
                        Text(tab.rawValue)
                        if tab == .files, !model.files.isEmpty {
                            Text("\(model.files.count)").foregroundStyle(accent)
                        }
                    }
                    .font(.system(size: 10, weight: .medium))
                    .padding(.horizontal, 12).frame(height: 26)
                    .background(model.selectedTab == tab ? Color.white.opacity(0.09) : .clear, in: Capsule())
                    .foregroundStyle(model.selectedTab == tab ? .white : muted)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(model.selectedTab == tab ? .isSelected : [])
            }
            Spacer(minLength: 0)
            if model.selectedTab == .files {
                IslandIconButton(symbol: "plus", label: "Add files", tint: muted) { model.chooseFiles() }
                if !model.files.isEmpty {
                    IslandIconButton(symbol: "xmark", label: "Clear shelf", tint: muted, size: 9) { model.clearFiles() }
                }
            }
        }
    }

    private var musicContent: some View {
        VStack(spacing: 9) {
            HStack(spacing: 10) {
                AlbumArtwork().frame(width: 42, height: 42).clipShape(RoundedRectangle(cornerRadius: 9))
                VStack(alignment: .leading, spacing: 4) {
                    Text(model.track.title).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                    Text(model.track.artist).font(.system(size: 10)).foregroundStyle(muted).lineLimit(1)
                }
                Spacer(minLength: 4)
                HStack(spacing: 9) {
                    IslandIconButton(symbol: "backward.fill", label: "Previous demo track", size: 12) { model.skipTrack(-1) }
                    IslandIconButton(symbol: model.isPlaying ? "pause.fill" : "play.fill", label: model.isPlaying ? "Pause demo" : "Play demo", size: 18) { model.togglePlayback() }
                    IslandIconButton(symbol: "forward.fill", label: "Next demo track", size: 12) { model.skipTrack(1) }
                }
            }
            VStack(spacing: 3) {
                Slider(value: $model.playback, in: 0...model.track.duration)
                    .tint(.white).controlSize(.mini).accessibilityLabel("Playback position")
                HStack {
                    Text(model.playbackTime)
                    Spacer()
                    Text(model.remainingTime)
                }.font(.system(size: 8, design: .monospaced)).foregroundStyle(muted)
            }
        }
    }

    private var fileShelf: some View {
        Group {
            if model.files.isEmpty {
                Button { model.chooseFiles() } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "tray.and.arrow.down").font(.system(size: 24, weight: .light)).foregroundStyle(accent)
                        VStack(alignment: .leading, spacing: 5) {
                            Text("Drop files here").font(.system(size: 13, weight: .medium))
                            Text("Or click to choose · drag out anytime").font(.system(size: 9)).foregroundStyle(muted)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(accent.opacity(model.isDropTargeted ? 0.10 : 0.025), in: RoundedRectangle(cornerRadius: 12))
                    .overlay { RoundedRectangle(cornerRadius: 12).stroke(accent.opacity(0.23), style: StrokeStyle(lineWidth: 1, dash: [4, 4])) }
                }.buttonStyle(.plain).accessibilityLabel("Choose files for temporary shelf")
            } else {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(model.files) { file in
                            VStack(spacing: 5) {
                                Image(nsImage: NSWorkspace.shared.icon(forFile: file.url.path))
                                    .resizable().scaledToFit().frame(width: 32, height: 32)
                                Text(file.name).font(.system(size: 9)).lineLimit(1).truncationMode(.middle)
                            }
                            .padding(.horizontal, 6).frame(width: 70, height: 78)
                            .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
                            .contentShape(RoundedRectangle(cornerRadius: 10))
                            .onTapGesture(count: 2) { model.openFile(file) }
                            .onDrag { NSItemProvider(object: file.url as NSURL) }
                            .contextMenu {
                                Button("Open") { model.openFile(file) }
                                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([file.url]) }
                                Divider()
                                Button("Remove from shelf") { model.removeFile(file) }
                            }
                            .overlay(alignment: .topTrailing) {
                                Button { model.removeFile(file) } label: {
                                    Image(systemName: "xmark.circle.fill").font(.system(size: 12)).foregroundStyle(muted)
                                        .padding(4).contentShape(Rectangle())
                                }.buttonStyle(.plain).help("Remove \(file.name) from shelf")
                                    .accessibilityLabel("Remove \(file.name) from shelf")
                            }
                            .help("\(file.name) · Double-click to open, drag to share")
                            .accessibilityElement(children: .contain).accessibilityLabel(file.name)
                        }
                    }.padding(.vertical, 4)
                }.scrollIndicators(.hidden)
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 5) {
            if let message = model.statusMessage {
                Text(message).lineLimit(1)
            } else {
                Text(model.selectedTab == .music ? "Demo music" : "Temporary · session only")
                Spacer(minLength: 4)
                if model.power.isConnected {
                    Text(model.power.label).foregroundStyle(model.power.isCharging ? accent : muted)
                } else if model.selectedTab == .files, !model.files.isEmpty {
                    Text("Drag out · double-click to open")
                } else {
                    Text(model.isPinned ? "Pinned" : "Hover to explore")
                }
            }
        }
        .font(.system(size: 8)).foregroundStyle(muted)
        .frame(height: 12)
    }
}

private struct IslandIconButton: View {
    let symbol: String
    let label: String
    var tint: Color = .white
    var size: CGFloat = 11
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: size, weight: .semibold))
                .foregroundStyle(tint).frame(minWidth: 20, minHeight: 25)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).help(label).accessibilityLabel(label)
    }
}

private struct AudioBars: View {
    let isPlaying: Bool
    let reduceMotion: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.16, paused: !isPlaying || reduceMotion)) { context in
            HStack(alignment: .center, spacing: 3) {
                ForEach(0..<4) { index in
                    let phase = context.date.timeIntervalSinceReferenceDate * 4 + Double(index) * 1.7
                    Capsule().fill(accent)
                        .frame(width: 3, height: isPlaying ? 5 + CGFloat((sin(phase) + 1) * 7) : 4)
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityLabel(isPlaying ? "Demo playing" : "Demo paused")
    }
}

/// Original vector artwork; no remote assets or network requests.
private struct AlbumArtwork: View {
    var body: some View {
        GeometryReader { proxy in
            ZStack {
                LinearGradient(colors: [Color(red: 0.28, green: 0.19, blue: 0.38), Color(red: 0.85, green: 0.40, blue: 0.27)], startPoint: .topLeading, endPoint: .bottomTrailing)
                Circle().fill(Color(red: 1, green: 0.72, blue: 0.42))
                    .frame(width: proxy.size.width * 0.43, height: proxy.size.height * 0.43)
                    .offset(x: proxy.size.width * 0.12, y: -proxy.size.height * 0.08)
                Path { path in
                    path.move(to: CGPoint(x: 0, y: proxy.size.height * 0.8))
                    path.addLine(to: CGPoint(x: proxy.size.width * 0.40, y: proxy.size.height * 0.43))
                    path.addLine(to: CGPoint(x: proxy.size.width, y: proxy.size.height * 0.9))
                    path.addLine(to: CGPoint(x: proxy.size.width, y: proxy.size.height))
                    path.addLine(to: CGPoint(x: 0, y: proxy.size.height))
                }.fill(Color(red: 0.14, green: 0.13, blue: 0.23))
                Path { path in
                    path.move(to: CGPoint(x: 0, y: proxy.size.height))
                    path.addLine(to: CGPoint(x: proxy.size.width * 0.78, y: proxy.size.height * 0.57))
                    path.addLine(to: CGPoint(x: proxy.size.width, y: proxy.size.height * 0.7))
                    path.addLine(to: CGPoint(x: proxy.size.width, y: proxy.size.height))
                }.fill(Color(red: 0.10, green: 0.11, blue: 0.18))
            }
        }.accessibilityHidden(true)
    }
}

private struct IslandShape: Shape {
    func path(in rect: CGRect) -> Path {
        let shoulder: CGFloat = 10
        let radius: CGFloat = min(24, rect.height * 0.44)
        return Path { path in
            path.move(to: .zero)
            path.addLine(to: CGPoint(x: rect.width, y: 0))
            path.addQuadCurve(to: CGPoint(x: rect.width - shoulder, y: shoulder), control: CGPoint(x: rect.width - shoulder, y: 0))
            path.addLine(to: CGPoint(x: rect.width - shoulder, y: rect.height - radius))
            path.addQuadCurve(to: CGPoint(x: rect.width - shoulder - radius, y: rect.height), control: CGPoint(x: rect.width - shoulder, y: rect.height))
            path.addLine(to: CGPoint(x: shoulder + radius, y: rect.height))
            path.addQuadCurve(to: CGPoint(x: shoulder, y: rect.height - radius), control: CGPoint(x: shoulder, y: rect.height))
            path.addLine(to: CGPoint(x: shoulder, y: shoulder))
            path.addQuadCurve(to: .zero, control: CGPoint(x: shoulder, y: 0))
            path.closeSubpath()
        }
    }
}
