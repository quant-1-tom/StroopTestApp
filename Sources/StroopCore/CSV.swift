import Foundation

public enum CSV {
    public static let trialHeader = [
        "session_id", "trial", "block", "onset_ms", "onset_time", "word", "ink", "condition",
        "previous_condition", "response", "input", "correct", "rt_ms", "timeout", "post_error",
    ]

    public static let summaryHeader = [
        "session_id", "started_at", "test_trials", "correct", "errors", "timeouts", "accuracy",
        "mean_rt_ms", "mean_rt_congruent_ms", "mean_rt_incongruent_ms", "mean_rt_neutral_ms",
        "accuracy_congruent", "accuracy_incongruent", "accuracy_neutral", "interference_ms",
    ]

    /// Quote a field if it contains a comma, quote, CR or LF.
    public static func escape(_ field: String) -> String {
        if field.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" || $0 == "\r" }) {
            return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return field
    }

    public static func line(_ fields: [String]) -> String {
        fields.map(escape).joined(separator: ",") + "\n"
    }

    public static func iso(_ date: Date) -> String {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        f.timeZone = TimeZone(identifier: "UTC")
        return f.string(from: date)
    }

    static func num(_ x: Double?, _ digits: Int = 3) -> String {
        guard let x else { return "" }
        return String(format: "%.\(digits)f", locale: Locale(identifier: "en_US_POSIX"), x)
    }

    static func bool(_ b: Bool) -> String { b ? "1" : "0" }

    public static func fields(_ r: TrialRecord) -> [String] {
        [
            r.sessionId, String(r.trial), r.block.rawValue, num(r.onsetMs), iso(r.onsetWall),
            r.word, r.ink.rawValue, r.condition.rawValue, r.previousCondition?.rawValue ?? "",
            r.response?.rawValue ?? "", r.input.rawValue, bool(r.correct), num(r.reactionTimeMs),
            bool(r.timedOut), bool(r.postError),
        ]
    }

    public static func fields(_ s: SessionSummary) -> [String] {
        [
            s.sessionId, iso(s.startedAt), String(s.testTrials), String(s.correct), String(s.errors),
            String(s.timeouts), num(s.accuracy, 4), num(s.meanRtMs), num(s.meanRtCongruentMs),
            num(s.meanRtIncongruentMs), num(s.meanRtNeutralMs), num(s.accuracyCongruent, 4),
            num(s.accuracyIncongruent, 4), num(s.accuracyNeutral, 4), num(s.interferenceMs),
        ]
    }

    /// Trial rows; header included only when `includeHeader` (new file).
    public static func trials(_ records: [TrialRecord], includeHeader: Bool) -> String {
        (includeHeader ? line(trialHeader) : "") + records.map { line(fields($0)) }.joined()
    }

    /// Header plus exactly one row.
    public static func summary(_ s: SessionSummary) -> String {
        line(summaryHeader) + line(fields(s))
    }
}

/// File output under a data directory. Trials are appended to one shared CSV;
/// each session also gets its own one-row summary CSV.
public struct DataStore {
    public let directory: URL
    public init(directory: URL) { self.directory = directory }

    public var trialsURL: URL { directory.appendingPathComponent("stroop_trials.csv") }
    public func summaryURL(_ sessionId: String) -> URL {
        directory.appendingPathComponent("summary_\(sessionId).csv")
    }

    @discardableResult
    public func save(records: [TrialRecord], summary: SessionSummary) throws -> (trials: URL, summary: URL) {
        let fm = FileManager.default
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        let exists = fm.fileExists(atPath: trialsURL.path)
        let body = Data(CSV.trials(records, includeHeader: !exists).utf8)
        if exists {
            let h = try FileHandle(forWritingTo: trialsURL)
            defer { try? h.close() }
            try h.seekToEnd()
            try h.write(contentsOf: body)
        } else {
            try body.write(to: trialsURL, options: .atomic)
        }
        let sURL = summaryURL(summary.sessionId)
        try Data(CSV.summary(summary).utf8).write(to: sURL, options: .atomic)
        return (trialsURL, sURL)
    }
}
