import Charts
import StroopCore
import SwiftUI

/// Four charts: this run's speed and errors by condition, and the same two measures
/// across this participant's sessions (from `stroop_sessions.csv`).
struct GraphPanel: View {
    let summary: SessionSummary
    let history: [HistoryPoint]

    private struct Bar: Identifiable {
        let condition: Condition
        let value: Double
        var id: String { condition.rawValue }
    }

    private struct Point: Identifiable {
        let session: Int
        let condition: Condition
        let value: Double
        var id: String { "\(session)-\(condition.rawValue)" }
    }

    private static let colours: KeyValuePairs<String, Color> = [
        "congruent": .green, "incongruent": .red, "neutral": .gray,
    ]

    private var rtBars: [Bar] {
        Condition.allCases.compactMap { c in summary.meanRt(c).map { Bar(condition: c, value: $0) } }
    }
    private var errorBars: [Bar] {
        Condition.allCases.map { Bar(condition: $0, value: Double(summary.errors($0))) }
    }
    private var rtPoints: [Point] {
        history.flatMap { h in
            Condition.allCases.compactMap { c in h.meanRtMs[c].map { Point(session: h.index, condition: c, value: $0) } }
        }
    }
    private var errorPoints: [Point] {
        history.flatMap { h in
            Condition.allCases.compactMap { c in h.errors[c].map { Point(session: h.index, condition: c, value: Double($0)) } }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Graphs").font(.title2.bold())
            Grid(horizontalSpacing: 18, verticalSpacing: 18) {
                GridRow {
                    card("Speed by condition (mean RT, ms)") {
                        Chart(rtBars) {
                            BarMark(x: .value("Condition", $0.condition.rawValue), y: .value("Mean RT (ms)", $0.value))
                                .foregroundStyle(by: .value("Condition", $0.condition.rawValue))
                        }
                        .chartForegroundStyleScale(Self.colours)
                    }
                    card("Errors by condition (count)") {
                        Chart(errorBars) {
                            BarMark(x: .value("Condition", $0.condition.rawValue), y: .value("Errors", $0.value))
                                .foregroundStyle(by: .value("Condition", $0.condition.rawValue))
                        }
                        .chartForegroundStyleScale(Self.colours)
                    }
                }
                GridRow {
                    card("Speed across sessions (mean RT, ms)") {
                        Chart(rtPoints) {
                            LineMark(x: .value("Session", $0.session), y: .value("Mean RT (ms)", $0.value))
                                .foregroundStyle(by: .value("Condition", $0.condition.rawValue))
                            PointMark(x: .value("Session", $0.session), y: .value("Mean RT (ms)", $0.value))
                                .foregroundStyle(by: .value("Condition", $0.condition.rawValue))
                        }
                        .chartXAxis { AxisMarks(values: .stride(by: 1)) }
                        .chartForegroundStyleScale(Self.colours)
                    }
                    card("Errors across sessions (count)") {
                        Chart(errorPoints) {
                            LineMark(x: .value("Session", $0.session), y: .value("Errors", $0.value))
                                .foregroundStyle(by: .value("Condition", $0.condition.rawValue))
                            PointMark(x: .value("Session", $0.session), y: .value("Errors", $0.value))
                                .foregroundStyle(by: .value("Condition", $0.condition.rawValue))
                        }
                        .chartXAxis { AxisMarks(values: .stride(by: 1)) }
                        .chartForegroundStyleScale(Self.colours)
                    }
                }
            }
            Text("Across-session charts show this participant's sessions (\(history.count)) from stroop_sessions.csv, oldest = 1.")
                .font(.caption).foregroundStyle(.white.opacity(0.6))
        }
    }

    private func card<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.headline)
            content().frame(height: 180)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 10).fill(.white.opacity(0.06)))
    }
}
