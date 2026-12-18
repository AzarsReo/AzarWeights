import SwiftUI

/// Rep-range composition as readable set counts (not a time-series bar chart).
/// Purpose: compare how many sets land in strength / hypertrophy / endurance ranges.
struct RepRangeChart: View {
    var metrics: [ProgressCalculator.SessionMetrics] = []

    private struct Bucket: Identifiable {
        let id: String
        let title: String
        let rangeLabel: String
        let sets: Int
        let tint: Color
        let symbol: String
    }

    private var strengthSets: Int { metrics.reduce(0) { $0 + $1.strengthSets } }
    private var hypertrophySets: Int { metrics.reduce(0) { $0 + $1.hypertrophySets } }
    private var enduranceSets: Int { metrics.reduce(0) { $0 + $1.enduranceSets } }
    private var totalSets: Int { strengthSets + hypertrophySets + enduranceSets }

    private var buckets: [Bucket] {
        [
            Bucket(
                id: "strength",
                title: "Strength",
                rangeLabel: "1–5 reps",
                sets: strengthSets,
                tint: GymChartPalette.magenta,
                symbol: "flame.fill"
            ),
            Bucket(
                id: "hypertrophy",
                title: "Hypertrophy",
                rangeLabel: "6–12 reps",
                sets: hypertrophySets,
                tint: GymChartPalette.blue,
                symbol: "figure.strengthtraining.traditional"
            ),
            Bucket(
                id: "endurance",
                title: "Endurance",
                rangeLabel: "13+ reps",
                sets: enduranceSets,
                tint: GymChartPalette.orange,
                symbol: "heart.fill"
            )
        ]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Rep Range")
                .font(.title3.bold())
            Text(
                totalSets == 0
                    ? "Logged working sets by rep range."
                    : "\(totalSets) working set\(totalSets == 1 ? "" : "s") across these sessions — counts by rep range."
            )
            .font(.caption)
            .foregroundStyle(.secondary)

            if metrics.isEmpty || totalSets == 0 {
                emptyState
            } else {
                if totalSets > 0 {
                    compositionStrip
                }

                HStack(alignment: .top, spacing: 8) {
                    ForEach(buckets) { bucket in
                        bucketCard(bucket)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(accessibilitySummary)
            }
        }
    }

    private var compositionStrip: some View {
        GeometryReader { geo in
            let parts = buckets.filter { $0.sets > 0 }
            let gaps = CGFloat(max(parts.count - 1, 0)) * 2
            let usable = max(geo.size.width - gaps, 1)
            HStack(spacing: 2) {
                ForEach(parts) { bucket in
                    Capsule()
                        .fill(bucket.tint)
                        .frame(width: max(4, usable * CGFloat(bucket.sets) / CGFloat(totalSets)))
                }
            }
        }
        .frame(height: 8)
        .accessibilityHidden(true)
    }

    private func bucketCard(_ bucket: Bucket) -> some View {
        let share = totalSets > 0 ? Int((Double(bucket.sets) / Double(totalSets) * 100).rounded()) : 0
        return VStack(spacing: 8) {
            Image(systemName: bucket.symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(bucket.tint)
                .frame(width: 32, height: 32)
                .background(bucket.tint.opacity(0.16), in: Circle())
                .accessibilityHidden(true)

            Text("\(bucket.sets)")
                .font(.title2.monospacedDigit().weight(.bold))
                .foregroundStyle(.primary)

            Text("sets")
                .font(.caption2)
                .foregroundStyle(.secondary)

            VStack(spacing: 2) {
                Text(bucket.title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Text(bucket.rangeLabel)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Text("\(share)%")
                    .font(.caption2.monospacedDigit().weight(.medium))
                    .foregroundStyle(bucket.tint)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .padding(.horizontal, 4)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(GymTheme.cardElevated)
                .overlay {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(bucket.tint.opacity(0.3), lineWidth: 1)
                }
        )
    }

    private var accessibilitySummary: String {
        "Rep range. \(strengthSets) strength sets at 1 to 5 reps, \(hypertrophySets) hypertrophy at 6 to 12, \(enduranceSets) endurance at 13 plus. \(totalSets) sets total."
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "number.circle")
                .font(.title2)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text("No rep data yet")
                .font(.headline)
            Text("Log working sets to see how many land in 1–5, 6–12, and 13+.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, minHeight: 120)
    }
}

#Preview {
    RepRangeChart()
        .padding(16)
        .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16))
        .padding()
        .background(GymTheme.background)
        .preferredColorScheme(.dark)
}
