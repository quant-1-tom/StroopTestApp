import Foundation
import Testing
@testable import StroopCore

// MARK: Trial generation

@Test func sessionHasPracticeThenTest() {
    let s = TrialGenerator.session(seed: 1)
    #expect(s.count == 108)
    #expect(s.prefix(12).allSatisfy { $0.block == .practice })
    #expect(s.dropFirst(12).allSatisfy { $0.block == .test })
    #expect(s.prefix(12).map(\.number) == Array(1...12))
    #expect(s.dropFirst(12).map(\.number) == Array(1...96))
}

@Test func testBlockIsBalanced() {
    let test = TrialGenerator.session(seed: 42).filter { $0.block == .test }
    for c in Condition.allCases {
        #expect(test.filter { $0.condition == c }.count == 32)
        for ink in InkColor.allCases {
            #expect(test.filter { $0.condition == c && $0.ink == ink }.count == 8)
        }
    }
    // Each colour word appears 8 times as an incongruent distractor.
    for ink in InkColor.allCases {
        #expect(test.filter { $0.condition == .incongruent && $0.word == ink.word }.count == 8)
    }
}

@Test func practiceBlockIsBalanced() {
    let p = TrialGenerator.session(seed: 7).filter { $0.block == .practice }
    for c in Condition.allCases {
        #expect(Set(p.filter { $0.condition == c }.map(\.ink)) == Set(InkColor.allCases))
    }
}

@Test func conditionsMatchWordAndInk() {
    for t in TrialGenerator.session(seed: 3) {
        switch t.condition {
        case .congruent: #expect(t.word == t.ink.word)
        case .neutral: #expect(t.word == "XXXX")
        case .incongruent:
            #expect(t.word != t.ink.word)
            #expect(InkColor.allCases.map(\.word).contains(t.word))
        }
    }
}

@Test func shuffleIsSeededAndActuallyShuffles() {
    #expect(TrialGenerator.session(seed: 99) == TrialGenerator.session(seed: 99))
    #expect(TrialGenerator.session(seed: 99) != TrialGenerator.session(seed: 100))
    let unshuffled = TrialGenerator.balancedSet(block: .test, perCell: 8).map(\.condition)
    let shuffled = TrialGenerator.session(seed: 99).filter { $0.block == .test }.map(\.condition)
    #expect(unshuffled != shuffled)
}

@Test func keysMapToColours() {
    #expect(InkColor.fromKey("r") == .red)
    #expect(InkColor.fromKey("G") == .green)
    #expect(InkColor.fromKey("b") == .blue)
    #expect(InkColor.fromKey("Y") == .yellow)
    #expect(InkColor.fromKey("x") == nil)
}

// MARK: Session engine

private func spec(_ block: Block, _ n: Int, _ word: String, _ ink: InkColor, _ c: Condition) -> TrialSpec {
    TrialSpec(block: block, number: n, word: word, ink: ink, condition: c)
}

private let start = Date(timeIntervalSince1970: 1_800_000_000)

@Test func responsesDuringFixationAreIgnored() {
    var e = SessionEngine(sessionId: "s", trials: [spec(.test, 1, "RED", .red, .congruent)], startDate: start)
    #expect(e.respond(.red, via: .key, at: 0.1) == nil) // ready
    e.beginFixation()
    #expect(e.phase == .fixation)
    #expect(e.respond(.red, via: .key, at: 0.2) == nil)
    #expect(e.records.isEmpty)
    e.showStimulus(at: 0.5)
    let r = e.respond(.red, via: .key, at: 1.0)
    #expect(r != nil)
    #expect(abs((r?.reactionTimeMs ?? 0) - 500) < 1e-6)
    #expect(r?.onsetMs == 500)
    #expect(r?.onsetWall == start.addingTimeInterval(0.5))
}

@Test func firstResponseCountsEvenIfWrong() {
    var e = SessionEngine(sessionId: "s", trials: [spec(.test, 1, "BLUE", .green, .incongruent)], startDate: start)
    e.beginFixation(); e.showStimulus(at: 1)
    let r = e.respond(.blue, via: .button, at: 1.6)
    #expect(r?.correct == false)
    #expect(r?.response == .blue)
    #expect(r?.input == .button)
    #expect(e.phase == .feedback)
    #expect(e.respond(.green, via: .key, at: 1.7) == nil) // second response ignored
    #expect(e.records.count == 1)
}

@Test func timeoutAfterThreeSeconds() {
    var e = SessionEngine(sessionId: "s", trials: [spec(.test, 1, "RED", .red, .congruent),
                                                    spec(.test, 2, "XXXX", .blue, .neutral)], startDate: start)
    e.beginFixation(); e.showStimulus(at: 1)
    #expect(e.expire(at: 3.9) == nil) // too early
    let r = e.expire(at: 4.0)
    #expect(r?.timedOut == true)
    #expect(r?.correct == false)
    #expect(r?.response == nil)
    #expect(r?.reactionTimeMs == nil)
    #expect(r?.input == InputMethod.none)
    // A late key press after the window is also a timeout.
    e.advance(); e.showStimulus(at: 5)
    let late = e.respond(.blue, via: .key, at: 8.2)
    #expect(late?.timedOut == true)
    #expect(late?.postError == true)
}

@Test func previousConditionPostErrorAndBlockBreak() {
    let trials = [
        spec(.practice, 1, "RED", .red, .congruent),
        spec(.test, 1, "GREEN", .red, .incongruent),
        spec(.test, 2, "XXXX", .blue, .neutral),
        spec(.test, 3, "YELLOW", .yellow, .congruent),
    ]
    var e = SessionEngine(sessionId: "s", trials: trials, startDate: start)
    func run(_ c: InkColor, _ t: Double) { e.showStimulus(at: t); e.respond(c, via: .key, at: t + 0.5); e.advance() }
    e.beginFixation()
    run(.blue, 0)  // practice wrong
    #expect(e.phase == .blockBreak)
    e.beginFixation()
    run(.red, 2)   // test 1: correct
    run(.green, 4) // test 2: wrong
    run(.yellow, 6) // test 3: correct, post-error
    #expect(e.phase == .finished)
    let r = e.records
    #expect(r.map(\.previousCondition) == [nil, nil, .incongruent, .neutral])
    #expect(r.map(\.postError) == [false, false, false, true]) // practice error doesn't carry into test
    #expect(r.map(\.correct) == [false, true, false, true])
}

// MARK: Scoring

private func rec(_ c: Condition, correct: Bool, rt: Double?, block: Block = .test) -> TrialRecord {
    TrialRecord(sessionId: "s", trial: 1, block: block, onsetMs: 0, onsetWall: start, word: "RED", ink: .red,
                condition: c, previousCondition: nil, response: rt == nil ? nil : (correct ? .red : .blue),
                input: rt == nil ? .none : .key, correct: correct, reactionTimeMs: rt, timedOut: rt == nil,
                postError: false)
}

@Test func scoringUsesTestCorrectTrials() {
    let records = [
        rec(.congruent, correct: true, rt: 400, block: .practice), // excluded: practice
        rec(.congruent, correct: true, rt: 500),
        rec(.congruent, correct: true, rt: 600),
        rec(.incongruent, correct: true, rt: 700),
        rec(.incongruent, correct: false, rt: 300), // excluded from RT: wrong
        rec(.neutral, correct: true, rt: 550),
        rec(.neutral, correct: false, rt: nil),     // timeout
    ]
    let s = Scoring.summarize(records, sessionId: "s", startedAt: start)
    #expect(s.testTrials == 6)
    #expect(s.correct == 4)
    #expect(s.errors == 1)
    #expect(s.timeouts == 1)
    #expect(abs(s.accuracy - 4.0 / 6.0) < 1e-9)
    #expect(s.meanRtMs == (500 + 600 + 700 + 550) / 4.0)
    #expect(s.meanRtCongruentMs == 550)
    #expect(s.meanRtIncongruentMs == 700)
    #expect(s.meanRtNeutralMs == 550)
    #expect(s.interferenceMs == 150)
    #expect(s.accuracyIncongruent == 0.5)
}

@Test func scoringHandlesEmpty() {
    let s = Scoring.summarize([], sessionId: "s", startedAt: start)
    #expect(s.accuracy == 0)
    #expect(s.meanRtMs == nil)
    #expect(s.interferenceMs == nil)
}

// MARK: CSV

@Test func csvEscaping() {
    #expect(CSV.escape("plain") == "plain")
    #expect(CSV.escape("a,b") == "\"a,b\"")
    #expect(CSV.escape("say \"hi\"") == "\"say \"\"hi\"\"\"")
    #expect(CSV.line(["a", "b,c"]) == "a,\"b,c\"\n")
}

@Test func csvTrialRow() {
    var r = rec(.incongruent, correct: false, rt: 812.3456)
    r.word = "GREEN"; r.previousCondition = .neutral; r.postError = true; r.onsetMs = 1500
    r.onsetWall = start.addingTimeInterval(1.5)
    let text = CSV.trials([r], participantName: "Ann", includeHeader: true)
    let lines = text.split(separator: "\n").map(String.init)
    #expect(lines.count == 2)
    #expect(lines[0] == "session_id,participant_name,trial,block,onset_ms,onset_time,word,ink,condition,previous_condition,response,input,correct,rt_ms,timeout,post_error")
    #expect(lines[1] == "s,Ann,1,test,1500.000,2027-01-15T08:00:01.500Z,GREEN,red,incongruent,neutral,blue,key,0,812.346,0,1")
    let t = CSV.trials([rec(.neutral, correct: false, rt: nil)], participantName: "Ann", includeHeader: false)
    #expect(t == "s,Ann,1,test,0.000,2027-01-15T08:00:00.000Z,RED,red,neutral,,,none,0,,1,0\n")
}

// MARK: Participant

private let ann = Participant(name: "  Ann Lee ", age: 34, englishFirstLanguage: false, handedness: .left,
                              sleepHours: 6.5, caffeineServings6h: 2, colourVision: .deficient)

@Test func participantValidation() {
    #expect(ann.validationError == nil)
    #expect(Participant().validationError != nil)                 // no name
    #expect(Participant(name: "A").validationError != nil)         // no age
    #expect(Participant(name: "A", age: 2).validationError != nil) // age out of range
    #expect(Participant(name: " ", age: 30).validationError != nil)
    #expect(Participant(name: "A", age: 30, sleepHours: 30).validationError != nil)
    #expect(ann.isSamePerson(name: "ann lee"))
    #expect(!ann.isSamePerson(name: "Ann"))
}

// MARK: Performance file and stats

/// 8 correct trials per condition with fixed RTs, plus `wrong` errors in incongruent.
private func run(incongruentRT: [Double], congruentRT: [Double], wrongIncongruent: Int) -> [TrialRecord] {
    var r: [TrialRecord] = []
    for x in congruentRT { r.append(rec(.congruent, correct: true, rt: x)) }
    for x in incongruentRT { r.append(rec(.incongruent, correct: true, rt: x)) }
    for x in congruentRT { r.append(rec(.neutral, correct: true, rt: x + 5)) }
    for _ in 0..<wrongIncongruent { r.append(rec(.incongruent, correct: false, rt: 400)) }
    return r
}

@Test func welchMatchesReference() throws {
    // Reference computed by hand (Welch formula) and numeric integration of the t density:
    // t = -2.4019223, df = 8.9893617, two-tailed p = 0.0398031.
    let r = try #require(Stats.welch([1, 2, 3, 4, 5], [3, 4, 5, 6, 7, 8]))
    #expect(abs(r.statistic - -2.4019223) < 1e-6)
    #expect(abs((r.df ?? 0) - 8.9893617) < 1e-6)
    #expect(abs(r.p - 0.0398031) < 1e-5)
    #expect(r.significant)
    #expect(Stats.welch([1], [2, 3]) == nil)
    #expect(Stats.welch([1, 1], [1, 1]) == nil)
}

@Test func twoProportionMatchesReference() throws {
    // 10/50 vs 2/50: pooled p = .12, se = .065, z = 2.4618, p = .0138
    let r = try #require(Stats.twoProportion(errorsA: 10, nA: 50, errorsB: 2, nB: 50))
    #expect(abs(r.statistic - 2.4618) < 1e-3)
    #expect(abs(r.p - 0.0138) < 5e-4)
    #expect(Stats.twoProportion(errorsA: 0, nA: 10, errorsB: 0, nB: 10) == nil)
}

@Test func significantOnlyWhenStatedTestClears() {
    let clear = run(incongruentRT: [700, 720, 690, 710, 705, 730, 695, 715],
                    congruentRT: [500, 520, 490, 510, 505, 530, 495, 515], wrongIncongruent: 0)
    let cmp = Comparisons.compute(clear)
    #expect(cmp.count == 6)
    let rt = cmp.first { $0.key == "rt_incongruent_vs_congruent" }!
    #expect(rt.test != nil && rt.significant)
    #expect(rt.verdict.contains("significant at"))
    #expect(rt.testName.hasPrefix("Welch"))
    // No errors anywhere: the z-test cannot run, so it is never marked significant.
    let err = cmp.first { $0.key == "errors_incongruent_vs_congruent" }!
    #expect(err.test == nil && !err.significant)
    #expect(err.verdict.contains("not significant"))
    // Overlapping RTs: test runs but does not clear alpha.
    let noisy = run(incongruentRT: [500, 700, 520, 680], congruentRT: [510, 690, 530, 670], wrongIncongruent: 0)
    let rt2 = Comparisons.compute(noisy).first { $0.key == "rt_incongruent_vs_congruent" }!
    #expect(rt2.test != nil && !rt2.significant)
}

@Test func errorComparisonsIgnoreTimeouts() {
    var r = run(incongruentRT: [600, 610], congruentRT: [500, 510], wrongIncongruent: 1)
    r.append(rec(.congruent, correct: false, rt: nil)) // timeout, not an error
    let s = Scoring.summarize(r, sessionId: "s", startedAt: start)
    #expect(s.errorsIncongruent == 1 && s.errorsCongruent == 0 && s.timeoutsCongruent == 1)
    let c = Comparisons.compute(r).first { $0.key == "errors_incongruent_vs_congruent" }!
    #expect(abs((c.difference ?? 0) - (1.0 / 3.0 - 0.0)) < 1e-9)
}

@Test func performanceFileIsOneRowWithParticipantAndTests() {
    let r = run(incongruentRT: [700, 720, 690, 710], congruentRT: [500, 520, 490, 510], wrongIncongruent: 2)
    let s = Scoring.summarize(r, sessionId: "s1", startedAt: start)
    let text = CSV.performance(s, participant: ann, comparisons: Comparisons.compute(r))
    let rows = CSV.parse(text)
    #expect(rows.count == 2)
    #expect(rows[0] == CSV.performanceHeader)
    #expect(rows[1].count == rows[0].count)
    let row = Dictionary(uniqueKeysWithValues: zip(rows[0], rows[1]))
    #expect(row["participant_name"] == "Ann Lee")
    #expect(row["age"] == "34")
    #expect(row["english_first_language"] == "0")
    #expect(row["handedness"] == "left")
    #expect(row["sleep_hours"] == "6.5")
    #expect(row["caffeine_servings_6h"] == "2")
    #expect(row["colour_vision"] == "deficient")
    #expect(row["errors_incongruent"] == "2")
    #expect(row["mean_rt_congruent_ms"] == "505.000")
    #expect(row["rt_incongruent_vs_congruent_test"] == "welch_t")
    #expect(row["rt_incongruent_vs_congruent_significant"] == "1")
    #expect(row["errors_incongruent_vs_congruent_test"] == "two_proportion_z")
    #expect(row["alpha"] == "0.05")
}

@Test func csvParseRoundTrip() {
    let fields = ["a", "b,c", "say \"hi\"", "", "line\nbreak"]
    #expect(CSV.parse(CSV.line(fields) + CSV.line(["x"])) == [fields, ["x"]])
    #expect(CSV.parse("a,b\r\nc,d\r\n") == [["a", "b"], ["c", "d"]])
}

// MARK: Files

private func tempStore() -> DataStore {
    DataStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent("stroop-\(UUID().uuidString)"))
}

@Test func endOfRunWritesRunFilesAndAppendsLogs() throws {
    let store = tempStore()
    defer { try? FileManager.default.removeItem(at: store.directory) }
    let r = [rec(.congruent, correct: true, rt: 500)]
    var s = Scoring.summarize(r, sessionId: "a", startedAt: start)
    try store.save(records: r, summary: s, participant: ann, comparisons: [])
    s.sessionId = "b"
    let saved = try store.save(records: r + r, summary: s, participant: ann, comparisons: [])

    // This run's own trial file holds only this run's trials.
    let runTrials = CSV.parse(try String(contentsOf: saved.runTrials, encoding: .utf8))
    #expect(runTrials.count == 1 + 2)
    #expect(saved.runTrials.lastPathComponent == "trials_b.csv")
    #expect(saved.performance.lastPathComponent == "performance_b.csv")
    #expect(CSV.parse(try String(contentsOf: saved.performance, encoding: .utf8)).count == 2)

    // Across-session logs keep both runs with a single header.
    let trials = try String(contentsOf: store.trialsURL, encoding: .utf8)
    #expect(trials.split(separator: "\n").count == 1 + 3)
    #expect(trials.components(separatedBy: "session_id").count == 2)
    let sessions = CSV.parse(try String(contentsOf: store.sessionsURL, encoding: .utf8))
    #expect(sessions.count == 1 + 2)
    #expect(FileManager.default.fileExists(atPath: store.runTrialsURL("a").path))
    #expect(saved.rotated.isEmpty)
}

@Test func oldFormatLogIsRotatedNotMixed() throws {
    let store = tempStore()
    defer { try? FileManager.default.removeItem(at: store.directory) }
    try FileManager.default.createDirectory(at: store.directory, withIntermediateDirectories: true)
    try "session_id,trial\nold,1\n".write(to: store.trialsURL, atomically: true, encoding: .utf8)
    let r = [rec(.congruent, correct: true, rt: 500)]
    let saved = try store.save(records: r, summary: Scoring.summarize(r, sessionId: "n", startedAt: start),
                               participant: ann, comparisons: [], now: start)
    #expect(saved.rotated.count == 1)
    #expect(saved.rotated[0].lastPathComponent.hasPrefix("stroop_trials_old_"))
    let fresh = CSV.parse(try String(contentsOf: store.trialsURL, encoding: .utf8))
    #expect(fresh.first == CSV.trialHeader && fresh.count == 2)
}

@Test func historyFiltersParticipantAndOrdersSessions() throws {
    let store = tempStore()
    defer { try? FileManager.default.removeItem(at: store.directory) }
    let r = run(incongruentRT: [700, 720], congruentRT: [500, 520], wrongIncongruent: 1)
    let bob = Participant(name: "Bob", age: 40)
    try store.save(records: r, summary: Scoring.summarize(r, sessionId: "late", startedAt: start.addingTimeInterval(60)),
                   participant: ann, comparisons: [])
    try store.save(records: r, summary: Scoring.summarize(r, sessionId: "bob", startedAt: start),
                   participant: bob, comparisons: [])
    try store.save(records: r, summary: Scoring.summarize(r, sessionId: "early", startedAt: start),
                   participant: Participant(name: "ANN LEE", age: 34), comparisons: [])
    let h = SessionHistory.load(from: store.sessionsURL, participant: ann)
    #expect(h.map(\.sessionId) == ["early", "late"])
    #expect(h.map(\.index) == [1, 2])
    #expect(h[0].meanRtMs[.incongruent] == 710)
    #expect(h[0].errors[.incongruent] == 1)
    #expect(h[0].errors[.congruent] == 0)
}
