import Foundation

/// The four ink colours used in the task.
public enum InkColor: String, CaseIterable, Codable, Sendable {
    case red, green, blue, yellow

    /// Word shown on screen when this colour is used as a colour word.
    public var word: String { rawValue.uppercased() }

    /// Response key (R, G, B, Y).
    public var key: Character {
        switch self {
        case .red: return "r"
        case .green: return "g"
        case .blue: return "b"
        case .yellow: return "y"
        }
    }

    /// Maps a typed character (any case) to a colour, or nil.
    public static func fromKey(_ character: Character) -> InkColor? {
        let lower = Character(character.lowercased())
        return allCases.first { $0.key == lower }
    }
}

public enum Condition: String, CaseIterable, Codable, Sendable {
    case congruent, incongruent, neutral
}

public enum Block: String, Codable, Sendable {
    case practice, test
}

/// How the participant answered.
public enum InputMethod: String, Codable, Sendable {
    case key, button, none
}

/// The neutral stimulus word.
public let neutralWord = "XXXX"

/// One planned trial, before it is run.
public struct TrialSpec: Equatable, Hashable, Sendable {
    public var block: Block
    /// 1-based number within its block.
    public var number: Int
    public var word: String
    public var ink: InkColor
    public var condition: Condition

    public init(block: Block, number: Int, word: String, ink: InkColor, condition: Condition) {
        self.block = block
        self.number = number
        self.word = word
        self.ink = ink
        self.condition = condition
    }
}

/// One completed trial, as saved to CSV.
public struct TrialRecord: Equatable, Sendable {
    public var sessionId: String
    public var trial: Int
    public var block: Block
    /// Stimulus onset, ms since session start (monotonic clock).
    public var onsetMs: Double
    /// Stimulus onset, wall clock.
    public var onsetWall: Date
    public var word: String
    public var ink: InkColor
    public var condition: Condition
    /// Condition of the previous trial in the same block; nil for the first trial.
    public var previousCondition: Condition?
    /// nil on timeout.
    public var response: InkColor?
    public var input: InputMethod
    public var correct: Bool
    /// nil on timeout.
    public var reactionTimeMs: Double?
    public var timedOut: Bool
    /// True when the previous trial in the same block was wrong or timed out.
    public var postError: Bool

    public init(sessionId: String, trial: Int, block: Block, onsetMs: Double, onsetWall: Date,
                word: String, ink: InkColor, condition: Condition, previousCondition: Condition?,
                response: InkColor?, input: InputMethod, correct: Bool, reactionTimeMs: Double?,
                timedOut: Bool, postError: Bool) {
        self.sessionId = sessionId
        self.trial = trial
        self.block = block
        self.onsetMs = onsetMs
        self.onsetWall = onsetWall
        self.word = word
        self.ink = ink
        self.condition = condition
        self.previousCondition = previousCondition
        self.response = response
        self.input = input
        self.correct = correct
        self.reactionTimeMs = reactionTimeMs
        self.timedOut = timedOut
        self.postError = postError
    }
}
