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

    private var ageText: Binding<String> {
        Binding(get: { model.participant.age.map(String.init) ?? "" },
                set: { model.participant.age = Int($0.filter(\.isNumber)) })
    }

    var body: some View {
        VStack(spacing: 16) {
            Text("Stroop Test").font(.largeTitle.bold())
            Text("Name the INK colour of each word. Ignore what the word says.")
                .font(.title3)
            Text("Press R, G, B or Y — or click the coloured buttons. Answer as fast and accurately as you can.\nA “+” appears first, then the word. You have 3 seconds per word.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.white.opacity(0.75))
            Text("12 practice trials (with feedback), then 96 test trials.")
                .foregroundStyle(.white.opacity(0.75))
            participantForm
            if let err = model.participant.validationError {
                Text(err).font(.callout).foregroundStyle(.orange)
            }
            Button("Start (Return)") { model.startSession() }
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
                .disabled(model.participant.validationError != nil)
            Text("Data: \(model.dataDirectory.path)")
                .font(.caption).foregroundStyle(.white.opacity(0.5))
        }
        .padding(32)
    }

    private var participantForm: some View {
        Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 10) {
            GridRow {
                Text("Name")
                TextField("Participant name", text: $model.participant.name).frame(width: 240)
            }
            GridRow {
                Text("Age")
                TextField("Years", text: ageText).frame(width: 80)
            }
            GridRow {
                Text("English first language")
                Toggle("", isOn: $model.participant.englishFirstLanguage).labelsHidden()
            }
            GridRow {
                Text("Handedness")
                Picker("", selection: $model.participant.handedness) {
                    ForEach(Handedness.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
                }.labelsHidden().pickerStyle(.segmented).frame(width: 300)
            }
            GridRow {
                Text("Sleep last night")
                Stepper(String(format: "%.1f h", model.participant.sleepHours),
                        value: $model.participant.sleepHours, in: Participant.sleepRange, step: 0.5)
            }
            GridRow {
                Text("Caffeine drinks, last 6 h")
                Stepper("\(model.participant.caffeineServings6h)",
                        value: $model.participant.caffeineServings6h, in: Participant.caffeineRange)
            }
            GridRow {
                Text("Colour vision")
                Picker("", selection: $model.participant.colourVision) {
                    Text("Normal").tag(ColourVision.normal)
                    Text("Colour-deficient").tag(ColourVision.deficient)
                    Text("Not sure").tag(ColourVision.unsure)
                }.labelsHidden().pickerStyle(.segmented).frame(width: 300)
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 12).fill(.white.opacity(0.06)))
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
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text("Results — \(model.participant.trimmedName)").font(.largeTitle.bold())
                if let s = model.summary {
                    row("Mean RT (correct trials)", ms(s.meanRtMs))
                    row("Accuracy", String(format: "%.1f%% (%d / %d)", s.accuracy * 100, s.correct, s.testTrials))
                    row("Interference (incongruent − congruent)", ms(s.interferenceMs))
                    Divider().overlay(.white.opacity(0.3))
                    row("Congruent", "\(ms(s.meanRtCongruentMs)) · \(pct(s.accuracyCongruent))")
                    row("Incongruent", "\(ms(s.meanRtIncongruentMs)) · \(pct(s.accuracyIncongruent))")
                    row("Neutral (XXXX)", "\(ms(s.meanRtNeutralMs)) · \(pct(s.accuracyNeutral))")
                    row("Errors / timeouts", "\(s.errors) / \(s.timeouts)")
                    GraphPanel(summary: s, history: model.history).padding(.top, 8)
                }
                ComparisonsView(comparisons: model.comparisons).padding(.top, 8)
                if let err = model.saveError {
                    Text("Could not save: \(err)").foregroundStyle(.orange)
                } else {
                    ForEach(model.savedPaths, id: \.self) { p in
                        Text("Saved \(p)").font(.caption).foregroundStyle(.white.opacity(0.6)).textSelection(.enabled)
                    }
                }
                HStack {
                    Button("Change participant") { model.editParticipant() }.controlSize(.large)
                    Spacer()
                    Button("Same participant again (Space)") { model.startSession() }.controlSize(.large)
                }.padding(.top, 12)
            }
            .padding(32)
            .frame(maxWidth: 900)
            .frame(maxWidth: .infinity)
        }
    }

    private func row(_ k: String, _ v: String) -> some View {
        HStack { Text(k); Spacer(); Text(v).monospacedDigit().bold() }.font(.title3)
    }
    private func ms(_ x: Double?) -> String { x.map { String(format: "%.0f ms", $0) } ?? "—" }
    private func pct(_ x: Double?) -> String { x.map { String(format: "%.0f%%", $0 * 100) } ?? "—" }
}

/// Stated tests. A row is marked significant only when its test ran and p < alpha.
struct ComparisonsView: View {
    let comparisons: [Comparison]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Condition comparisons (this run)").font(.title2.bold())
            Text("RT: Welch t-test on correct test-trial RTs. Errors: two-proportion z-test on wrong answers per trial. Two-tailed, α = \(String(format: "%.2f", Stats.alpha)), uncorrected.")
                .font(.caption).foregroundStyle(.white.opacity(0.6))
            ForEach(comparisons, id: \.key) { c in
                HStack(alignment: .firstTextBaseline) {
                    Text(c.significant ? "✱" : " ").foregroundStyle(.yellow).frame(width: 14)
                    Text(c.label).frame(width: 260, alignment: .leading)
                    Text(diff(c)).monospacedDigit().frame(width: 90, alignment: .trailing)
                    Text("\(c.testName): \(c.verdict)").font(.callout).foregroundStyle(.white.opacity(0.8))
                }
            }
        }
    }

    private func diff(_ c: Comparison) -> String {
        guard let d = c.difference else { return "—" }
        return c.measure == .rt ? String(format: "%+.0f ms", d) : String(format: "%+.1f pp", d * 100)
    }
}

