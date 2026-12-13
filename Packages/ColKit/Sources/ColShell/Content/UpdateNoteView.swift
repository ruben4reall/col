import AppKit
import Observation
import SwiftUI

/// The newer version the island is announcing, and what its two buttons do.
@MainActor
@Observable
final class UpdateNote {
    static let shared = UpdateNote()

    var version = ""
    @ObservationIgnored var install: () -> Void = {}
    @ObservationIgnored var later: () -> Void = {}
}

/// What the island says when a newer Col is ready: the app has no Dock icon to carry a badge, and a window behind
/// the others is easily missed. Installing opens the updater, with what the version brings.
struct UpdateNoteView: View {
    let note: UpdateNote

    var body: some View {
        HStack(spacing: 16) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 64, height: 64)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text("Col \(note.version) is available", bundle: .module)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text("Col installs it in a moment, then opens again by itself.", bundle: .module)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            VStack(spacing: 6) {
                button("Install…", fill: .white, text: .black, action: note.install)
                button("Later", fill: Theme.raisedFill, text: .white, action: note.later)
            }
            .fixedSize()
        }
        .padding(.horizontal, 8)
        .frame(maxHeight: .infinity)
    }

    private func button(_ title: LocalizedStringKey, fill: Color, text: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title, bundle: .module)
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(1)
                .padding(.horizontal, 14)
                .frame(maxWidth: .infinity)
                .frame(height: 28)
                .background(Capsule().fill(fill))
                .foregroundStyle(text)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}
