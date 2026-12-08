import SwiftUI

private let accent = Color(red: 0.76, green: 0.96, blue: 0.48)
private let muted = Color.white.opacity(0.42)

struct IslandView: View {
    @Bindable var model: IslandModel
    let geometry: IslandGeometry
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            header
                .frame(height: geometry.compactHeight)
            if model.isExpanded {
                VStack(spacing: 12) {
                    tabPicker
                    Group {
                        switch model.selectedTab {
                        case .music: musicContent
                        case .focus: focusContent
                        case .power: powerContent
                        }
                    }
                    .frame(height: 176)
                    .id(model.selectedTab)
                    .transition(.opacity.combined(with: .offset(y: reduceMotion ? 0 : 5)))
                    footer
                }
                .padding(.horizontal, 24)
                .padding(.top, 8)
                .padding(.bottom, 16)
                .transition(.opacity.combined(with: .offset(y: reduceMotion ? 0 : -8)))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(.black)
        .clipShape(IslandShape())
        .overlay(alignment: .bottom) {
            IslandShape().stroke(.white.opacity(0.065), lineWidth: 0.7)
                .allowsHitTesting(false)
        }
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
        .animation(reduceMotion ? .linear(duration: 0.12) : .spring(response: 0.42, dampingFraction: 0.83), value: model.isExpanded)
        .animation(.easeInOut(duration: 0.18), value: model.selectedTab)
        .onHover { inside in
            if inside { model.expand() } else { model.pointerExited() }
        }
        .onAppear { model.reduceMotion = reduceMotion }
        .onChange(of: reduceMotion) { _, value in model.reduceMotion = value }
    }

    private var header: some View {
        HStack(spacing: 0) {
            Group {
                if model.isExpanded {
                    HStack(spacing: 7) {
                        Circle().fill(accent).frame(width: 5, height: 5)
                        Text("NOTCH").font(.system(size: 9, weight: .semibold, design: .rounded)).tracking(2)
                    }
                } else {
                    AlbumArtwork().frame(width: 23, height: 23).clipShape(RoundedRectangle(cornerRadius: 6))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Color.clear.frame(width: geometry.cameraWidth)
                .accessibilityHidden(true)

            HStack(spacing: 10) {
                if model.isExpanded {
                    IslandIconButton(symbol: model.isPinned ? "pin.fill" : "pin", label: model.isPinned ? "Unpin island" : "Keep island open", tint: model.isPinned ? accent : muted) {
                        model.togglePin()
                    }
                    IslandIconButton(symbol: "chevron.up", label: "Collapse island", tint: muted) { model.collapse() }
                } else if model.countdown.isRunning {
                    Text(model.focusTime).font(.system(size: 11, weight: .medium, design: .monospaced)).foregroundStyle(accent)
                } else {
                    AudioBars(isPlaying: model.isPlaying, reduceMotion: reduceMotion).frame(width: 21, height: 18)
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, 24)
        .contentShape(Rectangle())
        .onTapGesture { model.expand(pin: true) }
        .help(model.isExpanded ? "Click to keep open" : "Hover to preview · Click to keep open")
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Notch island")
    }

    private var tabPicker: some View {
        HStack(spacing: 4) {
            ForEach(IslandTab.allCases) { tab in
                Button {
                    model.selectedTab = tab
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: tab.symbol).font(.system(size: 11, weight: .medium))
                        Text(tab.rawValue).font(.system(size: 11, weight: .medium))
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 30)
                    .background(model.selectedTab == tab ? Color.white.opacity(0.09) : .clear, in: RoundedRectangle(cornerRadius: 9))
                    .foregroundStyle(model.selectedTab == tab ? .white : muted)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(model.selectedTab == tab ? .isSelected : [])
            }
        }
        .padding(3)
        .background(.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 12))
    }

    private var musicContent: some View {
        VStack(spacing: 17) {
            HStack(spacing: 14) {
                AlbumArtwork().frame(width: 62, height: 62)
                    .clipShape(RoundedRectangle(cornerRadius: 13))
                VStack(alignment: .leading, spacing: 5) {
                    Text(model.track.title).font(.system(size: 17, weight: .semibold)).lineLimit(1)
                    Text(model.track.artist).font(.system(size: 12)).foregroundStyle(muted).lineLimit(1)
                    HStack(spacing: 4) {
                        Image(systemName: "hifispeaker.fill").font(.system(size: 8))
                        Text("Demo player").font(.system(size: 9, weight: .medium))
                    }.foregroundStyle(accent.opacity(0.8)).padding(.top, 1)
                }
                Spacer(minLength: 0)
                AudioBars(isPlaying: model.isPlaying, reduceMotion: reduceMotion).frame(width: 25, height: 23)
            }

            VStack(spacing: 5) {
                Slider(value: $model.playback, in: 0...model.track.duration)
                    .tint(.white).controlSize(.mini)
                    .accessibilityLabel("Playback position")
                HStack {
                    Text(model.playbackTime)
                    Spacer()
                    Text(model.remainingTime)
                }.font(.system(size: 9, design: .monospaced)).foregroundStyle(muted)
            }

            HStack(spacing: 27) {
                Image(systemName: "speaker.fill").font(.system(size: 10)).foregroundStyle(muted)
                Slider(value: $model.volume).tint(.white.opacity(0.6)).controlSize(.mini)
                    .frame(width: 60).accessibilityLabel("Demo volume")
                Spacer(minLength: 0)
                IslandIconButton(symbol: "backward.fill", label: "Previous demo track", size: 17) { model.skipTrack(-1) }
                IslandIconButton(symbol: model.isPlaying ? "pause.fill" : "play.fill", label: model.isPlaying ? "Pause demo" : "Play demo", size: 24) { model.togglePlayback() }
                IslandIconButton(symbol: "forward.fill", label: "Next demo track", size: 17) { model.skipTrack(1) }
                Spacer(minLength: 0)
            }
        }
    }

    private var focusContent: some View {
        HStack(spacing: 26) {
            ZStack {
                Circle().stroke(.white.opacity(0.08), lineWidth: 5)
                Circle().trim(from: 0, to: model.countdown.progress)
                    .stroke(accent, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 6) {
                    Text(model.focusTime).font(.system(size: 30, weight: .light, design: .rounded)).monospacedDigit()
                    Text(model.countdown.isRunning ? "STAY WITH IT" : "YOUR TIME").font(.system(size: 7, weight: .semibold)).tracking(2).foregroundStyle(muted)
                }
            }.frame(width: 135, height: 135)

            VStack(alignment: .leading, spacing: 12) {
                Text("A little room\nto focus.").font(.system(size: 19, weight: .medium)).lineSpacing(2)
                HStack(spacing: 6) {
                    ForEach([15, 25, 45], id: \.self) { minutes in
                        Button("\(minutes)m") { model.countdown.reset(minutes: minutes) }
                            .font(.system(size: 10, weight: .medium))
                            .buttonStyle(.plain)
                            .padding(.horizontal, 9).padding(.vertical, 6)
                            .background(model.countdown.duration == Double(minutes * 60) ? accent.opacity(0.16) : .white.opacity(0.06), in: Capsule())
                            .foregroundStyle(model.countdown.duration == Double(minutes * 60) ? accent : muted)
                            .help("Reset to \(minutes) minutes")
                    }
                }
                HStack(spacing: 12) {
                    Button(model.countdown.isRunning ? "Pause" : "Start focus") { model.countdown.toggle(at: Date()) }
                        .font(.system(size: 11, weight: .semibold))
                        .buttonStyle(.plain).padding(.horizontal, 16).padding(.vertical, 9)
                        .background(accent, in: Capsule()).foregroundStyle(.black)
                    IslandIconButton(symbol: "arrow.counterclockwise", label: "Reset focus timer", tint: muted) { model.countdown.reset() }
                }
            }
        }
    }

    private var powerContent: some View {
        HStack(spacing: 25) {
            ZStack {
                RoundedRectangle(cornerRadius: 23).fill(accent.opacity(0.07))
                VStack(spacing: 7) {
                    Image(systemName: model.isCharging ? "battery.100percent.bolt" : "battery.75percent")
                        .font(.system(size: 35, weight: .light)).foregroundStyle(accent)
                    Text("\(Int(model.battery))%").font(.system(size: 29, weight: .light, design: .rounded)).monospacedDigit()
                }
            }.frame(width: 135, height: 135)
            VStack(alignment: .leading, spacing: 10) {
                Text(model.isCharging ? "All powered up." : "On the move.")
                    .font(.system(size: 19, weight: .medium))
                Text(model.isCharging ? "Connected to power\nReady for your next idea." : "Running on battery\nA little freedom to roam.")
                    .font(.system(size: 11)).foregroundStyle(muted).lineSpacing(4)
                Button {
                    model.toggleCharging()
                } label: {
                    Label(model.isCharging ? "Simulate unplug" : "Simulate charging", systemImage: "bolt.fill")
                        .font(.system(size: 10, weight: .medium))
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(.white.opacity(0.08), in: Capsule())
                }.buttonStyle(.plain)
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 5) {
            if let message = model.statusMessage {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(accent)
                Text(message).lineLimit(1)
            } else {
                Circle().fill(accent.opacity(0.7)).frame(width: 4, height: 4)
                Text("PROTOTYPE").tracking(1.5)
                Text("·  Simulated data").foregroundStyle(.white.opacity(0.23))
                Spacer()
                Text(model.isPinned ? "Pinned open" : "Hover to explore")
            }
        }
        .font(.system(size: 8, weight: .medium))
        .foregroundStyle(muted)
        .frame(height: 16)
        .padding(.top, 5)
        .overlay(alignment: .top) { Rectangle().fill(.white.opacity(0.07)).frame(height: 0.5) }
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
