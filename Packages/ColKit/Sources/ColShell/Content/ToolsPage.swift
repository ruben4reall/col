@preconcurrency import AVFoundation
import ColCore
import SwiftUI

/// Small tools: a timer or a Pomodoro, a colour picker, and a mirror.
struct ToolsPage: View {
    let timer: TimerModel
    let picker: ColorPickerModel
    let mirror: MirrorModel
    let awake: KeepAwake
    let pomodoro: PomodoroModel

    var body: some View {
        HStack(spacing: 10) {
            TimerCard(timer: timer, pomodoro: pomodoro)
                .frame(maxWidth: .infinity)
            // The three one-touch tools share one width and one face: a round icon, its name below.
            // Narrow enough to leave the timer's durations room to breathe.
            ColorCard(picker: picker)
                .frame(width: 78)
            MirrorCard(mirror: mirror)
                .frame(width: 78)
            AwakeCard(awake: awake)
                .frame(width: 78)
        }
    }
}

/// Keeps the Mac awake, like caffeinate.
private struct AwakeCard: View {
    let awake: KeepAwake

    var body: some View {
        Button { awake.toggle() } label: {
            ToolFace(
                symbol: awake.isOn ? "cup.and.saucer.fill" : "cup.and.saucer",
                title: Text(awake.isOn ? "Awake" : "Keep awake", bundle: .module),
                disc: awake.isOn ? Theme.accent.opacity(0.3) : Theme.raisedFill,
                glyph: awake.isOn ? Theme.accent : .white
            )
            .symbolEffect(.bounce, value: awake.isOn)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                    .fill(awake.isOn ? Theme.accent.opacity(0.14) : Theme.fill)
                    .strokeBorder(awake.isOn ? Theme.accent.opacity(0.4) : .clear, lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .animation(.spring(duration: 0.3, bounce: 0.3), value: awake.isOn)
    }
}

/// The face of a one-touch tool: its symbol on a round disc, its name below in two lines at most.
private struct ToolFace: View {
    static let titleHeight: CGFloat = 30
    let symbol: String
    let title: Text
    var disc: Color = Theme.raisedFill
    var glyph: Color = .white

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(glyph)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 38, height: 38)
                .background(Circle().fill(disc))
            title
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
                // Room for two lines whatever the name, so the discs of the three tools line up.
                .frame(height: ToolFace.titleHeight, alignment: .top)
        }
        .padding(.horizontal, 6)
    }
}

private struct Card<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous).fill(Theme.fill))
    }
}

private struct TimerCard: View {
    let timer: TimerModel
    let pomodoro: PomodoroModel
    /// The card's other face: "timer" or "pomodoro", kept between openings.
    @AppStorage("toolsTimerFace") private var face = "timer"

    /// What runs shows; when both or neither run, the face chosen last.
    private var showsPomodoro: Bool {
        guard Preferences.showsPomodoro else { return false }
        if pomodoro.session != nil, timer.countdown == nil { return true }
        if timer.countdown != nil, pomodoro.session == nil { return false }
        return face == "pomodoro"
    }

    var body: some View {
        Card {
            if showsPomodoro {
                PomodoroCard(pomodoro: pomodoro, header: AnyView(faces))
            } else if let countdown = timer.countdown {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    HStack(spacing: 14) {
                        ZStack {
                            Circle().stroke(RGBA.orange.color.opacity(0.2), lineWidth: 5)
                            Circle()
                                .trim(from: 0, to: countdown.fraction(at: context.date))
                                .stroke(RGBA.orange.color, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                                .animation(.linear(duration: 1), value: countdown.fraction(at: context.date))
                        }
                        .frame(width: 50, height: 50)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(Countdown.format(countdown.remaining(at: context.date)))
                                .font(.system(size: 26, weight: .semibold, design: .rounded).monospacedDigit())
                                .foregroundStyle(.white)
                                .contentTransition(.numericText(countsDown: true))
                            HStack(spacing: 8) {
                                SmallButton(symbol: countdown.isPaused ? "play.fill" : "pause.fill") { timer.togglePause() }
                                SmallButton(symbol: "xmark") { timer.cancel() }
                            }
                        }
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    faces
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 2), spacing: 6) {
                        ForEach(TimerModel.presets, id: \.self) { minutes in
                            DurationChip(minutes: minutes) { timer.start(minutes: minutes) }
                        }
                    }
                }
                .padding(10)
            }
        }
    }
}

extension TimerCard {
    /// Timer and Pomodoro, side by side at the top of the card: the one on show is bright. Pomodoro only while it is
    /// on in the settings.
    /// Their names while both fit; in a narrow card (the Small island), their symbols, rather than words cut short.
    @ViewBuilder var faces: some View {
        Group {
            if Preferences.showsPomodoro {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) {
                        faceButton("timer", symbol: nil, title: Text("Timer", bundle: .module))
                        faceButton("pomodoro", symbol: nil, title: Text("Pomodoro", bundle: .module))
                    }
                    HStack(spacing: 14) {
                        faceButton("timer", symbol: "timer", title: Text("Timer", bundle: .module))
                        faceButton("pomodoro", symbol: "brain.head.profile.fill", title: Text("Pomodoro", bundle: .module))
                    }
                }
            } else {
                ViewThatFits(in: .horizontal) {
                    Label { Text("Timer", bundle: .module) } icon: { Image(systemName: "timer") }
                    Image(systemName: "timer")
                }
                .foregroundStyle(Theme.secondaryText)
            }
        }
        .font(.system(size: 11, weight: .semibold))
    }

    private func faceButton(_ id: String, symbol: String?, title: Text) -> some View {
        let selected = (id == "pomodoro") == showsPomodoro
        return Button {
            withAnimation(.easeOut(duration: 0.2)) { face = id }
        } label: {
            Group {
                if let symbol {
                    Image(systemName: symbol).font(.system(size: 12, weight: .semibold))
                } else {
                    title.fixedSize()
                }
            }
            .foregroundStyle(selected ? Color.white : Theme.tertiaryText)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .help(title)
        .accessibilityLabel(title)
    }
}

/// A duration to start: its figure and unit kept clear of the capsule's ends, brighter under the pointer.
private struct DurationChip: View {
    let minutes: Int
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Text("\(minutes) min", bundle: .module)
                .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity)
                .frame(height: 24)
                .background(Capsule().fill(hovering ? Color.white.opacity(0.22) : Theme.raisedFill))
                .contentShape(Capsule())
        }
        .buttonStyle(PressableStyle())
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.12), value: hovering)
    }
}

private struct SmallButton: View {
    let symbol: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 10.5, weight: .bold))
                .foregroundStyle(.white)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 30, height: 22)
                .background(Capsule().fill(Theme.raisedFill))
        }
        .buttonStyle(PressableStyle())
    }
}

private struct ColorCard: View {
    let picker: ColorPickerModel

    var body: some View {
        Card {
            VStack(spacing: 8) {
                // The same face as the other tools; once a colour is picked, the disc wears it and its code replaces
                // the name.
                Button { picker.pick() } label: {
                    Image(systemName: "eyedropper.halffull")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.4), radius: 2)
                        .frame(width: 38, height: 38)
                        .background(Circle().fill(picker.colors.first.map(Color.init(nsColor:)) ?? Theme.raisedFill))
                }
                .buttonStyle(PressableStyle())
                VStack(spacing: 5) {
                    if let color = picker.colors.first {
                        Text(ColorPickerModel.hex(of: color))
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundStyle(picker.copied == color ? Theme.accent : .white)
                    } else {
                        Text("Pick a colour", bundle: .module)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .minimumScaleFactor(0.85)
                            .padding(.horizontal, 6)
                    }
                    if picker.colors.count > 1 {
                        HStack(spacing: 4) {
                            ForEach(Array(picker.colors.dropFirst().enumerated()), id: \.offset) { _, color in
                                Button { picker.copy(color) } label: {
                                    Circle().fill(Color(nsColor: color)).frame(width: 12, height: 12)
                                }
                                .buttonStyle(PressableStyle())
                            }
                        }
                        .frame(height: 12)
                    }
                }
                // The same room as the other tools' names, so the discs line up.
                .frame(height: ToolFace.titleHeight, alignment: .top)
            }
        }
    }
}

private struct MirrorCard: View {
    let mirror: MirrorModel

    var body: some View {
        Card {
            if mirror.isRunning {
                CameraPreview(session: mirror.session)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
                    .onTapGesture { mirror.stop() }
                    .onDisappear { mirror.stop() }
            } else {
                Button { mirror.start() } label: {
                    ToolFace(
                        symbol: mirror.denied ? "video.slash.fill" : "person.crop.square.fill",
                        title: Text(mirror.denied ? "Camera access is off" : "Mirror", bundle: .module)
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressableStyle())
            }
        }
    }
}

/// A mirrored camera preview, drawn by AVFoundation's own layer.
private struct CameraPreview: NSViewRepresentable {
    let session: AVCaptureSession

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        view.wantsLayer = true
        let preview = AVCaptureVideoPreviewLayer(session: session)
        preview.videoGravity = .resizeAspectFill
        preview.connection?.automaticallyAdjustsVideoMirroring = false
        preview.connection?.isVideoMirrored = true
        preview.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        view.layer = preview
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}
