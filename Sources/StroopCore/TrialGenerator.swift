import Foundation

/// Small deterministic RNG so trial order can be reproduced from a seed.
public struct SplitMix64: RandomNumberGenerator, Sendable {
    private var state: UInt64
    public init(seed: UInt64) { state = seed }
    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

public enum TrialGenerator {
    public static let practiceCount = 12
    public static let testCount = 96

    /// Unshuffled balanced set of (word, ink, condition).
    ///
    /// `perCell` trials for every ink x condition cell (so 12 * perCell trials).
    /// Incongruent words are spread with a Latin rotation: for ink i the
    /// distractor words i+1, i+2, i+3 get counts as equal as possible, and over
    /// the whole set each colour word appears equally often as a distractor.
    public static func balancedSet(block: Block, perCell: Int) -> [TrialSpec] {
        let inks = InkColor.allCases
        var out: [TrialSpec] = []
        for (i, ink) in inks.enumerated() {
            for _ in 0..<perCell {
                out.append(TrialSpec(block: block, number: 0, word: ink.word, ink: ink, condition: .congruent))
                out.append(TrialSpec(block: block, number: 0, word: neutralWord, ink: ink, condition: .neutral))
            }
            for k in 0..<perCell {
                // Offsets 1,2,3,1,2,3,... for every ink. With 8 per cell this gives
                // offsets 1:3, 2:3, 3:2, so each word totals 3+3+2 = 8 as a distractor.
                let offset = 1 + (k % (inks.count - 1))
                let word = inks[(i + offset) % inks.count].word
                out.append(TrialSpec(block: block, number: 0, word: word, ink: ink, condition: .incongruent))
            }
        }
        return out
    }

    /// Shuffle and number 1...n within the block.
    public static func shuffled<G: RandomNumberGenerator>(_ set: [TrialSpec], using rng: inout G) -> [TrialSpec] {
        var s = set
        s.shuffle(using: &rng)
        for i in s.indices { s[i].number = i + 1 }
        return s
    }

    /// Practice (12: one per ink x condition) followed by test (96: 8 per ink x condition).
    public static func session<G: RandomNumberGenerator>(using rng: inout G) -> [TrialSpec] {
        let practice = shuffled(balancedSet(block: .practice, perCell: practiceCount / 12), using: &rng)
        let test = shuffled(balancedSet(block: .test, perCell: testCount / 12), using: &rng)
        return practice + test
    }

    public static func session(seed: UInt64) -> [TrialSpec] {
        var rng = SplitMix64(seed: seed)
        return session(using: &rng)
    }
}
