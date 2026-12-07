import Foundation

/// One past session for the across-session graphs, read from `stroop_sessions.csv`.
public struct HistoryPoint: Equatable, Sendable {
    /// 1-based session number for this participant, oldest first.
    public var index: Int
    public var sessionId: String
    public var startedAt: Date?
    public var meanRtMs: [Condition: Double]
    public var errors: [Condition: Int]
}

public enum SessionHistory {
    /// Rows of the session log for `participant` (name match, trimmed, case-insensitive),
    /// oldest first. Columns are found by header name, so column order does not matter.
    public static func points(fromCSV text: String, participant: Participant) -> [HistoryPoint] {
        let rows = CSV.parse(text)
        guard let header = rows.first else { return [] }
        var col: [String: Int] = [:]
        for (i, h) in header.enumerated() { col[h] = i }
        func value(_ row: [String], _ name: String) -> String? {
            guard let i = col[name], i < row.count, !row[i].isEmpty else { return nil }
            return row[i]
        }
        var out: [HistoryPoint] = []
        for row in rows.dropFirst() {
            guard let name = value(row, "participant_name"), participant.isSamePerson(name: name),
                  let id = value(row, "session_id") else { continue }
            var rt: [Condition: Double] = [:], err: [Condition: Int] = [:]
            for c in Condition.allCases {
                if let v = value(row, "mean_rt_\(c.rawValue)_ms").flatMap(Double.init) { rt[c] = v }
                if let v = value(row, "errors_\(c.rawValue)").flatMap(Int.init) { err[c] = v }
            }
            out.append(HistoryPoint(index: 0, sessionId: id,
                                    startedAt: value(row, "started_at").flatMap(CSV.parseISO),
                                    meanRtMs: rt, errors: err))
        }
        out.sort { ($0.startedAt ?? .distantPast) < ($1.startedAt ?? .distantPast) }
        for i in out.indices { out[i].index = i + 1 }
        return out
    }

    public static func load(from url: URL, participant: Participant) -> [HistoryPoint] {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return points(fromCSV: text, participant: participant)
    }
}
