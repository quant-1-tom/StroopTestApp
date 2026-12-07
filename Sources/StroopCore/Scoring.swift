import Foundation

/// Session results, computed from test-block trials only.
/// RT means use correct, non-timeout trials.
public struct SessionSummary: Equatable, Sendable {
    public var sessionId: String
    public var startedAt: Date
    public var testTrials: Int
    public var correct: Int
    public var errors: Int        // wrong key/button, excluding timeouts
    public var timeouts: Int
    public var accuracy: Double   // correct / testTrials (0 if none)
    public var meanRtMs: Double?
    public var meanRtCongruentMs: Double?
    public var meanRtIncongruentMs: Double?
    public var meanRtNeutralMs: Double?
    public var accuracyCongruent: Double?
    public var accuracyIncongruent: Double?
    public var accuracyNeutral: Double?
    /// Incongruent minus congruent mean RT.
    public var interferenceMs: Double?
    /// Wrong answers (excluding timeouts) per condition.
    public var errorsCongruent: Int = 0
    public var errorsIncongruent: Int = 0
    public var errorsNeutral: Int = 0
    public var timeoutsCongruent: Int = 0
    public var timeoutsIncongruent: Int = 0
    public var timeoutsNeutral: Int = 0

    public func meanRt(_ c: Condition) -> Double? {
        switch c {
        case .congruent: return meanRtCongruentMs
        case .incongruent: return meanRtIncongruentMs
        case .neutral: return meanRtNeutralMs
        }
    }

    public func errors(_ c: Condition) -> Int {
        switch c {
        case .congruent: return errorsCongruent
        case .incongruent: return errorsIncongruent
        case .neutral: return errorsNeutral
        }
    }

    public func timeouts(_ c: Condition) -> Int {
        switch c {
        case .congruent: return timeoutsCongruent
        case .incongruent: return timeoutsIncongruent
        case .neutral: return timeoutsNeutral
        }
    }

    public func accuracy(_ c: Condition) -> Double? {
        switch c {
        case .congruent: return accuracyCongruent
        case .incongruent: return accuracyIncongruent
        case .neutral: return accuracyNeutral
        }
    }
}

public enum Scoring {
    static func mean(_ xs: [Double]) -> Double? {
        xs.isEmpty ? nil : xs.reduce(0, +) / Double(xs.count)
    }

    static func correctRTs(_ records: [TrialRecord]) -> [Double] {
        records.filter { $0.correct && !$0.timedOut }.compactMap(\.reactionTimeMs)
    }

    static func accuracy(_ records: [TrialRecord]) -> Double? {
        records.isEmpty ? nil : Double(records.filter(\.correct).count) / Double(records.count)
    }

    public static func summarize(_ all: [TrialRecord], sessionId: String, startedAt: Date) -> SessionSummary {
        let test = all.filter { $0.block == .test }
        func cond(_ c: Condition) -> [TrialRecord] { test.filter { $0.condition == c } }
        let mc = mean(correctRTs(cond(.congruent)))
        let mi = mean(correctRTs(cond(.incongruent)))
        func errs(_ c: Condition) -> Int { cond(c).filter { !$0.correct && !$0.timedOut }.count }
        func outs(_ c: Condition) -> Int { cond(c).filter(\.timedOut).count }
        var s = SessionSummary(
            sessionId: sessionId,
            startedAt: startedAt,
            testTrials: test.count,
            correct: test.filter(\.correct).count,
            errors: test.filter { !$0.correct && !$0.timedOut }.count,
            timeouts: test.filter(\.timedOut).count,
            accuracy: accuracy(test) ?? 0,
            meanRtMs: mean(correctRTs(test)),
            meanRtCongruentMs: mc,
            meanRtIncongruentMs: mi,
            meanRtNeutralMs: mean(correctRTs(cond(.neutral))),
            accuracyCongruent: accuracy(cond(.congruent)),
            accuracyIncongruent: accuracy(cond(.incongruent)),
            accuracyNeutral: accuracy(cond(.neutral)),
            interferenceMs: (mi != nil && mc != nil) ? mi! - mc! : nil
        )
        s.errorsCongruent = errs(.congruent)
        s.errorsIncongruent = errs(.incongruent)
        s.errorsNeutral = errs(.neutral)
        s.timeoutsCongruent = outs(.congruent)
        s.timeoutsIncongruent = outs(.incongruent)
        s.timeoutsNeutral = outs(.neutral)
        return s
    }
}
