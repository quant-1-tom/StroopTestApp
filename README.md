# Stroop Test

A small macOS SwiftUI Stroop task. Name the **ink colour** and ignore the word.

- Colours: red, green, blue, yellow. Conditions: congruent, incongruent, neutral (`XXXX`).
- 12 practice trials with feedback, then 96 balanced, shuffled test trials.
- Each trial: a 500 ms `+` fixation, then the word. RT runs from word onset to the first response. You have 3 s to answer.
- Respond with the **R G B Y** keys or the four colour buttons. Keys are ignored during fixation. Esc ends a session.
- Results show mean RT, accuracy, and interference (incongruent − congruent).

## Requirements
macOS 14+ with Swift 5.10+ (Xcode or Command Line Tools).

## Launch
- Double-click **`Launch Stroop Test.command`**. The first run builds the app, which takes about a minute.
- Or from a terminal: `swift run -c release StroopTest`

If macOS blocks the launcher, right-click it and choose **Open**. If the execute bit was lost (for example after unzipping), run `chmod +x "Launch Stroop Test.command"`.

## Data
Saved under `data/` (or `$STROOP_DATA_DIR`):
- `stroop_trials.csv`: one row per trial, appended across sessions. Columns: session_id, trial, block, onset_ms, onset_time, word, ink, condition, previous_condition, response, input, correct, rt_ms, timeout, post_error.
- `summary_<session_id>.csv`: one row per session.

## Tests
`swift test` covers trial generation, the session state machine, scoring and CSV output (all in `StroopCore`).
