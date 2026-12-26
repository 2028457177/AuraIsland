import SwiftUI

/// Compact charge level for the menu-bar wings. The adjacent text supplies the percentage.
struct BatteryGauge: View {
    let fraction: Double
    let accent: Color
    let charging: Bool

    var body: some View {
        HStack(spacing: 1) {
            RoundedRectangle(cornerRadius: 3)
                .strokeBorder(accent.opacity(0.70), lineWidth: 0.9)
                .frame(width: 20, height: 10.5)
                .overlay(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 1.6)
                        .fill(accent)
                        .frame(width: 16 * fraction, height: 6.5)
                        .padding(.leading, 2)
                }
                .overlay {
                    if charging {
                        Image(systemName: "bolt.fill")
                            .font(.system(size: 8, weight: .heavy))
                            .foregroundStyle(fraction >= 0.5 ? Color.black : Color.white)
                            .shadow(color: .black.opacity(0.3), radius: 0.6)
                    }
                }
            Capsule()
                .fill(accent.opacity(0.73))
                .frame(width: 1.4, height: 4)
        }
        .fixedSize()
        .accessibilityHidden(true)
    }
}
