import StroopCore
import SwiftUI

extension InkColor {
    var swiftUIColor: Color {
        switch self {
        case .red: return Color(red: 0.93, green: 0.20, blue: 0.20)
        case .green: return Color(red: 0.15, green: 0.75, blue: 0.30)
        case .blue: return Color(red: 0.25, green: 0.45, blue: 1.00)
        case .yellow: return Color(red: 0.98, green: 0.85, blue: 0.10)
        }
    }
}

struct ContentView: View {
    @ObservedObject var model: StroopModel

    var body: some View {
        ZStack {
            Color(white: 0.12).ignoresSafeArea()
            switch model.screen {
            case .intro: IntroView(model: model)
            case .running: RunningView(model: model)
            case .results: ResultsView(model: model)
            }
        }
        .foregroundStyle(.white)
    }
}

struct IntroView: View {
    @ObservedObject var model: StroopModel
    var body: some View {
        VStack(spacing: 18) {
            Text("Stroop Test").font(.largeTitle.bold())
            Text("Name the INK colour of each word. Ignore what the word says.")
                .font(.title3)
            Text("Press R, G, B or Y — or click the coloured buttons. Answer as fast and accurately as you can.\nA “+” appears first, then the word. You have 3 seconds per word.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.white.opacity(0.75))
            Text("12 practice trials (with feedback), then 96 test trials.")
                .foregroundStyle(.white.opacity(0.75))
            Button("Start (Space)") { model.startSession() }
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
            Text("Data: \(model.dataDirectory.path)")
                .font(.caption).foregroundStyle(.white.opacity(0.5))
        }
        .padding(40)
    }
}

struct RunningView: View {
    @ObservedObject var model: StroopModel

    var body: some View {
        VStack(spacing: 24) {
            HStack {
                Text(progressText).font(.callout).foregroundStyle(.white.opacity(0.6))
                Spacer()
                Text("Esc to quit session").font(.caption).foregroundStyle(.white.opacity(0.4))
            }
            Spacer()
            stimulus.frame(height: 200)
            Spacer()
            HStack(spacing: 16) {
                ForEach(InkColor.allCases, id: \.self) { c in
                    Button { model.respond(c, via: .button) } label: {
                        VStack(spacing: 4) {
                            Text(String(c.key).uppercased()).font(.system(size: 28, weight: .heavy))
                            Text(c.rawValue.capitalized).font(.callout.weight(.semibold))
                        }
                        .frame(maxWidth: .infinity, minHeight: 90)
                        .background(RoundedRectangle(cornerRadius: 14).fill(c.swiftUIColor))
                        .foregroundStyle(c == .yellow ? Color.black : Color.white)
                    }
                    .buttonStyle(.plain)
                    .focusable(false)
                }
            }
        }
        .padding(28)
    }

    private var progressText: String {
        guard let e = model.engine, let t = e.currentTrial else { return "" }
        let total = e.trials.filter { $0.block == t.block }.count
        return "\(t.block == .practice ? "Practice" : "Test") \(t.number) / \(total)"
    }

    @ViewBuilder private var stimulus: some View {
        switch model.phase {
        case .fixation:
            Text("+").font(.system(size: 72, weight: .light))
        case .stimulus:
            if let t = model.engine?.currentTrial {
                Text(t.word)
                    .font(.system(size: 96, weight: .black, design: .rounded))
                    .foregroundStyle(t.ink.swiftUIColor)
            }
        case .feedback:
            if let r = model.engine?.lastRecord, r.block == .practice {
                Text(r.timedOut ? "Too slow" : (r.correct ? "Correct" : "Wrong"))
                    .font(.system(size: 40, weight: .bold))
                    .foregroundStyle(r.correct ? Color.green : Color.orange)
            } else {
                Color.clear
            }
        case .blockBreak:
            VStack(spacing: 12) {
                Text("Practice done").font(.title.bold())
                Text("Now 96 test trials, no feedback.")
                Button("Begin test (Space)") { model.continueSession() }.controlSize(.large)
            }
        default:
            Color.clear
        }
    }
}

struct ResultsView: View {
    @ObservedObject var model: StroopModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Results").font(.largeTitle.bold())
            if let s = model.summary {
                row("Mean RT (correct trials)", ms(s.meanRtMs))
                row("Accuracy", String(format: "%.1f%% (%d / %d)", s.accuracy * 100, s.correct, s.testTrials))
                row("Interference (incongruent − congruent)", ms(s.interferenceMs))
                Divider().overlay(.white.opacity(0.3))
                row("Congruent", "\(ms(s.meanRtCongruentMs)) · \(pct(s.accuracyCongruent))")
                row("Incongruent", "\(ms(s.meanRtIncongruentMs)) · \(pct(s.accuracyIncongruent))")
                row("Neutral (XXXX)", "\(ms(s.meanRtNeutralMs)) · \(pct(s.accuracyNeutral))")
                row("Errors / timeouts", "\(s.errors) / \(s.timeouts)")
            }
            if let err = model.saveError {
                Text("Could not save: \(err)").foregroundStyle(.orange)
            } else {
                ForEach(model.savedPaths, id: \.self) { p in
                    Text("Saved \(p)").font(.caption).foregroundStyle(.white.opacity(0.6)).textSelection(.enabled)
                }
            }
            HStack {
                Spacer()
                Button("New session (Space)") { model.startSession() }.controlSize(.large)
            }.padding(.top, 12)
        }
        .padding(40)
        .frame(maxWidth: 640)
    }

    private func row(_ k: String, _ v: String) -> some View {
        HStack { Text(k); Spacer(); Text(v).monospacedDigit().bold() }.font(.title3)
    }
    private func ms(_ x: Double?) -> String { x.map { String(format: "%.0f ms", $0) } ?? "—" }
    private func pct(_ x: Double?) -> String { x.map { String(format: "%.0f%%", $0 * 100) } ?? "—" }
}
