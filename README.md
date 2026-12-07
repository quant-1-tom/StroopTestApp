# Stroop Test

A small macOS SwiftUI Stroop task. Name the **ink colour** and ignore the word.

## The task

The Stroop effect: naming the ink colour of a colour word is slower and more error-prone when the word names a *different* colour. The app measures that cost for one participant per run and keeps every run so changes across sessions can be seen.

| Condition | What is shown | Example | Expectation |
| --- | --- | --- | --- |
| congruent | colour word in its own ink | **RED** in red | fastest, fewest errors |
| incongruent | colour word in another ink | **GREEN** in red | slowest, most errors (interference) |
| neutral | `XXXX` in a colour ink | **XXXX** in red | baseline with no word to read |

- Colours: red, green, blue, yellow.
- 12 practice trials with feedback (one per ink × condition), then 96 balanced, shuffled test trials (8 per ink × condition; each colour word is an incongruent distractor 8 times).
- Each trial: a 500 ms `+` fixation, then the word. Response time (RT) runs from word onset to the first response. You have 3 s to answer; after that the trial is a timeout.
- Respond with the **R G B Y** keys or the four colour buttons. Keys are ignored during fixation. Esc ends a session (nothing is saved for an aborted session).
- Only test trials are scored. Practice trials are saved but excluded from all results.

### Session flow

```mermaid
flowchart TD
    A[Intro: participant details<br/>name, age, English first language,<br/>handedness, sleep, caffeine, colour vision] -->|Start| B[12 practice trials<br/>with feedback]
    B --> C[Block break]
    C -->|Space| D[96 test trials<br/>no feedback]
    D --> E[Scoring and stated tests<br/>Welch t on RT, two-proportion z on errors]
    E --> F[Save files]
    F --> F1[trials_session_id.csv<br/>this run's trials]
    F --> F2[performance_session_id.csv<br/>this run's performance]
    F --> F3[stroop_trials.csv<br/>all trials, appended]
    F --> F4[stroop_sessions.csv<br/>all performance rows, appended]
    F4 --> G[Results screen: numbers, graphs,<br/>comparisons, across-session history]
    G -->|Space| B
    G -->|Change participant| A
```

Each trial:

```mermaid
flowchart LR
    X["+ fixation 500 ms"] --> W[Word shown<br/>RT clock starts] --> R{First response<br/>within 3 s?}
    R -->|yes| K[correct / wrong + RT]
    R -->|no| T[timeout, no RT]
```

## Participant details

Entered on the intro screen before each run. Name and age are required. They are kept in memory while the app is open and written only to the CSV files below (never to the repository).

| Field | Control | Saved as |
| --- | --- | --- |
| Name | text | `participant_name` |
| Age (years, 5–120) | number | `age` |
| English is first language | tick box | `english_first_language` |
| Handedness | right / left / ambidextrous | `handedness` |
| Sleep last night (hours, 0.5 steps) | stepper | `sleep_hours` |
| Caffeinated drinks in the last 6 hours | stepper | `caffeine_servings_6h` |
| Colour vision | normal / colour-deficient / not sure | `colour_vision` |

“Same participant again” on the results screen starts another run with the same details. “Change participant” goes back to the form (update sleep or caffeine there if they changed).

## Results screen

- **Numbers**: mean RT on correct test trials, accuracy, interference (incongruent − congruent mean RT), and per condition RT · accuracy, plus error and timeout counts.
- **Graphs** (Swift Charts), four panels:

| Panel | Type | x | y | Data |
| --- | --- | --- | --- | --- |
| Speed by condition | bar | condition | mean RT (ms), correct trials only | this run |
| Errors by condition | bar | condition | wrong answers (timeouts not counted) | this run |
| Speed across sessions | line + points, one line per condition | session number for this participant (1 = oldest) | mean RT (ms) | `stroop_sessions.csv` |
| Errors across sessions | line + points, one line per condition | session number | wrong answers | `stroop_sessions.csv` |

  Colours: congruent green, incongruent red, neutral grey. “This participant” means rows of `stroop_sessions.csv` whose `participant_name` matches, ignoring case and surrounding spaces. Lower is better on every graph. A taller incongruent bar than congruent is the Stroop effect; the gap shrinking across sessions suggests practice is reducing interference.

- **Condition comparisons**: six tests, each stated on screen with its statistic, degrees of freedom, and p value.

| Measure | Pairs | Test | Data used |
| --- | --- | --- | --- |
| RT | incongruent vs congruent, incongruent vs neutral, neutral vs congruent | Welch's unequal-variance t-test, two-tailed | RTs of correct, non-timeout test trials in each condition |
| Errors | same three pairs | pooled two-proportion z-test, two-tailed | wrong answers / all test trials in each condition (timeouts are not errors) |

  A comparison is marked **significant** (✱) only when its test ran and p < α = 0.05. If a test cannot run (fewer than 2 RTs in a group, zero variance, or no errors in either group) it reads “No test … — not significant”. The tests are uncorrected for the six comparisons and treat trials as independent within one person; treat them as a guide for this participant, not a group-level result. Implementation: `Sources/StroopCore/Stats.swift`.

## Requirements
macOS 14+ with Swift 5.10+ (Xcode or Command Line Tools).

## Launch
- Double-click **`Launch Stroop Test.command`**. The first run builds the app, which takes about a minute.
- Or from a terminal: `swift run -c release StroopTest`

If macOS blocks the launcher, right-click it and choose **Open**. If the execute bit was lost (for example after unzipping), run `chmod +x "Launch Stroop Test.command"`.

## Data files

Saved under `data/` (or `$STROOP_DATA_DIR`). The repository ignores every CSV; participant data is never committed.

| File | Written | Rows |
| --- | --- | --- |
| `trials_<session_id>.csv` | at the end of each run | that run's trials only (practice + test), with header |
| `performance_<session_id>.csv` | at the end of each run | header + one performance row for that run |
| `stroop_trials.csv` | appended at the end of each run | every trial of every run |
| `stroop_sessions.csv` | appended at the end of each run | one performance row per run; feeds the across-session graphs |

`session_id` is `yyyyMMdd-HHmmss-xxxx` (local start time + random hex). If a log file was written by an older version with different columns, it is renamed to `stroop_trials_old_<timestamp>.csv` / `stroop_sessions_old_<timestamp>.csv` and a new log is started, so formats are never mixed. Files named `summary_<session_id>.csv` come from v0.1.0 and are no longer written.

Number format: decimal point, no thousands separator. Booleans are `1`/`0`. Empty cell = not applicable (for example no RT on a timeout).

### Trial columns (`trials_<session_id>.csv`, `stroop_trials.csv`)

| Column | Meaning |
| --- | --- |
| `session_id` | run identifier |
| `participant_name` | name from the intro form |
| `trial` | trial number within its block (1-based) |
| `block` | `practice` or `test` |
| `onset_ms` | word onset, ms since the run started (monotonic clock) |
| `onset_time` | word onset, wall clock, ISO 8601 UTC |
| `word` | text shown (`RED`, `GREEN`, `BLUE`, `YELLOW`, or `XXXX`) |
| `ink` | ink colour (`red`, `green`, `blue`, `yellow`) |
| `condition` | `congruent`, `incongruent`, or `neutral` |
| `previous_condition` | condition of the previous trial in the same block; empty for the first |
| `response` | colour chosen; empty on timeout |
| `input` | `key`, `button`, or `none` (timeout) |
| `correct` | 1 if `response` = `ink` |
| `rt_ms` | response time in ms from word onset; empty on timeout |
| `timeout` | 1 if no response within 3 s |
| `post_error` | 1 if the previous trial in the same block was wrong or a timeout |

### Performance columns (`performance_<session_id>.csv`, `stroop_sessions.csv`)

All performance measures use **test trials only**. RT means use correct, non-timeout trials. “Errors” are wrong answers and exclude timeouts.

| Column | Meaning |
| --- | --- |
| `session_id` | run identifier |
| `started_at` | run start, ISO 8601 UTC |
| `participant_name` | name |
| `age` | age in years |
| `english_first_language` | 1 if English is the participant's first language |
| `handedness` | `right`, `left`, or `ambidextrous` |
| `sleep_hours` | hours slept last night |
| `caffeine_servings_6h` | caffeinated drinks in the last 6 hours |
| `colour_vision` | `normal`, `deficient`, or `unsure` |
| `test_trials` | number of test trials completed (96 for a full run) |
| `correct` | correct test trials |
| `errors` | wrong answers (excluding timeouts) |
| `timeouts` | test trials with no response in 3 s |
| `accuracy` | `correct / test_trials` |
| `mean_rt_ms` | mean RT, all conditions |
| `mean_rt_congruent_ms`, `mean_rt_incongruent_ms`, `mean_rt_neutral_ms` | mean RT per condition (speed) |
| `errors_congruent`, `errors_incongruent`, `errors_neutral` | wrong answers per condition |
| `timeouts_congruent`, `timeouts_incongruent`, `timeouts_neutral` | timeouts per condition |
| `accuracy_congruent`, `accuracy_incongruent`, `accuracy_neutral` | proportion correct per condition |
| `interference_ms` | `mean_rt_incongruent_ms − mean_rt_congruent_ms` |
| `alpha` | significance threshold used (0.05) |

Then six column groups, one per comparison, with these prefixes:

| Prefix | Comparison |
| --- | --- |
| `rt_incongruent_vs_congruent` | RT, incongruent − congruent |
| `rt_incongruent_vs_neutral` | RT, incongruent − neutral |
| `rt_neutral_vs_congruent` | RT, neutral − congruent |
| `errors_incongruent_vs_congruent` | error rate, incongruent − congruent |
| `errors_incongruent_vs_neutral` | error rate, incongruent − neutral |
| `errors_neutral_vs_congruent` | error rate, neutral − congruent |

Each prefix has six columns:

| Suffix | Meaning |
| --- | --- |
| `_diff` | first − second condition: ms for RT, proportion (0–1) for errors |
| `_test` | `welch_t` or `two_proportion_z`; empty if the test could not run |
| `_stat` | t or z statistic |
| `_df` | Welch degrees of freedom (empty for z) |
| `_p` | two-tailed p value |
| `_significant` | 1 only if the test ran and `_p` < `alpha`; otherwise 0 |

## Code map

| Path | Role |
| --- | --- |
| `Sources/StroopCore/TrialGenerator.swift` | balanced, seeded trial lists |
| `Sources/StroopCore/SessionEngine.swift` | trial state machine and RT capture |
| `Sources/StroopCore/Scoring.swift` | per-run summary, per-condition errors and RT |
| `Sources/StroopCore/Stats.swift` | Welch t, two-proportion z, condition comparisons |
| `Sources/StroopCore/Participant.swift` | participant fields and validation |
| `Sources/StroopCore/CSV.swift` | CSV formats and `DataStore` (per-run files and logs) |
| `Sources/StroopCore/History.swift` | reads `stroop_sessions.csv` for the across-session graphs |
| `Sources/StroopTest/ContentView.swift` | intro form, trial screen, results, comparisons |
| `Sources/StroopTest/GraphPanel.swift` | the four charts |

## Tests
`swift test` covers trial generation, the session state machine, scoring, participant validation, the statistical tests (against hand-computed reference values), significance marking, CSV formats and parsing, per-run and log files, log rotation, and the across-session history (all in `StroopCore`).

With Command Line Tools only (no Xcode), some toolchains fail with `plugin for module 'TestingMacros' not found`. Point the compiler at the plugin:

```sh
swift test -Xswiftc -plugin-path -Xswiftc /Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing
```
