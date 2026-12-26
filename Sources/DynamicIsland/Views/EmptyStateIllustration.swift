import SwiftUI

/// Paper objects for empty lists. Movement is limited to pointer entry and exit.
struct EmptyStateIllustration: View {
    enum Subject { case files, tasks, complete }
    let subject: Subject
    let theme: IslandTheme
    var highlighted = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if subject == .files {
                fileCard("doc.text.fill", tint: theme.primaryAccent)
                    .rotationEffect(.degrees(highlighted ? -24 : -15))
                    .offset(x: highlighted ? -32 : -24, y: 3)
                fileCard("waveform", tint: theme.secondaryAccent)
                    .rotationEffect(.degrees(highlighted ? 24 : 15))
                    .offset(x: highlighted ? 32 : 24, y: 3)
                fileCard("photo.fill", tint: theme.tertiaryAccent)
                    .offset(y: highlighted ? -6 : -2)
            } else {
                note
                    .rotationEffect(.degrees(highlighted ? 0 : -9))
                Image(systemName: subject == .complete ? "checkmark" : "plus")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(theme.primaryButtonForeground)
                    .frame(width: 22, height: 22)
                    .background(theme.primaryButtonGradient, in: Circle())
                    .shadow(color: .black.opacity(0.35), radius: 3, y: 2)
                    .offset(x: 19, y: 12)
            }
        }
        .frame(width: 110, height: 60)
        .background {
            RadialGradient(colors: [theme.primaryAccent.opacity(0.21), .clear],
                           center: .center, startRadius: 6, endRadius: 61)
                .padding(-30)
        }
        .animation(reduceMotion ? nil : IslandPhysics.microSpring, value: highlighted)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func fileCard(_ icon: String, tint: Color) -> some View {
        let shape = RoundedRectangle(cornerRadius: 7 * theme.cardRadiusScale)
        return Image(systemName: icon)
            .font(.system(size: 16, weight: .medium))
            .foregroundStyle(tint)
            .frame(width: 35, height: 43)
            .background {
                shape.fill(theme.bodyDeepColor)
                shape.fill(LinearGradient(colors: [tint.opacity(0.51), theme.deepAccent.opacity(0.32)],
                                           startPoint: .topLeading, endPoint: .bottomTrailing))
                shape.strokeBorder(tint.opacity(0.55), lineWidth: 0.7)
            }
            .shadow(color: .black.opacity(0.36), radius: 3, y: 3)
    }

    private var note: some View {
        VStack(alignment: .leading, spacing: 5) {
            ForEach(0..<3, id: \.self) { row in
                HStack(spacing: 3) {
                    Image(systemName: subject == .complete || row == 0 ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 6.5, weight: .bold))
                    Capsule().frame(width: row == 2 ? 9 : 17, height: 2)
                }
            }
        }
        .foregroundStyle(theme.bodyDeepColor.opacity(0.80))
        .frame(width: 39, height: 46)
        .background(theme.primaryButtonGradient, in: RoundedRectangle(cornerRadius: 7 * theme.cardRadiusScale))
        .overlay(alignment: .top) {
            Capsule().fill(theme.deepAccent).frame(width: 17, height: 5).offset(y: -2)
        }
        .shadow(color: .black.opacity(0.3), radius: 4, y: 2)
    }
}
