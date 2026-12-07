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
    let text = CSV.trials([r], includeHeader: true)
    let lines = text.split(separator: "\n").map(String.init)
    #expect(lines.count == 2)
    #expect(lines[0] == "session_id,trial,block,onset_ms,onset_time,word,ink,condition,previous_condition,response,input,correct,rt_ms,timeout,post_error")
    #expect(lines[1] == "s,1,test,1500.000,2027-01-15T08:00:01.500Z,GREEN,red,incongruent,neutral,blue,key,0,812.346,0,1")
    let t = CSV.trials([rec(.neutral, correct: false, rt: nil)], includeHeader: false)
    #expect(t == "s,1,test,0.000,2027-01-15T08:00:00.000Z,RED,red,neutral,,,none,0,,1,0\n")
}

@Test func csvSummaryIsOneRow() {
    let s = Scoring.summarize([rec(.congruent, correct: true, rt: 500), rec(.incongruent, correct: true, rt: 650)],
                              sessionId: "s", startedAt: start)
    let lines = CSV.summary(s).split(separator: "\n")
    #expect(lines.count == 2)
    #expect(lines[0].split(separator: ",").count == lines[1].split(separator: ",", omittingEmptySubsequences: false).count)
    #expect(lines[1].hasSuffix(",150.000"))
}

@Test func dataStoreAppendsWithSingleHeader() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("stroop-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: dir) }
    let store = DataStore(directory: dir)
    let r = [rec(.congruent, correct: true, rt: 500)]
    var s = Scoring.summarize(r, sessionId: "a", startedAt: start)
    try store.save(records: r, summary: s)
    s.sessionId = "b"
    try store.save(records: r + r, summary: s)
    let trials = try String(contentsOf: store.trialsURL, encoding: .utf8)
    #expect(trials.split(separator: "\n").count == 1 + 3)
    #expect(trials.components(separatedBy: "session_id").count == 2)
    let sum = try String(contentsOf: store.summaryURL("b"), encoding: .utf8)
    #expect(sum.split(separator: "\n").count == 2)
}
