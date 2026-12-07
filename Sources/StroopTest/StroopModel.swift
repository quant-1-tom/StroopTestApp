import AppKit
import Foundation
import StroopCore

/// Drives the pure SessionEngine with real timers and a monotonic clock.
@MainActor
final class StroopModel: ObservableObject {
    enum Screen: Equatable {
        case intro
        case running
        case results
    }

    static let fixationSeconds = 0.5
    static let practiceFeedbackSeconds = 0.7
    static let interTrialSeconds = 0.4

    @Published private(set) var screen: Screen = .intro
    @Published private(set) var engine: SessionEngine?
    @Published private(set) var summary: SessionSummary?
    @Published private(set) var savedPaths: [String] = []
    @Published private(set) var saveError: String?

    let dataDirectory: URL
    private var clockStart: UInt64 = 0
    /// Bumped on every scheduled step so stale timers do nothing.
    private var token = 0
    private var keyMonitor: Any?

    init(dataDirectory: URL) {
        self.dataDirectory = dataDirectory
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            let chars = event.charactersIgnoringModifiers ?? ""
            let code = event.keyCode, rep = event.isARepeat
            let cmd = event.modifierFlags.contains(.command)
            let handled = MainActor.assumeIsolated {
                self.handleKey(chars: chars, keyCode: code, isRepeat: rep, command: cmd)
            }
            return handled ? nil : event
        }
    }

    var phase: SessionEngine.Phase? { engine?.phase }

    /// Seconds since session start, monotonic.
    private func now() -> TimeInterval {
        Double(DispatchTime.now().uptimeNanoseconds &- clockStart) / 1_000_000_000
    }

    // MARK: Session flow

    func startSession() {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "yyyyMMdd-HHmmss"
        let start = Date()
        let id = fmt.string(from: start) + "-" + String(UInt32.random(in: 0...0xFFFF), radix: 16)
        clockStart = DispatchTime.now().uptimeNanoseconds
        engine = SessionEngine(sessionId: id, trials: TrialGenerator.session(seed: UInt64.random(in: 0...UInt64.max)),
                               startDate: start)
        summary = nil
        savedPaths = []
        saveError = nil
        screen = .running
        runFixation()
    }

    /// From ready or block break.
    func continueSession() {
        guard phase == .ready || phase == .blockBreak else { return }
        runFixation()
    }

    private func runFixation() {
        engine?.beginFixation()
        let t = nextToken()
        after(Self.fixationSeconds) { [weak self] in
            guard let self, self.token == t else { return }
            self.engine?.showStimulus(at: self.now())
            let t2 = self.nextToken()
            self.after(SessionEngine.defaultTimeout) { [weak self] in
                guard let self, self.token == t2 else { return }
                if self.engine?.expire(at: self.now()) != nil { self.afterResponse() }
            }
        }
    }

    func respond(_ color: InkColor, via input: InputMethod) {
        let time = now()
        guard engine?.phase == .stimulus else { return } // ignore during fixation etc.
        guard engine?.respond(color, via: input, at: time) != nil else { return }
        afterResponse()
    }

    private func afterResponse() {
        let t = nextToken()
        let practice = engine?.lastRecord?.block == .practice
        after(practice ? Self.practiceFeedbackSeconds : Self.interTrialSeconds) { [weak self] in
            guard let self, self.token == t else { return }
            self.engine?.advance()
            switch self.engine?.phase {
            case .fixation: self.runFixation()
            case .finished: self.finish()
            default: break // blockBreak waits for the participant
            }
        }
    }

    private func finish() {
        guard let engine else { return }
        let s = Scoring.summarize(engine.records, sessionId: engine.sessionId, startedAt: engine.startDate)
        summary = s
        do {
            let urls = try DataStore(directory: dataDirectory).save(records: engine.records, summary: s)
            savedPaths = [urls.trials.path, urls.summary.path]
        } catch {
            saveError = error.localizedDescription
        }
        screen = .results
    }

    func abort() {
        _ = nextToken()
        engine = nil
        screen = .intro
    }

    // MARK: Helpers

    private func nextToken() -> Int { token += 1; return token }

    private func after(_ seconds: Double, _ body: @escaping @MainActor () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { MainActor.assumeIsolated { body() } }
    }

    /// Returns true when the key was handled (swallowed).
    private func handleKey(chars: String, keyCode: UInt16, isRepeat: Bool, command: Bool) -> Bool {
        if command { return false }
        guard let c = chars.first else { return false }
        switch screen {
        case .intro, .results:
            if c == " " || c == "\r" { startSession(); return true }
            return false
        case .running:
            if keyCode == 53 { abort(); return true } // Esc
            if phase == .ready || phase == .blockBreak {
                if c == " " || c == "\r" { continueSession() }
                return true
            }
            if isRepeat { return true }
            if let color = InkColor.fromKey(c) { respond(color, via: .key) }
            return true // swallow all other keys while running (no beeps)
        }
    }
}
