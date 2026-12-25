import ApolloShellCore
import SwiftUI

struct UtilitiesEditorGlyphTile: View {
    let icon: UtilitiesToggleItem.Icon
    let tint: Color
    var size: CGFloat = 24

    var body: some View {
        if case .app = icon {
            UtilitiesToggleGlyph(icon: icon, scale: size / 28)
                .frame(width: size, height: size)
                .accessibilityHidden(true)
        } else {
            RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                .fill(tint.gradient)
                .frame(width: size, height: size)
                .overlay {
                    UtilitiesToggleGlyph(icon: icon, scale: size / 34)
                        .foregroundStyle(.white)
                }
                .accessibilityHidden(true)
        }
    }
}
