import Foundation

public enum Handedness: String, CaseIterable, Codable, Sendable {
    case right, left, ambidextrous
}

public enum ColourVision: String, CaseIterable, Codable, Sendable {
    /// No known colour-vision deficiency.
    case normal
    /// Known or diagnosed colour-vision deficiency (for example red-green).
    case deficient
    case unsure
}

/// Details entered on the intro screen before a run. Saved with every run.
public struct Participant: Equatable, Codable, Sendable {
    public var name: String
    public var age: Int?
    public var englishFirstLanguage: Bool
    public var handedness: Handedness
    /// Hours slept last night.
    public var sleepHours: Double
    /// Caffeinated drinks (coffee, tea, energy drink, cola) in the last 6 hours.
    public var caffeineServings6h: Int
    public var colourVision: ColourVision

    public init(name: String = "", age: Int? = nil, englishFirstLanguage: Bool = true,
                handedness: Handedness = .right, sleepHours: Double = 7, caffeineServings6h: Int = 0,
                colourVision: ColourVision = .normal) {
        self.name = name
        self.age = age
        self.englishFirstLanguage = englishFirstLanguage
        self.handedness = handedness
        self.sleepHours = sleepHours
        self.caffeineServings6h = caffeineServings6h
        self.colourVision = colourVision
    }

    public static let ageRange = 5...120
    public static let sleepRange = 0.0...24.0
    public static let caffeineRange = 0...20

    public var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// nil when the details are complete enough to start a run.
    public var validationError: String? {
        if trimmedName.isEmpty { return "Enter a name." }
        guard let age else { return "Enter an age." }
        if !Self.ageRange.contains(age) { return "Age must be \(Self.ageRange.lowerBound)–\(Self.ageRange.upperBound)." }
        if !Self.sleepRange.contains(sleepHours) { return "Sleep must be 0–24 hours." }
        if !Self.caffeineRange.contains(caffeineServings6h) { return "Caffeine must be 0–20 drinks." }
        return nil
    }

    /// Same person across sessions: names compared trimmed and case-insensitively.
    public func isSamePerson(name other: String) -> Bool {
        trimmedName.lowercased() == other.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}
