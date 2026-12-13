import SwiftUI

/// Lift status composition: rising / flat / dipping — icon + label + count (not color alone).
struct LiftTrendBreakdown: View {
    var rising: Int
    var flat: Int
    var dipping: Int

    private var total: Int { max(rising + flat + dipping, 0) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Lift trends")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)

            if total > 0 {
                compositionBar
            }

            HStack(spacing: 8) {
                trendCell(
                    count: rising,
                    title: "Rising",
                    systemImage: "arrow.up",
                    tint: GymTheme.statusColor(.gettingStronger)
                )
                trendCell(
                    count: flat,
                    title: "Flat",
                    systemImage: "equal",
                    tint: GymTheme.statusColor(.plateauing)
                )
                trendCell(
                    count: dipping,
                    title: "Dipping",
                    systemImage: "arrow.down",
                    tint: GymTheme.statusColor(.takingADip)
                )
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "Lift trends. \(rising) rising, \(flat) flat, \(dipping) dipping."
        )
    }

    /// Part-to-whole of tracked lifts (composition). Labels below carry meaning without color alone.
    private var compositionBar: some View {
        let parts: [(Int, Color)] = [
            (rising, GymTheme.statusColor(.gettingStronger)),
            (flat, GymTheme.statusColor(.plateauing)),
            (dipping, GymTheme.statusColor(.takingADip))
        ].filter { $0.0 > 0 }

        return GeometryReader { geo in
            let gaps = CGFloat(max(parts.count - 1, 0)) * 2
            let usable = max(geo.size.width - gaps, 1)
            HStack(spacing: 2) {
                ForEach(Array(parts.enumerated()), id: \.offset) { _, part in
                    Capsule()
                        .fill(part.1)
                        .frame(width: max(4, usable * CGFloat(part.0) / CGFloat(total)))
                }
            }
        }
        .frame(height: 8)
        .accessibilityHidden(true)
    }

    private func trendCell(
        count: Int,
        title: String,
        systemImage: String,
        tint: Color
    ) -> some View {
        VStack(spacing: 8) {
            ZStack {
                Circle()
                    .fill(tint.opacity(0.18))
                    .frame(width: 36, height: 36)
                Image(systemName: systemImage)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(tint)
            }

            Text("\(count)")
                .font(.title3.monospacedDigit().weight(.semibold))
                .foregroundStyle(.primary)

            Text(title)
                .font(.caption2.weight(.medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .padding(.horizontal, 4)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(GymTheme.cardElevated)
                .overlay {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(tint.opacity(0.28), lineWidth: 1)
                }
        )
    }
}

#Preview {
    LiftTrendBreakdown(rising: 6, flat: 14, dipping: 2)
        .padding()
        .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16))
        .padding()
        .background(GymTheme.background)
        .preferredColorScheme(.dark)
}
