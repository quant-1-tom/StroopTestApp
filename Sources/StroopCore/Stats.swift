import Foundation

/// Simple single-participant inferential tests. Pure functions.
public enum Stats {
    public static let alpha = 0.05

    // MARK: Distributions

    /// ln Γ(x), Lanczos approximation.
    static func logGamma(_ x: Double) -> Double { lgamma(x) }

    /// Continued fraction for the incomplete beta (Numerical Recipes betacf).
    static func betacf(_ a: Double, _ b: Double, _ x: Double) -> Double {
        let maxIter = 300, eps = 3e-14, fpmin = 1e-300
        let qab = a + b, qap = a + 1, qam = a - 1
        var c = 1.0
        var d = 1 - qab * x / qap
        if abs(d) < fpmin { d = fpmin }
        d = 1 / d
        var h = d
        for m in 1...maxIter {
            let m = Double(m), m2 = 2 * m
            var aa = m * (b - m) * x / ((qam + m2) * (a + m2))
            d = 1 + aa * d; if abs(d) < fpmin { d = fpmin }
            c = 1 + aa / c; if abs(c) < fpmin { c = fpmin }
            d = 1 / d; h *= d * c
            aa = -(a + m) * (qab + m) * x / ((a + m2) * (qap + m2))
            d = 1 + aa * d; if abs(d) < fpmin { d = fpmin }
            c = 1 + aa / c; if abs(c) < fpmin { c = fpmin }
            d = 1 / d
            let del = d * c
            h *= del
            if abs(del - 1) < eps { break }
        }
        return h
    }

    /// Regularized incomplete beta I_x(a, b).
    static func incompleteBeta(_ a: Double, _ b: Double, _ x: Double) -> Double {
        if x <= 0 { return 0 }
        if x >= 1 { return 1 }
        let bt = exp(logGamma(a + b) - logGamma(a) - logGamma(b) + a * log(x) + b * log(1 - x))
        if x < (a + 1) / (a + b + 2) { return bt * betacf(a, b, x) / a }
        return 1 - bt * betacf(b, a, 1 - x) / b
    }

    /// Two-tailed p for Student t with `df` degrees of freedom.
    public static func tTwoTailedP(t: Double, df: Double) -> Double {
        guard df > 0, t.isFinite else { return t.isFinite ? 1 : 0 }
        return incompleteBeta(df / 2, 0.5, df / (df + t * t))
    }

    /// Two-tailed p for a standard normal z.
    public static func zTwoTailedP(_ z: Double) -> Double { erfc(abs(z) / 2.squareRoot()) }

    // MARK: Descriptives

    public static func mean(_ xs: [Double]) -> Double? { xs.isEmpty ? nil : xs.reduce(0, +) / Double(xs.count) }

    public static func sd(_ xs: [Double]) -> Double? {
        guard xs.count > 1, let m = mean(xs) else { return nil }
        return (xs.map { ($0 - m) * ($0 - m) }.reduce(0, +) / Double(xs.count - 1)).squareRoot()
    }

    // MARK: Tests

    public struct Result: Equatable, Sendable {
        public var statistic: Double  // t or z
        public var df: Double?        // nil for z tests
        public var p: Double
        public var significant: Bool { p < Stats.alpha }
    }

    /// Welch's unequal-variance t-test (a vs b). nil if either group has < 2 values
    /// or both variances are zero.
    public static func welch(_ a: [Double], _ b: [Double]) -> Result? {
        guard a.count > 1, b.count > 1, let ma = mean(a), let mb = mean(b),
              let sa = sd(a), let sb = sd(b) else { return nil }
        let va = sa * sa / Double(a.count), vb = sb * sb / Double(b.count)
        let se2 = va + vb
        guard se2 > 0 else { return nil }
        let t = (ma - mb) / se2.squareRoot()
        let df = se2 * se2 / (va * va / Double(a.count - 1) + vb * vb / Double(b.count - 1))
        return Result(statistic: t, df: df, p: tTwoTailedP(t: t, df: df))
    }

    /// Pooled two-proportion z-test on error counts. nil if a group is empty or
    /// the pooled rate is 0 or 1.
    public static func twoProportion(errorsA: Int, nA: Int, errorsB: Int, nB: Int) -> Result? {
        guard nA > 0, nB > 0 else { return nil }
        let pa = Double(errorsA) / Double(nA), pb = Double(errorsB) / Double(nB)
        let pool = Double(errorsA + errorsB) / Double(nA + nB)
        let se = (pool * (1 - pool) * (1 / Double(nA) + 1 / Double(nB))).squareRoot()
        guard se > 0 else { return nil }
        let z = (pa - pb) / se
        return Result(statistic: z, df: nil, p: zTwoTailedP(z))
    }
}

/// One planned comparison between two conditions.
public struct Comparison: Equatable, Sendable {
    public enum Measure: String, Sendable { case rt = "RT", errors = "Error rate" }
    public var measure: Measure
    public var a: Condition
    public var b: Condition
    /// a − b (ms for RT, proportion for errors).
    public var difference: Double?
    public var test: Stats.Result?
    /// True only when the stated test ran and its two-tailed p is below `Stats.alpha`.
    /// With no test (too few trials, zero variance) this is always false.
    public var significant: Bool { test?.significant ?? false }

    public var label: String { "\(measure.rawValue): \(a.rawValue) vs \(b.rawValue)" }

    /// The test used for this measure, as stated on screen and in the performance file.
    public var testName: String {
        switch measure {
        case .rt: return "Welch t-test, two-tailed"
        case .errors: return "Two-proportion z-test, two-tailed"
        }
    }

    /// Short machine name for CSV.
    public var testCode: String {
        switch measure {
        case .rt: return "welch_t"
        case .errors: return "two_proportion_z"
        }
    }

    /// CSV column prefix, e.g. `rt_incongruent_vs_congruent`.
    public var key: String {
        "\(measure == .rt ? "rt" : "errors")_\(a.rawValue)_vs_\(b.rawValue)"
    }

    /// One-line result, e.g. "t(41.2) = 3.10, p = 0.003 — significant at α = 0.05".
    public var verdict: String {
        guard let t = test else { return "No test (too few trials or no variance) — not significant" }
        let stat = t.df.map { String(format: "t(%.1f) = %.2f", $0, t.statistic) }
            ?? String(format: "z = %.2f", t.statistic)
        let p = t.p < 0.001 ? "p < 0.001" : String(format: "p = %.3f", t.p)
        return "\(stat), \(p) — " + (t.significant ? "significant at α = \(Stats.alpha)" : "not significant")
    }
}

public enum Comparisons {
    public static let pairs: [(Condition, Condition)] = [
        (.incongruent, .congruent), (.incongruent, .neutral), (.neutral, .congruent),
    ]

    /// RT (Welch t on correct, non-timeout test trials) and error-rate (two-proportion z)
    /// comparisons for the three condition pairs. Uncorrected, alpha = .05.
    public static func compute(_ records: [TrialRecord]) -> [Comparison] {
        let test = records.filter { $0.block == .test }
        func rts(_ c: Condition) -> [Double] {
            test.filter { $0.condition == c && $0.correct && !$0.timedOut }.compactMap(\.reactionTimeMs)
        }
        func n(_ c: Condition) -> Int { test.filter { $0.condition == c }.count }
        // Errors = wrong answers, excluding timeouts (same as `SessionSummary.errors`).
        func err(_ c: Condition) -> Int { test.filter { $0.condition == c && !$0.correct && !$0.timedOut }.count }

        var out: [Comparison] = []
        for (a, b) in pairs {
            let ra = rts(a), rb = rts(b)
            let diff = Stats.mean(ra).flatMap { ma in Stats.mean(rb).map { ma - $0 } }
            out.append(Comparison(measure: .rt, a: a, b: b, difference: diff, test: Stats.welch(ra, rb)))
        }
        for (a, b) in pairs {
            let na = n(a), nb = n(b)
            let diff: Double? = (na > 0 && nb > 0) ? Double(err(a)) / Double(na) - Double(err(b)) / Double(nb) : nil
            out.append(Comparison(measure: .errors, a: a, b: b, difference: diff,
                                  test: Stats.twoProportion(errorsA: err(a), nA: na, errorsB: err(b), nB: nb)))
        }
        return out
    }
}
