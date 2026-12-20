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
            Text("Where are your working sets landing?")
                .font(.title3.bold())
            Text(
                totalSets == 0
                    ? "Logged working sets by rep range: 1–5, 6–12, and 13+."
                    : "\(totalSets) working set\(totalSets == 1 ? "" : "s") across these sessions, counted by rep range."
            )
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)

            if metrics.isEmpty || totalSets == 0 {
                emptyState
            } else {
                compositionStrip

                VStack(alignment: .leading, spacing: 0) {
                    ForEach(buckets) { bucket in
                        bucketRow(bucket)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(accessibilitySummary)

                Text(repRangeTakeaway)
                    .font(.subheadline.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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

    private func bucketRow(_ bucket: Bucket) -> some View {
        let share = totalSets > 0 ? Int((Double(bucket.sets) / Double(totalSets) * 100).rounded()) : 0
        return HStack(spacing: 12) {
            Image(systemName: bucket.symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(bucket.tint)
                .frame(width: 28, height: 28)
                .background(bucket.tint.opacity(0.16), in: Circle())
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(bucket.title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.primary)
                Text(bucket.rangeLabel)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 2) {
                Text("\(bucket.sets)")
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(.primary)
                Text("\(share)%")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .frame(minHeight: 44)
    }

    private var repRangeTakeaway: String {
        guard totalSets > 0, let top = buckets.max(by: { $0.sets < $1.sets }), top.sets > 0 else {
            return "No working sets logged yet."
        }
        return "Most working sets are \(top.title.lowercased()) (\(top.rangeLabel)): \(top.sets) of \(totalSets)."
    }

    private var accessibilitySummary: String {
        "Rep range. \(strengthSets) strength sets at 1 to 5 reps, \(hypertrophySets) hypertrophy at 6 to 12, \(enduranceSets) endurance at 13 plus. \(totalSets) sets total. \(repRangeTakeaway)"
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

#Preview("Rep range") {
    RepRangeChart(
        metrics: [
            previewRepMetric(strength: 2, hypertrophy: 6, endurance: 1),
            previewRepMetric(strength: 1, hypertrophy: 5, endurance: 0)
        ]
    )
    .padding(16)
    .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    .padding()
    .background(GymTheme.background)
    .preferredColorScheme(.dark)
}

#Preview("Rep range empty") {
    RepRangeChart()
        .padding(16)
        .background(GymTheme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .padding()
        .background(GymTheme.background)
        .preferredColorScheme(.dark)
}

private func previewRepMetric(strength: Int, hypertrophy: Int, endurance: Int) -> ProgressCalculator.SessionMetrics {
    ProgressCalculator.SessionMetrics(
        sessionExerciseID: UUID(),
        sessionID: UUID(),
        date: .now,
        peakLoad: 100,
        volumeLoad: 2400,
        estimatedOneRepMax: 120,
        strengthSets: strength,
        hypertrophySets: hypertrophy,
        enduranceSets: endurance
    )
}
