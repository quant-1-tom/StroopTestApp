import Foundation

/// Pure state machine for one session. The app feeds it times (seconds since
/// session start, from a monotonic clock); it never reads a clock itself.
public struct SessionEngine: Sendable {
    public enum Phase: Equatable, Sendable {
        case ready        // before the first trial
        case fixation     // "+" on screen; responses ignored
        case stimulus     // word on screen; clock running
        case feedback     // after a response, before the next trial
        case blockBreak   // between practice and test
        case finished
    }

    public static let defaultTimeout: TimeInterval = 3.0

    public let sessionId: String
    public let startDate: Date
    public let trials: [TrialSpec]
    public let timeout: TimeInterval

    public private(set) var phase: Phase = .ready
    public private(set) var index: Int = 0
    public private(set) var records: [TrialRecord] = []
    private var onset: TimeInterval?

    public init(sessionId: String, trials: [TrialSpec], startDate: Date,
                timeout: TimeInterval = SessionEngine.defaultTimeout) {
        self.sessionId = sessionId
        self.trials = trials
        self.startDate = startDate
        self.timeout = timeout
        if trials.isEmpty { phase = .finished }
    }

    public var currentTrial: TrialSpec? { trials.indices.contains(index) ? trials[index] : nil }
    public var lastRecord: TrialRecord? { records.last }

    /// ready / blockBreak -> fixation.
    public mutating func beginFixation() {
        guard phase == .ready || phase == .blockBreak else { return }
        phase = .fixation
    }

    /// fixation -> stimulus. The reaction-time clock starts at `time`.
    public mutating func showStimulus(at time: TimeInterval) {
        guard phase == .fixation else { return }
        onset = time
        phase = .stimulus
    }

    /// First response during the stimulus is recorded, right or wrong.
    /// Ignored (returns nil) in any other phase, e.g. during fixation.
    /// A response arriving at or after the timeout is stored as a timeout.
    @discardableResult
    public mutating func respond(_ color: InkColor, via input: InputMethod, at time: TimeInterval) -> TrialRecord? {
        guard phase == .stimulus, let onset else { return nil }
        if time - onset >= timeout { return expire(at: time) }
        return record(response: color, input: input, rtSeconds: time - onset)
    }

    /// Called by the app's timer. Records a timeout if the trial is still open
    /// and the timeout has elapsed.
    @discardableResult
    public mutating func expire(at time: TimeInterval) -> TrialRecord? {
        guard phase == .stimulus, let onset, time - onset >= timeout else { return nil }
        return record(response: nil, input: .none, rtSeconds: nil)
    }

    /// feedback -> fixation of the next trial, blockBreak, or finished.
    public mutating func advance() {
        guard phase == .feedback else { return }
        let previous = trials[index]
        index += 1
        guard let next = currentTrial else { phase = .finished; return }
        phase = next.block != previous.block ? .blockBreak : .fixation
    }

    private mutating func record(response: InkColor?, input: InputMethod, rtSeconds: TimeInterval?) -> TrialRecord {
        let spec = trials[index]
        let onsetTime = onset ?? 0
        let prev = records.last.flatMap { $0.block == spec.block ? $0 : nil }
        let rec = TrialRecord(
            sessionId: sessionId,
            trial: spec.number,
            block: spec.block,
            onsetMs: onsetTime * 1000,
            onsetWall: startDate.addingTimeInterval(onsetTime),
            word: spec.word,
            ink: spec.ink,
            condition: spec.condition,
            previousCondition: prev?.condition,
            response: response,
            input: input,
            correct: response == spec.ink,
            reactionTimeMs: rtSeconds.map { $0 * 1000 },
            timedOut: response == nil,
            postError: prev.map { !$0.correct } ?? false
        )
        records.append(rec)
        onset = nil
        phase = .feedback
        return rec
    }
}
