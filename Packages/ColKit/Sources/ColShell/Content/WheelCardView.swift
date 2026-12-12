import ColCore
import SwiftUI
import WheelEngine

/// The wheel in the open island: a petal at work, with the way to stop it, then what it made, to drag on from here.
struct WheelCardView: View {
    let wheel: FileWheel

    var body: some View {
        ZStack {
            if let work = wheel.work.first {
                WheelWorkView(work: work, waiting: wheel.work.count - 1, tools: wheel.toolsFraction, cancel: wheel.cancel)
                    .transition(.opacity)
            } else if let outcome = wheel.outcome {
                if outcome.files.isEmpty {
                    WheelProblemView(title: outcome.title, message: outcome.problem ?? "")
                        .transition(.opacity)
                } else {
                    WheelResultView(outcome: outcome, wheel: wheel)
                        .id(outcome.id)
                        .transition(.opacity)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.easeOut(duration: 0.25), value: wheel.work.first?.id)
    }
}

private struct WheelWorkView: View {
    let work: FileWheel.Work
    let waiting: Int
    let tools: Double?
    let cancel: () -> Void

    var body: some View {
        let fraction = tools ?? work.fraction
        HStack(spacing: 16) {
            ZStack {
                Circle().stroke(Theme.fill, lineWidth: 4)
                Circle()
                    .trim(from: 0, to: max(0.02, fraction))
                    .stroke(Theme.accent, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 0.2), value: fraction)
                Image(systemName: tools != nil ? "arrow.down" : work.job.symbol ?? "arrow.triangle.2.circlepath")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .frame(width: 58, height: 58)
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: work.job.title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Group {
                    if tools != nil {
                        Text("Getting the sound and video tools, this once", bundle: .module)
                    } else if waiting > 0 {
                        Text("\(work.job.subject), \(waiting) more waiting", bundle: .module)
                    } else {
                        Text(verbatim: work.job.subject)
                    }
                }
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Theme.secondaryText)
                .lineLimit(2)
                .truncationMode(.middle)
            }
            Spacer(minLength: 8)
            WheelCardButton(symbol: "xmark", title: Text("Cancel", bundle: .module), action: cancel)
        }
        .accessibilityElement(children: .contain)
    }
}

private struct WheelResultView: View {
    let outcome: FileWheel.Outcome
    let wheel: FileWheel
    @State private var arrived = false

    var body: some View {
        HStack(spacing: 16) {
            FileDragHandle(files: outcome.isUndone ? [] : outcome.files, pictures: outcome.pictures) {
                FileStack(files: outcome.files, pictures: outcome.pictures)
            }
            .frame(width: 84, height: 78)
            .scaleEffect(arrived ? 1 : 0.6)
            .opacity(outcome.isUndone ? 0.3 : 1)
            .help(Text("Drag it wherever you like", bundle: .module))
            .accessibilityLabel(Text(verbatim: name))
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: name)
                    .font(.system(size: 14.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .truncationMode(.middle)
                Group {
                    if outcome.isUndone {
                        Text("In the Trash", bundle: .module)
                    } else if let problem = outcome.problem {
                        Text(verbatim: problem).foregroundStyle(.orange)
                    } else if let weight {
                        Text(verbatim: weight)
                    }
                }
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Theme.secondaryText)
                .lineLimit(2)
            }
            Spacer(minLength: 8)
            if !outcome.isUndone {
                HStack(spacing: 8) {
                    WheelCardButton(symbol: "folder", title: Text("Show in Finder", bundle: .module), action: wheel.reveal)
                    WheelCardButton(symbol: "tray.and.arrow.down", title: Text("Keep on the shelf", bundle: .module), action: wheel.shelve)
                    WheelCardButton(symbol: "arrow.uturn.backward", title: Text("Undo: move it to the Trash", bundle: .module), action: wheel.undo)
                }
            }
        }
        .onAppear { withAnimation(.spring(duration: 0.5, bounce: 0.35)) { arrived = true } }
    }

    private var name: String {
        outcome.files.count == 1 ? outcome.files[0].lastPathComponent : String(localized: "\(outcome.files.count) files", bundle: .module)
    }

    /// "2.2 MB, then 640 KB" when the two compare, else what it weighs.
    private var weight: String? {
        func text(_ bytes: Int64) -> String { ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file) }
        guard let after = outcome.after else { return nil }
        guard let before = outcome.before, before != after else { return text(after) }
        return "\(text(before)) → \(text(after))"
    }
}

/// The files made, the first in front, the others fanned behind it.
private struct FileStack: View {
    let files: [URL]
    let pictures: [URL: NSImage]

    var body: some View {
        ZStack {
            ForEach(Array(files.prefix(3).enumerated().reversed()), id: \.element) { index, file in
                Image(nsImage: pictures[file] ?? NSWorkspace.shared.icon(forFile: file.path))
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 68, height: 68)
                    .shadow(color: .black.opacity(0.45), radius: 4, y: 2)
                    .rotationEffect(.degrees(Double(index) * 7))
                    .offset(x: CGFloat(index) * 5)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct WheelProblemView: View {
    let title: String
    let message: String

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 30, weight: .medium))
                .foregroundStyle(.orange)
                .frame(width: 58)
            VStack(alignment: .leading, spacing: 3) {
                Group {
                    if title.isEmpty { Text("That did not work", bundle: .module) } else { Text(verbatim: title) }
                }
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
                Text(verbatim: message)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.secondaryText)
                    .lineLimit(4)
                    .textSelection(.enabled)
            }
            Spacer(minLength: 0)
        }
    }
}

private struct WheelCardButton: View {
    let symbol: String
    let title: Text
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(Circle().fill(hovering ? Theme.raisedFill : Theme.fill))
        }
        .buttonStyle(PressableStyle())
        .onHover { hovering = $0 }
        .help(title)
        .accessibilityLabel(title)
    }
}
