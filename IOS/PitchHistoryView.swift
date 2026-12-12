import SwiftUI

struct PitchHistoryView: View {
    let points: [PitchHistory.Point]
    let endTime: TimeInterval

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                VStack(alignment: .trailing) {
                    Text("+50")
                    Spacer()
                    Text("0")
                    Spacer()
                    Text("−50")
                }
                Canvas { context, size in
                    let middle = size.height / 2
                    let bounds = CGRect(x: 0, y: 0, width: size.width, height: size.height)
                    context.fill(Path(bounds.insetBy(dx: 0, dy: middle * 0.9)), with: .color(.mint.opacity(0.15)))
                    var baseline = Path()
                    baseline.move(to: CGPoint(x: 0, y: middle))
                    baseline.addLine(to: CGPoint(x: size.width, y: middle))
                    context.stroke(baseline, with: .color(.secondary), lineWidth: 1)
                    var trace = Path()
                    for (index, point) in points.enumerated() {
                        let progress = 1 - (endTime - point.time) / PitchHistory.duration
                        let location = CGPoint(x: 2 + progress * (size.width - 4),
                                               y: middle - point.cents / 50 * (middle - 2))
                        if index == 0 || !point.continuesLine {
                            trace.move(to: location)
                            context.fill(Path(ellipseIn: CGRect(x: location.x - 2, y: location.y - 2,
                                                               width: 4, height: 4)), with: .color(.mint))
                        } else {
                            trace.addLine(to: location)
                        }
                    }
                    context.stroke(trace, with: .color(.mint), lineWidth: 2)
                }
            }
            .frame(height: 100)
            Text(points.isEmpty ? "No recent pitch" : "Last 10 seconds · cents")
        }
        .font(.caption.monospacedDigit())
        .foregroundStyle(.secondary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Pitch history, last 10 seconds")
        .accessibilityValue(summary)
        .accessibilityIdentifier("pitch-trace")
    }

    private var summary: String {
        let cents = points.map(\.cents)
        guard let low = cents.min(), let high = cents.max() else { return "No recent pitch" }
        return String(format: "Range %+.1f to %+.1f cents", low, high)
    }
}
