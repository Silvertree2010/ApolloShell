import ApolloShellCore
import SwiftUI

enum EditText {
    static let hint = String(localized: "Drag to move, − to remove, click for options")
}

struct EditMinus: View {
    let help: String
    var size: CGFloat = 20
    var inset = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "minus")
                .font(.system(size: size * 0.5, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: size, height: size)
                .background(Color.red, in: .circle)
                .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .offset(x: inset ? 2 : -size / 2, y: inset ? 2 : -size / 2)
        .help(help)
        .accessibilityLabel(help)
    }
}

struct EditPlusLabel: View {
    var body: some View {
        Image(systemName: "plus")
            .font(.system(size: 15, weight: .semibold))
            .frame(width: 34, height: 34)
            .background(.thinMaterial, in: .circle)
            .contentShape(Circle())
    }
}

struct EditAddMenu<Items: View>: View {
    let help: String
    @ViewBuilder let items: () -> Items

    var body: some View {
        Menu(content: items) { EditPlusLabel() }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
            .help(help)
            .accessibilityLabel(help)
    }
}

struct EditToolbarShell<Leading: View>: View {
    let confirming: Bool
    let cancel: () -> Void
    let done: () -> Void
    let keep: () -> Void
    @ViewBuilder let leading: () -> Leading
    @Environment(\.shellStyle) private var style

    var body: some View {
        Group {
            if confirming {
                HStack(spacing: 14) {
                    Text("Discard changes?")
                        .font(.callout.weight(.medium))
                    Button("Keep Editing", action: keep)
                        .buttonStyle(.bordered)
                    Button("Discard", role: .destructive, action: cancel)
                        .buttonStyle(.borderedProminent)
                        .tint(.red)
                }
            } else {
                HStack(spacing: 14) {
                    leading()
                    Divider().frame(height: 18)
                    Text(EditText.hint)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize()
                    Divider().frame(height: 18)
                    Button("Cancel", action: cancel)
                        .buttonStyle(.bordered)
                    Button("Done", action: done)
                        .buttonStyle(.borderedProminent)
                        .tint(style.accent)
                }
            }
        }
        .controlSize(.regular)
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .fixedSize()
        .animation(.easeOut(duration: 0.15), value: confirming)
    }
}
