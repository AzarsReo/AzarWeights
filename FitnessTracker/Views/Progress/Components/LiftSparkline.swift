import SwiftUI
import Charts

/// Compact e1RM sparkline for lift list rows (trend at a glance).
struct LiftSparkline: View {
    var values: [Double] = []
    var accessibilityName: String = "Lift"
    var scoresByReps: Bool = false

    var body: some View {
        Group {
            if values.count >= 2 {
                Chart(Array(values.enumerated()), id: \.offset) { index, value in
                    LineMark(
                        x: .value("Session", index),
                        y: .value("e1RM", value)
                    )
                    .interpolationMethod(.linear)
                    .foregroundStyle(GymChartPalette.primary)
                    .lineStyle(StrokeStyle(lineWidth: 2))
                }
                .chartXAxis(.hidden)
                .chartYAxis(.hidden)
                .chartLegend(.hidden)
            } else {
                Capsule()
                    .fill(GymChartPalette.grid)
                    .frame(height: 2)
            }
        }
        .frame(width: 72, height: 28)
        .accessibilityLabel(sparkLabel)
    }

    private var sparkLabel: String {
        guard let first = values.first, let last = values.last, values.count >= 2 else {
            return "\(accessibilityName): not enough sessions for a trend"
        }
        let delta = last - first
        let measure = scoresByReps ? "best reps" : "e1RM"
        if abs(delta) < 0.5 {
            return "\(accessibilityName): \(measure) flat across \(values.count) sessions"
        }
        let direction = delta > 0 ? "up" : "down"
        return "\(accessibilityName): \(measure) \(direction) \(String(format: "%.0f", abs(delta))) across \(values.count) sessions"
    }
}

#Preview("Lift sparkline") {
    HStack(spacing: 16) {
        LiftSparkline(values: [135, 140, 138, 145, 150], accessibilityName: "Bench")
        LiftSparkline(values: [185, 185, 180], accessibilityName: "Row")
        LiftSparkline(values: [95], accessibilityName: "Curl")
    }
    .padding()
    .background(GymTheme.background)
    .preferredColorScheme(.dark)
}
