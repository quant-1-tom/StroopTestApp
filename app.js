/* Stroop web test: task, storage, exports, charts. No dependencies, no network. */
(function () {
  "use strict";
  const S = window.StroopStats;

  // ---------- constants ----------
  const INKS = ["red", "green", "blue", "yellow"];
  const INK_HEX = { red: "#e0302a", green: "#1f9d3a", blue: "#2f6fe8", yellow: "#f2d00f" };
  const KEYMAP = { r: "red", g: "green", b: "blue", y: "yellow" };
  const NEUTRAL_WORD = "XXXX";
  const CONDITIONS = ["congruent", "incongruent", "neutral"];
  const COND_COLOR = { congruent: "#3a7d44", incongruent: "#c0392b", neutral: "#7f8c8d" };
  const LENGTHS = { standard: { practicePerCell: 1, testPerCell: 8 }, short: { practicePerCell: 0.5, testPerCell: 2 } };
  const FIXATION_MS = 500, TIMEOUT_MS = 4000, ITI_MS = 400, FEEDBACK_MS = 700;
  const FAST_MS = 200, MIN_KEPT = 10, ALPHA = 0.05;
  const STORE_KEY = "stroopweb.v1.sessions";
  const PROFILE_KEY = "stroopweb.v1.lastProfile";

  const $ = (id) => document.getElementById(id);

  // ---------- trial generation ----------
  function shuffle(a) {
    const arr = a.slice();
    const rnd = new Uint32Array(arr.length);
    crypto.getRandomValues(rnd);
    for (let i = arr.length - 1; i > 0; i--) {
      const j = rnd[i] % (i + 1);
      [arr[i], arr[j]] = [arr[j], arr[i]];
    }
    return arr;
  }

  // Balanced set: perCell trials for each ink x condition. Incongruent distractor words
  // rotate through the other three colours (offset 1,2,3,...) as in the desktop app.
  // perCell 0.5 (short practice): 6 trials, every ink once and every condition twice.
  function balancedSet(block, perCell) {
    const out = [];
    if (perCell < 1) {
      const order = shuffle(INKS);
      const conds = shuffle(["congruent", "congruent", "incongruent", "incongruent", "neutral", "neutral"]);
      for (let k = 0; k < 6; k++) {
        const ink = order[k % 4];
        out.push(makeSpec(block, ink, conds[k], 1 + (k % 3)));
      }
      return out;
    }
    INKS.forEach((ink) => {
      for (let k = 0; k < perCell; k++) {
        out.push(makeSpec(block, ink, "congruent"));
        out.push(makeSpec(block, ink, "neutral"));
        out.push(makeSpec(block, ink, "incongruent", 1 + (k % 3)));
      }
    });
    return out;
  }
  function makeSpec(block, ink, condition, offset) {
    let word;
    if (condition === "congruent") word = ink.toUpperCase();
    else if (condition === "neutral") word = NEUTRAL_WORD;
    else word = INKS[(INKS.indexOf(ink) + offset) % 4].toUpperCase();
    return { block, word, ink, condition };
  }
  function makeBlock(block, perCell) {
    // Shuffle, avoiding more than 3 identical inks in a row where possible.
    let best = null;
    for (let tries = 0; tries < 50; tries++) {
      const s = shuffle(balancedSet(block, perCell));
      let run = 1, ok = true;
      for (let i = 1; i < s.length; i++) {
        run = s[i].ink === s[i - 1].ink ? run + 1 : 1;
        if (run > 3) { ok = false; break; }
      }
      best = s;
      if (ok) break;
    }
    return best.map((t, i) => Object.assign(t, { trial: i + 1 }));
  }

  // ---------- storage ----------
  function loadSessions() {
    try {
      const v = JSON.parse(localStorage.getItem(STORE_KEY) || "[]");
      return Array.isArray(v) ? v : [];
    } catch (e) { return []; }
  }
  function saveSessions(list) {
    try { localStorage.setItem(STORE_KEY, JSON.stringify(list)); return true; }
    catch (e) { alert("Could not save this session in the browser (storage full or blocked). Download the files now."); return false; }
  }
  const normName = (n) => String(n || "").trim().toLowerCase();

  // ---------- scoring ----------
  function summarize(session) {
    const test = session.trials.filter((t) => t.block === "test");
    const rows = {};
    CONDITIONS.concat(["all"]).forEach((c) => {
      const ts = c === "all" ? test : test.filter((t) => t.condition === c);
      const answered = ts.filter((t) => !t.timeout);
      const errors = ts.filter((t) => t.error).length;
      const kept = ts.filter((t) => t.kept).map((t) => t.rt_ms);
      const ci = S.meanCI(kept, ALPHA);
      const w = S.wilson(errors, answered.length);
      rows[c] = {
        n_trials: ts.length, n_answered: answered.length, n_kept: kept.length,
        errors, error_rate: w.p, error_ci_lo: w.lo, error_ci_hi: w.hi,
        timeouts: ts.filter((t) => t.timeout).length, fast: ts.filter((t) => t.fast).length,
        mean: ci.mean, sd: ci.sd, se: ci.se, ciLo: ci.mean - ci.ciHalf, ciHi: ci.mean + ci.ciHalf,
      };
    });
    return { rows, test: pairedTest(test) };
  }

  // Paired t on incongruent - congruent, pairs matched by ink and order of kept trials.
  function pairedTest(test) {
    const keptC = test.filter((t) => t.kept && t.condition === "congruent");
    const keptI = test.filter((t) => t.kept && t.condition === "incongruent");
    const a = [], b = [];
    INKS.forEach((ink) => {
      const ci = keptI.filter((t) => t.ink === ink), cc = keptC.filter((t) => t.ink === ink);
      for (let k = 0; k < Math.min(ci.length, cc.length); k++) { a.push(ci[k].rt_ms); b.push(cc[k].rt_ms); }
    });
    const r = S.pairedT(a, b, ALPHA);
    const enough = keptC.length >= MIN_KEPT && keptI.length >= MIN_KEPT;
    let verdict;
    if (!r) verdict = "cannot compute";
    else if (!enough) verdict = "not enough kept trials";
    else verdict = r.p < ALPHA ? "significant" : "not significant";
    return { result: r, nKeptC: keptC.length, nKeptI: keptI.length, nPairs: a.length, enough, verdict };
  }

  // Across sessions with the same name: one pair = that session's incongruent and congruent mean.
  function crossSessionTest(sessions) {
    const ok = sessions.filter((s) => s.summary.rows.congruent.n_kept >= MIN_KEPT && s.summary.rows.incongruent.n_kept >= MIN_KEPT);
    const a = ok.map((s) => s.summary.rows.incongruent.mean), b = ok.map((s) => s.summary.rows.congruent.mean);
    const r = ok.length >= 2 ? S.pairedT(a, b, ALPHA) : null;
    return { n: ok.length, result: r, verdict: !r ? "cannot compute" : (r.p < ALPHA ? "significant" : "not significant") };
  }

  // ---------- CSV ----------
  function csvCell(v, isText) {
    if (v === null || v === undefined || (typeof v === "number" && !Number.isFinite(v))) return "";
    let s = String(v);
    if (isText && /^[=+\-@\t\r]/.test(s)) s = "'" + s; // spreadsheet formula guard
    if (/[",\n\r]/.test(s)) s = '"' + s.replace(/"/g, '""') + '"';
    return s;
  }
  const r1 = (x) => (Number.isFinite(x) ? Math.round(x * 10) / 10 : "");
  const r4 = (x) => (Number.isFinite(x) ? Math.round(x * 10000) / 10000 : "");

  const TRIAL_COLS = ["session_id", "participant", "block", "trial", "word", "ink", "condition", "response", "response_method",
    "correct", "error", "timeout", "rt_ms", "fast", "kept", "exclusion", "onset_ms", "timestamp"];
  function trialsCSV(s) {
    const lines = [TRIAL_COLS.join(",")];
    s.trials.forEach((t) => {
      lines.push([
        csvCell(s.id), csvCell(s.profile.name, true), t.block, t.trial, t.word, t.ink, t.condition, t.response || "",
        t.method, t.correct ? 1 : 0, t.error ? 1 : 0, t.timeout ? 1 : 0, r1(t.rt_ms), t.fast ? 1 : 0, t.kept ? 1 : 0,
        t.exclusion, r1(t.onset_ms), t.timestamp,
      ].join(","));
    });
    return lines.join("\r\n") + "\r\n";
  }

  const PERF_COLS = ["session_id", "participant", "age", "english_first_language", "handedness", "sleep_hours", "caffeine",
    "colour_vision", "test_length", "started_at", "finished_at", "row", "n_trials", "n_answered", "n_kept", "errors",
    "error_rate", "error_ci_lo", "error_ci_hi", "timeouts", "fast", "mean_rt_ms", "sd_rt_ms", "se_rt_ms", "ci95_lo",
    "ci95_hi", "n_pairs", "mean_diff_ms", "t", "df", "p", "alpha", "verdict"];
  function perfCSV(s) {
    const p = s.profile, sum = s.summary;
    const head = [csvCell(s.id), csvCell(p.name, true), p.age, p.english_first ? 1 : 0, p.handedness, p.sleep, csvCell(p.caffeine, true),
      p.colour_vision, s.length, s.startedAt, s.finishedAt];
    const lines = [PERF_COLS.join(",")];
    CONDITIONS.concat(["all"]).forEach((c) => {
      const r = sum.rows[c];
      lines.push(head.concat([c, r.n_trials, r.n_answered, r.n_kept, r.errors, r4(r.error_rate), r4(r.error_ci_lo), r4(r.error_ci_hi),
        r.timeouts, r.fast, r1(r.mean), r1(r.sd), r1(r.se), r1(r.ciLo), r1(r.ciHi), "", "", "", "", "", "", ""]).join(","));
    });
    const tt = sum.test, tr = tt.result;
    lines.push(head.concat(["paired_t_incongruent_minus_congruent", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
      tt.nPairs, tr ? r1(tr.meanDiff) : "", tr ? tr.t.toFixed(4) : "", tr ? tr.df : "", tr ? fmtPcsv(tr.p) : "", ALPHA, csvCell(tt.verdict)]).join(","));
    return lines.join("\r\n") + "\r\n";
  }
  function fmtPcsv(p) { return p < 1e-6 ? p.toExponential(3) : p.toFixed(6); }

  function safeName(n) { return (String(n).replace(/[^A-Za-z0-9_-]+/g, "_").slice(0, 30) || "anon"); }
  function download(filename, text) {
    const blob = new Blob([text], { type: "text/csv;charset=utf-8" });
    const url = URL.createObjectURL(blob);
    const a = document.createElement("a");
    a.href = url; a.download = filename; a.style.display = "none";
    document.body.appendChild(a); a.click();
    setTimeout(() => { URL.revokeObjectURL(url); a.remove(); }, 2000);
  }
  const trialsFile = (s) => `stroop_trials_${safeName(s.profile.name)}_${s.id}.csv`;
  const perfFile = (s) => `stroop_performance_${safeName(s.profile.name)}_${s.id}.csv`;
  function downloadTrials(s) { download(trialsFile(s), trialsCSV(s)); }
  function downloadPerf(s) { download(perfFile(s), perfCSV(s)); }

  // ---------- run state ----------
  let run = null;       // current run
  let current = null;   // current trial state
  let lastSession = null;

  function show(id) {
    ["screen-start", "screen-instructions", "screen-task", "screen-between", "screen-results"].forEach((s) => { $(s).hidden = s !== id; });
    const inTask = id === "screen-task";
    $("sessions").hidden = inTask; $("about").hidden = inTask;
    window.scrollTo(0, 0);
  }

  function newId() {
    const d = new Date();
    const pad = (n) => String(n).padStart(2, "0");
    const rnd = Array.from(crypto.getRandomValues(new Uint8Array(3)), (b) => b.toString(16).padStart(2, "0")).join("");
    return `${d.getFullYear()}${pad(d.getMonth() + 1)}${pad(d.getDate())}-${pad(d.getHours())}${pad(d.getMinutes())}${pad(d.getSeconds())}-${rnd}`;
  }

  function readForm() {
    const name = $("f-name").value.trim();
    const age = Number($("f-age").value);
    const sleep = Number($("f-sleep").value);
    const errs = [];
    if (!name) errs.push("name");
    if (!$("f-age").value || !Number.isInteger(age) || age < 5 || age > 120) errs.push("age (5–120)");
    if (!$("f-hand").value) errs.push("handedness");
    if ($("f-sleep").value === "" || !(sleep >= 0 && sleep <= 24)) errs.push("sleep hours (0–24)");
    if (!$("f-caffeine").value) errs.push("caffeine");
    if (!$("f-vision").value) errs.push("colour vision");
    if (errs.length) return { error: "Please fill in: " + errs.join(", ") + "." };
    return { profile: { name, age, english_first: $("f-english").checked, handedness: $("f-hand").value, sleep,
      caffeine: $("f-caffeine").value, colour_vision: $("f-vision").value }, length: $("f-length").value };
  }

  function startRun(profile, length) {
    const L = LENGTHS[length] || LENGTHS.standard;
    run = {
      id: newId(), profile, length, startedAt: new Date().toISOString(), t0: performance.now(),
      practice: makeBlock("practice", L.practicePerCell), test: makeBlock("test", L.testPerCell),
      trials: [], phase: "instructions",
    };
    try { localStorage.setItem(PROFILE_KEY, JSON.stringify({ profile, length })); } catch (e) { /* ignore */ }
    show("screen-instructions");
  }

  function startBlock(name) {
    run.phase = name;
    run.queue = run[name].slice();
    run.blockTotal = run.queue.length;
    $("task-block").textContent = name === "practice" ? "Practice (with feedback)" : "Test";
    show("screen-task");
    $("stim").textContent = ""; $("feedback").textContent = "";
    setTimeout(nextTrial, 600);
  }

  function nextTrial() {
    if (!run) return;
    const spec = run.queue.shift();
    if (!spec) return endBlock();
    $("task-progress").textContent = `${spec.trial} / ${run.blockTotal}`;
    const stim = $("stim"), fb = $("feedback");
    fb.textContent = ""; fb.className = "feedback";
    stim.className = "stim fix"; stim.textContent = "+"; stim.style.color = "";
    stim.removeAttribute("data-ink"); stim.removeAttribute("data-condition");
    current = { spec, accepting: false, onset: null, done: false, timer: null };
    const my = current;
    setTimeout(() => {
      if (current !== my || !run) return;
      requestAnimationFrame(() => {
        if (current !== my) return;
        stim.className = "stim"; stim.textContent = spec.word; stim.style.color = INK_HEX[spec.ink];
        stim.dataset.ink = spec.ink; stim.dataset.condition = spec.condition;
        my.shownAt = performance.now();
        my.accepting = true;
        // Onset = time stamp of the next frame, i.e. when the frame with the word is presented.
        requestAnimationFrame((ts) => {
          if (my.onset === null) my.onset = ts;
          my.timer = setTimeout(() => respond(my, null, "none", null), TIMEOUT_MS - (performance.now() - my.onset));
        });
      });
    }, FIXATION_MS);
  }

  function respond(my, colour, method, evTime) {
    if (!my || my.done || !my.accepting || my !== current) return;
    my.done = true; my.accepting = false;
    clearTimeout(my.timer);
    const onset = my.onset !== null ? my.onset : my.shownAt;
    const timeout = colour === null;
    let rt = timeout ? null : (Number.isFinite(evTime) && evTime > 0 ? evTime : performance.now()) - onset;
    if (rt !== null && rt < 0) rt = 0;
    const s = my.spec;
    const correct = !timeout && colour === s.ink;
    const error = !timeout && !correct;
    const fast = rt !== null && rt < FAST_MS;
    const isTest = s.block === "test";
    const kept = isTest && correct && !fast;
    const exclusion = !isTest ? "practice" : timeout ? "timeout" : error ? "error" : fast ? "fast" : "";
    run.trials.push({
      block: s.block, trial: s.trial, word: s.word, ink: s.ink, condition: s.condition,
      response: colour, method, correct, error, timeout, rt_ms: rt, fast, kept, exclusion,
      onset_ms: onset - run.t0, timestamp: new Date().toISOString(),
    });
    const stim = $("stim"), fb = $("feedback");
    stim.textContent = ""; stim.removeAttribute("data-ink");
    if (s.block === "practice") {
      if (timeout) { fb.textContent = "Too slow"; fb.className = "feedback bad"; }
      else if (correct) { fb.textContent = fast ? "Correct, but too fast to count" : `Correct (${Math.round(rt)} ms)`; fb.className = "feedback ok"; }
      else { fb.textContent = `Wrong: the ink was ${s.ink}`; fb.className = "feedback bad"; }
      setTimeout(() => { fb.textContent = ""; setTimeout(nextTrial, ITI_MS); }, FEEDBACK_MS);
    } else {
      setTimeout(nextTrial, ITI_MS);
    }
  }

  function endBlock() {
    current = null;
    if (run.phase === "practice") {
      const pr = run.trials.filter((t) => t.block === "practice");
      const c = pr.filter((t) => t.correct).length;
      $("practice-summary").textContent = `You got ${c} of ${pr.length} practice trials right.` +
        (c < pr.length * 0.7 ? " Take your time: answer the INK colour, not the word." : "");
      run.phase = "between";
      show("screen-between");
    } else {
      finishRun();
    }
  }

  function finishRun() {
    const s = { id: run.id, profile: run.profile, length: run.length, startedAt: run.startedAt,
      finishedAt: new Date().toISOString(), trials: run.trials, version: 1 };
    s.summary = summarize(s);
    const list = loadSessions();
    list.push(s);
    const saved = saveSessions(list);
    run = null;
    lastSession = s;
    renderResults(s);
    show("screen-results");
    renderSessions();
    $("dl-status").textContent = (saved ? "Saved in this browser. " : "Not saved in browser storage. ") + "Click Export to download this run's files.";
    $("btn-export").focus();
  }

  function abortRun() {
    if (!run) return;
    if (!confirm("Abandon this run? It will not be saved.")) return;
    if (current) { clearTimeout(current.timer); current.done = true; }
    current = null; run = null;
    show("screen-start");
  }

  // ---------- input ----------
  document.addEventListener("keydown", (e) => {
    if (e.key === "Escape" && run) { e.preventDefault(); abortRun(); return; }
    if (!run) return;
    if ((e.key === " " || e.key === "Enter") && !e.repeat) {
      if (!$("screen-instructions").hidden) { e.preventDefault(); startBlock("practice"); return; }
      if (!$("screen-between").hidden) { e.preventDefault(); startBlock("test"); return; }
    }
    if (e.repeat || $("screen-task").hidden) return;
    const colour = KEYMAP[(e.key || "").toLowerCase()];
    if (colour && current && current.accepting) { e.preventDefault(); respond(current, colour, "key", e.timeStamp); }
  });
  document.querySelectorAll(".rbtn").forEach((b) => {
    b.addEventListener("pointerdown", (e) => {
      e.preventDefault();
      if (current && current.accepting) respond(current, b.dataset.resp, "button", e.timeStamp);
    });
    b.addEventListener("click", (e) => e.preventDefault());
  });

  // ---------- rendering helpers ----------
  function el(tag, attrs, text) {
    const n = document.createElement(tag);
    if (attrs) Object.keys(attrs).forEach((k) => n.setAttribute(k, attrs[k]));
    if (text !== undefined) n.textContent = text;
    return n;
  }
  const fmt = (x, d) => (Number.isFinite(x) ? x.toFixed(d === undefined ? 0 : d) : "–");
  const pct = (x) => (Number.isFinite(x) ? (x * 100).toFixed(1) + "%" : "–");
  function fmtP(p) { return p < 0.001 ? "< .001 (" + p.toExponential(2) + ")" : "= " + p.toFixed(4); }
  const esc = (s) => String(s).replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));

  // SVG bar chart with error bars. items: [{label, value, lo, hi, color, note}]
  function barChart(items, opts) {
    const W = 420, H = 260, m = { l: 56, r: 12, t: 14, b: 40 };
    const iw = W - m.l - m.r, ih = H - m.t - m.b;
    const finite = items.flatMap((d) => [d.value, d.hi]).filter(Number.isFinite);
    let ymax = finite.length ? Math.max(...finite) : 1;
    if (opts.max) ymax = Math.min(opts.max, Math.max(ymax, opts.minMax || 0));
    ymax = niceMax(ymax || (opts.minMax || 1));
    const y = (v) => m.t + ih - (v / ymax) * ih;
    let s = `<svg viewBox="0 0 ${W} ${H}" role="img" aria-label="${esc(opts.title)}">`;
    const ticks = 5;
    for (let i = 0; i <= ticks; i++) {
      const v = (ymax * i) / ticks, yy = y(v);
      s += `<line x1="${m.l}" x2="${W - m.r}" y1="${yy}" y2="${yy}" stroke="#eee"/>`;
      s += `<text x="${m.l - 6}" y="${yy + 4}" text-anchor="end">${esc(opts.tick(v))}</text>`;
    }
    s += `<text transform="translate(14 ${m.t + ih / 2}) rotate(-90)" text-anchor="middle">${esc(opts.ylabel)}</text>`;
    const bw = iw / items.length;
    items.forEach((d, i) => {
      const cx = m.l + bw * (i + 0.5);
      if (Number.isFinite(d.value)) {
        s += `<rect x="${cx - bw * 0.3}" y="${y(d.value)}" width="${bw * 0.6}" height="${m.t + ih - y(d.value)}" fill="${d.color}" opacity="0.85"/>`;
        if (Number.isFinite(d.lo) && Number.isFinite(d.hi)) {
          const lo = Math.max(0, d.lo), hi = Math.min(ymax, d.hi);
          s += `<line x1="${cx}" x2="${cx}" y1="${y(lo)}" y2="${y(hi)}" stroke="#111" stroke-width="1.5"/>`;
          s += `<line x1="${cx - 8}" x2="${cx + 8}" y1="${y(hi)}" y2="${y(hi)}" stroke="#111" stroke-width="1.5"/>`;
          s += `<line x1="${cx - 8}" x2="${cx + 8}" y1="${y(lo)}" y2="${y(lo)}" stroke="#111" stroke-width="1.5"/>`;
        }
        const top = Number.isFinite(d.hi) ? Math.min(ymax, Math.max(d.value, d.hi)) : d.value;
        s += `<text x="${cx}" y="${Math.max(m.t + 10, y(top) - 5)}" text-anchor="middle" font-size="11" font-weight="600">${esc(opts.valueLabel(d.value))}</text>`;
      } else {
        s += `<text x="${cx}" y="${m.t + ih - 6}" text-anchor="middle" fill="#999">no data</text>`;
      }
      s += `<text x="${cx}" y="${H - m.b + 16}" text-anchor="middle">${esc(d.label)}</text>`;
      if (d.note) s += `<text x="${cx}" y="${H - m.b + 30}" text-anchor="middle" font-size="10" fill="#777">${esc(d.note)}</text>`;
    });
    s += `<line x1="${m.l}" x2="${W - m.r}" y1="${m.t + ih}" y2="${m.t + ih}" stroke="#555"/>`;
    return s + "</svg>";
  }
  function niceMax(v) {
    if (!(v > 0)) return 1;
    const p = Math.pow(10, Math.floor(Math.log10(v)));
    for (const f of [1, 1.2, 1.5, 2, 2.5, 3, 4, 5, 6, 8, 10]) if (f * p >= v * 1.05) return f * p;
    return 10 * p;
  }

  // Trend chart: one line per condition across sessions with CI bars.
  function trendChart(sessions) {
    const W = 860, H = 280, m = { l: 60, r: 120, t: 14, b: 46 };
    const iw = W - m.l - m.r, ih = H - m.t - m.b;
    const n = sessions.length;
    const vals = sessions.flatMap((s) => CONDITIONS.flatMap((c) => [s.summary.rows[c].mean, s.summary.rows[c].ciHi])).filter(Number.isFinite);
    const ymax = niceMax(vals.length ? Math.max(...vals) : 1000);
    const x = (i) => m.l + (n === 1 ? iw / 2 : (iw * i) / (n - 1));
    const y = (v) => m.t + ih - (v / ymax) * ih;
    let s = `<svg viewBox="0 0 ${W} ${H}" role="img" aria-label="Session trend">`;
    for (let i = 0; i <= 5; i++) {
      const v = (ymax * i) / 5;
      s += `<line x1="${m.l}" x2="${m.l + iw}" y1="${y(v)}" y2="${y(v)}" stroke="#eee"/><text x="${m.l - 6}" y="${y(v) + 4}" text-anchor="end">${Math.round(v)}</text>`;
    }
    s += `<text transform="translate(14 ${m.t + ih / 2}) rotate(-90)" text-anchor="middle">Mean RT (ms)</text>`;
    const off = { congruent: -6, incongruent: 0, neutral: 6 };
    CONDITIONS.forEach((c, ci) => {
      const pts = sessions.map((ss, i) => [x(i) + off[c], ss.summary.rows[c]]).filter((p) => Number.isFinite(p[1].mean));
      if (pts.length > 1) s += `<polyline fill="none" stroke="${COND_COLOR[c]}" stroke-width="2" points="${pts.map((p) => `${p[0]},${y(p[1].mean)}`).join(" ")}"/>`;
      pts.forEach((p) => {
        const r = p[1];
        if (Number.isFinite(r.ciLo)) s += `<line x1="${p[0]}" x2="${p[0]}" y1="${y(Math.max(0, r.ciLo))}" y2="${y(Math.min(ymax, r.ciHi))}" stroke="${COND_COLOR[c]}" stroke-width="1.3"/>`;
        s += `<circle cx="${p[0]}" cy="${y(r.mean)}" r="4" fill="${COND_COLOR[c]}"/>`;
      });
      s += `<rect x="${m.l + iw + 16}" y="${m.t + 10 + ci * 20}" width="12" height="12" fill="${COND_COLOR[c]}"/><text x="${m.l + iw + 32}" y="${m.t + 20 + ci * 20}">${c}</text>`;
    });
    sessions.forEach((ss, i) => {
      const d = new Date(ss.startedAt);
      s += `<text x="${x(i)}" y="${H - m.b + 16}" text-anchor="middle">#${i + 1}</text>`;
      s += `<text x="${x(i)}" y="${H - m.b + 30}" text-anchor="middle" font-size="10" fill="#777">${esc(d.toLocaleDateString(undefined, { month: "short", day: "numeric" }))} ${esc(d.toLocaleTimeString(undefined, { hour: "2-digit", minute: "2-digit" }))}</text>`;
    });
    s += `<line x1="${m.l}" x2="${m.l + iw}" y1="${m.t + ih}" y2="${m.t + ih}" stroke="#555"/>`;
    return s + "</svg>";
  }

  function ttestHTML(tt, label) {
    const r = tt.result;
    const cls = tt.verdict === "significant" ? "sig" : tt.verdict === "not significant" ? "ns" : "na";
    let h = `<div><strong>${esc(label)}</strong></div>`;
    if (!r) {
      h += `<div>Kept trials: congruent ${tt.nKeptC}, incongruent ${tt.nKeptI}; pairs ${tt.nPairs}. The test cannot be computed (needs ≥ 2 pairs with non-zero variance). No p-value.</div>`;
    } else {
      h += `<div>Test: paired t-test, two-tailed, alpha = ${ALPHA}. Pairs matched by ink and order: n = ${r.n}.</div>`;
      h += `<div>Mean difference (incongruent − congruent) = ${fmt(r.meanDiff, 1)} ms, 95% CI [${fmt(r.ciLo, 1)}, ${fmt(r.ciHi, 1)}]</div>`;
      h += `<div><em>t</em>(${r.df}) = ${r.t.toFixed(3)}, <em>p</em> ${fmtP(r.p)}</div>`;
      h += `<div>Kept trials: congruent ${tt.nKeptC}, incongruent ${tt.nKeptI} (need ≥ ${MIN_KEPT} each).</div>`;
    }
    h += `<div>Result: <span class="verdict ${cls}">${esc(tt.verdict)}</span>` +
      (tt.verdict === "not enough kept trials" ? ` (p shown for information only; fewer than ${MIN_KEPT} kept trials in a condition)` : "") + `</div>`;
    return h;
  }

  function renderResults(s) {
    const R = s.summary.rows, tt = s.summary.test;
    const interf = R.incongruent.mean - R.congruent.mean;
    $("results-summary").textContent =
      `${s.profile.name}: ${R.all.n_trials} test trials, ${R.all.n_kept} kept, ${R.all.errors} errors, ${R.all.timeouts} timeouts, ${R.all.fast} fast (< ${FAST_MS} ms). ` +
      `Mean RT: congruent ${fmt(R.congruent.mean)} ms, neutral ${fmt(R.neutral.mean)} ms, incongruent ${fmt(R.incongruent.mean)} ms. ` +
      `Interference (incongruent − congruent means) = ${fmt(interf)} ms.`;
    $("ttest").innerHTML = ttestHTML(tt, `Paired t-test, this run: incongruent minus congruent RT (participant: ${s.profile.name})`);
    $("chart-rt").innerHTML = barChart(CONDITIONS.map((c) => ({ label: c, value: R[c].mean, lo: R[c].ciLo, hi: R[c].ciHi, color: COND_COLOR[c], note: `n kept = ${R[c].n_kept}` })),
      { title: "Mean RT by condition", ylabel: "Mean RT (ms)", tick: (v) => String(Math.round(v)), valueLabel: (v) => Math.round(v) + " ms" });
    $("chart-err").innerHTML = barChart(CONDITIONS.map((c) => ({ label: c, value: R[c].error_rate, lo: R[c].error_ci_lo, hi: R[c].error_ci_hi, color: COND_COLOR[c], note: `${R[c].errors}/${R[c].n_answered}` })),
      { title: "Error rate by condition", ylabel: "Error rate", max: 1, minMax: 0.1, tick: (v) => Math.round(v * 100) + "%", valueLabel: (v) => (v * 100).toFixed(1) + "%" });
    const same = loadSessions().filter((x) => normName(x.profile.name) === normName(s.profile.name));
    $("trend-caption").textContent = `Session trend for “${s.profile.name}” in this browser (${same.length} session${same.length === 1 ? "" : "s"}): mean RT by condition per session, bars = 95% CI`;
    $("chart-trend").innerHTML = trendChart(same);
    const cs = crossSessionTest(same);
    if (cs.n >= 2) {
      const r = cs.result;
      $("cross-session").hidden = false;
      $("cross-session").innerHTML = `<div><strong>Across sessions for this name</strong> (paired t-test on session means, incongruent − congruent; ${cs.n} sessions with ≥ ${MIN_KEPT} kept trials per condition)</div>` +
        (r ? `<div>Mean difference = ${fmt(r.meanDiff, 1)} ms; <em>t</em>(${r.df}) = ${r.t.toFixed(3)}, <em>p</em> ${fmtP(r.p)}, two-tailed, alpha = ${ALPHA}. Result: <span class="verdict ${cs.verdict === "significant" ? "sig" : "ns"}">${cs.verdict}</span></div>`
          : `<div>Cannot compute (zero variance). No p-value.</div>`);
    } else {
      $("cross-session").hidden = false;
      $("cross-session").textContent = `Across-session test: needs at least 2 sessions under this name with ≥ ${MIN_KEPT} kept trials per condition (have ${cs.n}).`;
    }
  }

  function renderSessions() {
    const list = loadSessions();
    const box = $("sessions-table");
    box.textContent = "";
    $("btn-clear").hidden = list.length === 0;
    if (!list.length) { box.appendChild(el("p", { class: "small" }, "No sessions saved yet.")); return; }
    const t = el("table");
    const hr = el("tr");
    ["Started", "Name", "Length", "Congruent", "Neutral", "Incongruent", "Interference", "Errors", "t-test", "Files", ""].forEach((h) => hr.appendChild(el("th", null, h)));
    t.appendChild(hr);
    list.slice().reverse().forEach((s) => {
      const R = s.summary.rows, tt = s.summary.test;
      const tr = el("tr");
      [new Date(s.startedAt).toLocaleString(), s.profile.name, s.length, fmt(R.congruent.mean) + " ms", fmt(R.neutral.mean) + " ms",
        fmt(R.incongruent.mean) + " ms", fmt(R.incongruent.mean - R.congruent.mean) + " ms", pct(R.all.error_rate),
        tt.result ? `p = ${tt.result.p.toPrecision(3)} (${tt.verdict})` : tt.verdict].forEach((v) => tr.appendChild(el("td", null, v)));
      const files = el("td");
      const b1 = el("button", { class: "small", type: "button" }, "trials");
      b1.onclick = () => downloadTrials(s);
      const b2 = el("button", { class: "small", type: "button" }, "performance");
      b2.onclick = () => downloadPerf(s);
      const b3 = el("button", { class: "small", type: "button" }, "graphs");
      b3.onclick = () => { lastSession = s; renderResults(s); $("dl-status").textContent = ""; show("screen-results"); };
      files.append(b1, " ", b2, " ", b3);
      tr.appendChild(files);
      const del = el("td");
      const bd = el("button", { class: "small", type: "button", title: "Delete this session" }, "delete");
      bd.onclick = () => {
        if (!confirm("Delete this saved session from this browser?")) return;
        saveSessions(loadSessions().filter((x) => x.id !== s.id));
        renderSessions();
      };
      del.appendChild(bd);
      tr.appendChild(del);
      t.appendChild(tr);
    });
    box.appendChild(t);
  }

  // ---------- wiring ----------
  $("start-form").addEventListener("submit", (e) => {
    e.preventDefault();
    const r = readForm();
    if (r.error) { $("form-error").textContent = r.error; $("form-error").hidden = false; return; }
    $("form-error").hidden = true;
    startRun(r.profile, r.length);
  });
  $("btn-start-practice").addEventListener("click", () => startBlock("practice"));
  $("btn-start-test").addEventListener("click", () => startBlock("test"));
  $("btn-again").addEventListener("click", () => { show("screen-start"); $("f-name").focus(); });
  function exportRun(s) {
    downloadTrials(s);
    setTimeout(() => { downloadPerf(s); $("dl-status").textContent = "Exported " + trialsFile(s) + " and " + perfFile(s) + ". If one is missing, allow multiple downloads for this site and click Export again."; }, 400);
  }
  $("btn-export").addEventListener("click", () => lastSession && exportRun(lastSession));
  $("btn-clear").addEventListener("click", () => {
    if (!confirm("Delete ALL saved Stroop sessions from this browser? Download anything you need first.")) return;
    try { localStorage.removeItem(STORE_KEY); localStorage.removeItem(PROFILE_KEY); } catch (e) { /* ignore */ }
    renderSessions();
  });
  window.addEventListener("beforeunload", (e) => { if (run && run.trials.length) { e.preventDefault(); e.returnValue = ""; } });

  // Prefill the start form with the last profile used in this browser.
  try {
    const last = JSON.parse(localStorage.getItem(PROFILE_KEY) || "null");
    if (last && last.profile) {
      const p = last.profile;
      $("f-name").value = p.name || ""; $("f-age").value = p.age || ""; $("f-english").checked = !!p.english_first;
      $("f-hand").value = p.handedness || ""; $("f-sleep").value = p.sleep !== undefined ? p.sleep : "";
      $("f-caffeine").value = p.caffeine || ""; $("f-vision").value = p.colour_vision || "";
      $("f-length").value = last.length || "standard";
    }
  } catch (e) { /* ignore */ }
  renderSessions();
  show("screen-start");
})();
