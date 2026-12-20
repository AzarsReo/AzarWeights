import SwiftUI

/// Lift status composition: rising / flat / dipping — icon + label + count (not color alone).
struct LiftTrendBreakdown: View {
    var rising: Int
    var flat: Int
    var dipping: Int
    var takeaway: String? = nil

    private var total: Int { max(rising + flat + dipping, 0) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Where are your lifts trending?")
                .font(.title3.bold())
            Text("Counts of tracked lifts by recent e1RM direction. Icons and words carry the status, not color alone.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if total > 0 {
                compositionBar
            }

            VStack(alignment: .leading, spacing: 0) {
                trendRow(
                    count: rising,
                    title: "Rising",
                    systemImage: "arrow.up",
                    tint: GymChartPalette.primary
                )
                trendRow(
                    count: flat,
                    title: "Flat",
                    systemImage: "equal",
                    tint: GymChartPalette.yellow
                )
                trendRow(
                    count: dipping,
                    title: "Dipping",
                    systemImage: "arrow.down",
                    tint: GymChartPalette.magenta
                )
            }

            Text(takeaway ?? defaultTakeaway)
                .font(.subheadline.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "Lift trends. \(rising) rising, \(flat) flat, \(dipping) dipping. \(takeaway ?? defaultTakeaway)"
        )
    }

    /// Part-to-whole of tracked lifts (composition). Labels below carry meaning without color alone.
    private var compositionBar: some View {
        let parts: [(Int, Color)] = [
            (rising, GymChartPalette.primary),
            (flat, GymChartPalette.yellow),
            (dipping, GymChartPalette.magenta)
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

    private func trendRow(
        count: Int,
        title: String,
        systemImage: String,
        tint: Color
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(tint)
                .frame(width: 28, height: 28)
                .background(tint.opacity(0.16), in: Circle())
                .accessibilityHidden(true)
            Text(title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.primary)
            Spacer(minLength: 8)
            Text("\(count)")
                .font(.headline.monospacedDigit())
                .foregroundStyle(.primary)
        }
        .frame(minHeight: 44)
    }

    private var defaultTakeaway: String {
        guard total > 0 else { return "Lift trends appear after a few logged sessions." }
        return "\(rising) rising, \(flat) flat, \(dipping) dipping."
    }
}

#Preview("Lift trends") {
    LiftTrendBreakdown(
        rising: 6,
        flat: 14,
        dipping: 2,
        takeaway: "6 rising, 14 flat, 2 dipping."
    )
    .padding(16)
    .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    .padding()
    .background(GymTheme.background)
    .preferredColorScheme(.dark)
}
