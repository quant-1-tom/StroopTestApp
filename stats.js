/* Stroop web test: statistics. Pure functions, no dependencies.
   Student t distribution via the regularised incomplete beta function
   (Numerical Recipes continued fraction), same method as the Swift app. */
(function (root) {
  "use strict";

  // ln Γ(x), Lanczos approximation (g = 7, n = 9), valid for x > 0.
  const LANCZOS = [0.99999999999980993, 676.5203681218851, -1259.1392167224028,
    771.32342877765313, -176.61502916214059, 12.507343278686905,
    -0.13857109526572012, 9.9843695780195716e-6, 1.5056327351493116e-7];
  function logGamma(x) {
    if (x < 0.5) return Math.log(Math.PI / Math.sin(Math.PI * x)) - logGamma(1 - x);
    x -= 1;
    let a = LANCZOS[0];
    const t = x + 7.5;
    for (let i = 1; i < 9; i++) a += LANCZOS[i] / (x + i);
    return 0.5 * Math.log(2 * Math.PI) + (x + 0.5) * Math.log(t) - t + Math.log(a);
  }

  function betacf(a, b, x) {
    const maxIter = 300, eps = 3e-14, fpmin = 1e-300;
    const qab = a + b, qap = a + 1, qam = a - 1;
    let c = 1, d = 1 - qab * x / qap;
    if (Math.abs(d) < fpmin) d = fpmin;
    d = 1 / d;
    let h = d;
    for (let m = 1; m <= maxIter; m++) {
      const m2 = 2 * m;
      let aa = m * (b - m) * x / ((qam + m2) * (a + m2));
      d = 1 + aa * d; if (Math.abs(d) < fpmin) d = fpmin;
      c = 1 + aa / c; if (Math.abs(c) < fpmin) c = fpmin;
      d = 1 / d; h *= d * c;
      aa = -(a + m) * (qab + m) * x / ((a + m2) * (qap + m2));
      d = 1 + aa * d; if (Math.abs(d) < fpmin) d = fpmin;
      c = 1 + aa / c; if (Math.abs(c) < fpmin) c = fpmin;
      d = 1 / d;
      const del = d * c;
      h *= del;
      if (Math.abs(del - 1) < eps) break;
    }
    return h;
  }

  // Regularised incomplete beta I_x(a, b).
  function incompleteBeta(a, b, x) {
    if (x <= 0) return 0;
    if (x >= 1) return 1;
    const bt = Math.exp(logGamma(a + b) - logGamma(a) - logGamma(b) + a * Math.log(x) + b * Math.log(1 - x));
    if (x < (a + 1) / (a + b + 2)) return bt * betacf(a, b, x) / a;
    return 1 - bt * betacf(b, a, 1 - x) / b;
  }

  // Two-tailed p for Student t with df degrees of freedom.
  function tTwoTailedP(t, df) {
    if (!(df > 0) || Number.isNaN(t)) return NaN;
    if (!Number.isFinite(t)) return 0;
    return incompleteBeta(df / 2, 0.5, df / (df + t * t));
  }

  // Critical t for a two-tailed test at level alpha (bisection on the p function).
  function tCritical(df, alpha) {
    if (!(df > 0)) return NaN;
    let lo = 0, hi = 1000;
    for (let i = 0; i < 200; i++) {
      const mid = (lo + hi) / 2;
      if (tTwoTailedP(mid, df) > alpha) lo = mid; else hi = mid;
    }
    return (lo + hi) / 2;
  }

  function mean(xs) { return xs.length ? xs.reduce((s, v) => s + v, 0) / xs.length : NaN; }
  function sd(xs) {
    if (xs.length < 2) return NaN;
    const m = mean(xs);
    return Math.sqrt(xs.reduce((s, v) => s + (v - m) * (v - m), 0) / (xs.length - 1));
  }
  function se(xs) { return xs.length < 2 ? NaN : sd(xs) / Math.sqrt(xs.length); }

  // Mean with 95% t confidence interval half-width.
  function meanCI(xs, alpha) {
    alpha = alpha || 0.05;
    const n = xs.length, m = mean(xs), s = se(xs);
    const half = n >= 2 ? tCritical(n - 1, alpha) * s : NaN;
    return { n, mean: m, sd: sd(xs), se: s, ciHalf: half };
  }

  // Wilson score interval for a proportion k / n (95%).
  function wilson(k, n) {
    if (n === 0) return { p: NaN, lo: NaN, hi: NaN };
    const z = 1.959963984540054, p = k / n;
    const den = 1 + z * z / n;
    const centre = (p + z * z / (2 * n)) / den;
    const half = z * Math.sqrt(p * (1 - p) / n + z * z / (4 * n * n)) / den;
    return { p, lo: Math.max(0, centre - half), hi: Math.min(1, centre + half) };
  }

  // Paired t-test on differences d_i = a_i - b_i. Returns null if it cannot be computed
  // (fewer than 2 pairs, or all differences identical so SD = 0).
  function pairedT(a, b, alpha) {
    alpha = alpha || 0.05;
    if (a.length !== b.length) throw new Error("pairedT: unequal lengths");
    const n = a.length;
    if (n < 2) return null;
    const d = a.map((v, i) => v - b[i]);
    const md = mean(d), sdd = sd(d);
    if (!(sdd > 0)) return null;
    const t = md / (sdd / Math.sqrt(n));
    const df = n - 1;
    const p = tTwoTailedP(t, df);
    const tc = tCritical(df, alpha);
    return { n, df, t, p, meanDiff: md, sdDiff: sdd, ciLo: md - tc * sdd / Math.sqrt(n), ciHi: md + tc * sdd / Math.sqrt(n), alpha };
  }

  root.StroopStats = { logGamma, incompleteBeta, tTwoTailedP, tCritical, mean, sd, se, meanCI, wilson, pairedT };
})(typeof window !== "undefined" ? window : this);
