import Foundation

public enum CSV {
    public static let trialHeader = [
        "session_id", "participant_name", "trial", "block", "onset_ms", "onset_time", "word", "ink", "condition",
        "previous_condition", "response", "input", "correct", "rt_ms", "timeout", "post_error",
    ]

    /// Header of the performance file and of the across-session log (same columns).
    public static let performanceHeader: [String] = performanceColumns(
        Scoring.summarize([], sessionId: "", startedAt: Date(timeIntervalSince1970: 0)), participant: Participant(),
        comparisons: []
    ).map(\.0)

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

    public static func parseISO(_ s: String) -> Date? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.date(from: s)
    }

    static func num(_ x: Double?, _ digits: Int = 3) -> String {
        guard let x else { return "" }
        return String(format: "%.\(digits)f", locale: Locale(identifier: "en_US_POSIX"), x)
    }

    static func bool(_ b: Bool) -> String { b ? "1" : "0" }

    public static func fields(_ r: TrialRecord, participantName: String) -> [String] {
        [
            r.sessionId, participantName, String(r.trial), r.block.rawValue, num(r.onsetMs), iso(r.onsetWall),
            r.word, r.ink.rawValue, r.condition.rawValue, r.previousCondition?.rawValue ?? "",
            r.response?.rawValue ?? "", r.input.rawValue, bool(r.correct), num(r.reactionTimeMs),
            bool(r.timedOut), bool(r.postError),
        ]
    }

    /// Ordered (column, value) pairs for one performance row. The header is derived
    /// from this, so columns and values cannot drift apart.
    public static func performanceColumns(_ s: SessionSummary, participant p: Participant,
                                          comparisons: [Comparison]) -> [(String, String)] {
        var out: [(String, String)] = [
            ("session_id", s.sessionId),
            ("started_at", iso(s.startedAt)),
            ("participant_name", p.trimmedName),
            ("age", p.age.map(String.init) ?? ""),
            ("english_first_language", bool(p.englishFirstLanguage)),
            ("handedness", p.handedness.rawValue),
            ("sleep_hours", num(p.sleepHours, 1)),
            ("caffeine_servings_6h", String(p.caffeineServings6h)),
            ("colour_vision", p.colourVision.rawValue),
            ("test_trials", String(s.testTrials)),
            ("correct", String(s.correct)),
            ("errors", String(s.errors)),
            ("timeouts", String(s.timeouts)),
            ("accuracy", num(s.accuracy, 4)),
            ("mean_rt_ms", num(s.meanRtMs)),
        ]
        for c in Condition.allCases { out.append(("mean_rt_\(c.rawValue)_ms", num(s.meanRt(c)))) }
        for c in Condition.allCases { out.append(("errors_\(c.rawValue)", String(s.errors(c)))) }
        for c in Condition.allCases { out.append(("timeouts_\(c.rawValue)", String(s.timeouts(c)))) }
        for c in Condition.allCases { out.append(("accuracy_\(c.rawValue)", num(s.accuracy(c), 4))) }
        out.append(("interference_ms", num(s.interferenceMs)))
        out.append(("alpha", num(Stats.alpha, 2)))
        for measure in [Comparison.Measure.rt, .errors] {
            for (a, b) in Comparisons.pairs {
                let blank = Comparison(measure: measure, a: a, b: b, difference: nil, test: nil)
                let c = comparisons.first { $0.key == blank.key } ?? blank
                let k = blank.key
                out.append(("\(k)_diff", num(c.difference, measure == .rt ? 3 : 4)))
                out.append(("\(k)_test", c.test == nil ? "" : c.testCode))
                out.append(("\(k)_stat", num(c.test?.statistic, 4)))
                out.append(("\(k)_df", num(c.test?.df, 2)))
                out.append(("\(k)_p", num(c.test?.p, 6)))
                out.append(("\(k)_significant", bool(c.significant)))
            }
        }
        return out
    }

    /// Trial rows; header included only when `includeHeader` (new file).
    public static func trials(_ records: [TrialRecord], participantName: String, includeHeader: Bool) -> String {
        (includeHeader ? line(trialHeader) : "") + records.map { line(fields($0, participantName: participantName)) }.joined()
    }

    /// Header plus exactly one row.
    public static func performance(_ s: SessionSummary, participant: Participant, comparisons: [Comparison]) -> String {
        line(performanceHeader) + line(performanceColumns(s, participant: participant, comparisons: comparisons).map(\.1))
    }

    /// Minimal RFC 4180 parser: quoted fields, doubled quotes, CRLF or LF.
    public static func parse(_ text: String) -> [[String]] {
        var rows: [[String]] = [], row: [String] = [], field = ""
        var inQuotes = false
        var it = Array(text).makeIterator()
        var pending: Character? = nil
        func next() -> Character? { if let p = pending { pending = nil; return p }; return it.next() }
        while let ch = next() {
            if inQuotes {
                if ch == "\"" {
                    if let n = next() { if n == "\"" { field.append("\"") } else { inQuotes = false; pending = n } }
                    else { inQuotes = false }
                } else { field.append(ch) }
            } else if ch == "\"" {
                inQuotes = true
            } else if ch == "," {
                row.append(field); field = ""
            } else if ch == "\n" || ch == "\r\n" || ch == "\r" {
                row.append(field); rows.append(row); row = []; field = ""
            } else {
                field.append(ch)
            }
        }
        if !field.isEmpty || !row.isEmpty { row.append(field); rows.append(row) }
        return rows
    }
}

/// File output under a data directory. At the end of each run:
/// - `trials_<session_id>.csv`: that run's trials only.
/// - `performance_<session_id>.csv`: that run's one-row performance summary.
/// - `stroop_trials.csv`: every trial, appended across sessions.
/// - `stroop_sessions.csv`: every performance row, appended across sessions (feeds the history graphs).
/// If a log's header does not match the current columns (older app version), it is renamed
/// to `<name>_old_<timestamp>.csv` and a fresh log is started.
public struct DataStore {
    public let directory: URL
    public init(directory: URL) { self.directory = directory }

    public var trialsURL: URL { directory.appendingPathComponent("stroop_trials.csv") }
    public var sessionsURL: URL { directory.appendingPathComponent("stroop_sessions.csv") }
    public func runTrialsURL(_ sessionId: String) -> URL {
        directory.appendingPathComponent("trials_\(sessionId).csv")
    }
    public func performanceURL(_ sessionId: String) -> URL {
        directory.appendingPathComponent("performance_\(sessionId).csv")
    }

    public struct Saved: Equatable, Sendable {
        public var runTrials: URL
        public var performance: URL
        public var trialLog: URL
        public var sessionLog: URL
        public var rotated: [URL]
        public var all: [URL] { [runTrials, performance, trialLog, sessionLog] }
    }

    @discardableResult
    public func save(records: [TrialRecord], summary: SessionSummary, participant: Participant,
                     comparisons: [Comparison], now: Date = Date()) throws -> Saved {
        let fm = FileManager.default
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        let name = participant.trimmedName
        let id = summary.sessionId

        try Data(CSV.trials(records, participantName: name, includeHeader: true).utf8)
            .write(to: runTrialsURL(id), options: .atomic)
        let perf = CSV.performance(summary, participant: participant, comparisons: comparisons)
        try Data(perf.utf8).write(to: performanceURL(id), options: .atomic)

        var rotated: [URL] = []
        if let r = try append(to: trialsURL, header: CSV.trialHeader,
                              rows: CSV.trials(records, participantName: name, includeHeader: false), now: now) {
            rotated.append(r)
        }
        let perfRow = CSV.line(CSV.performanceColumns(summary, participant: participant, comparisons: comparisons).map(\.1))
        if let r = try append(to: sessionsURL, header: CSV.performanceHeader, rows: perfRow, now: now) {
            rotated.append(r)
        }
        return Saved(runTrials: runTrialsURL(id), performance: performanceURL(id), trialLog: trialsURL,
                     sessionLog: sessionsURL, rotated: rotated)
    }

    /// Appends rows, writing the header for a new file. Returns the rotated old file, if any.
    private func append(to url: URL, header: [String], rows: String, now: Date) throws -> URL? {
        let fm = FileManager.default
        var rotated: URL? = nil
        if fm.fileExists(atPath: url.path) {
            let existing = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
            let firstLine = existing.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false).first
                .map(String.init) ?? ""
            if firstLine != CSV.line(header).dropLast() {
                let f = DateFormatter()
                f.locale = Locale(identifier: "en_US_POSIX")
                f.dateFormat = "yyyyMMdd-HHmmss"
                let stem = url.deletingPathExtension().lastPathComponent
                let dest = directory.appendingPathComponent("\(stem)_old_\(f.string(from: now)).csv")
                try fm.moveItem(at: url, to: dest)
                rotated = dest
            }
        }
        if fm.fileExists(atPath: url.path) {
            let h = try FileHandle(forWritingTo: url)
            defer { try? h.close() }
            try h.seekToEnd()
            try h.write(contentsOf: Data(rows.utf8))
        } else {
            try Data((CSV.line(header) + rows).utf8).write(to: url, options: .atomic)
        }
        return rotated
    }
}
