// Shared data layer for the labor-flows hub mockups. Rendering lives in each mockup;
// every number a mockup shows should come from here so all twelve agree.
// Requires data.js (window.LM) loaded first. Exposes window.Hub.
(function () {
  const D = window.LM;
  if (!D) throw new Error("data.js not loaded");
  const M = D.months;
  const L = M.indexOf(D.meta.reference_month);
  const ix = (m) => M.indexOf(m);
  const MONTHS = ["January","February","March","April","May","June","July","August","September","October","November","December"];
  const MON = ["Jan","Feb","Mar","Apr","May","Jun","Jul","Aug","Sep","Oct","Nov","Dec"];
  const monthLabel = (m, short) => { const [y, mo] = m.split("-").map(Number); return (short ? MON : MONTHS)[mo - 1] + " " + y; };

  const get = (key) => D.series[key] || D.hazard[key.replace(/^h_/, "")] || null;
  const mean = (a) => { const v = a.filter((x) => x != null && isFinite(x)); return v.length ? v.reduce((s, x) => s + x, 0) / v.length : null; };
  const window_ = (arr, i, k) => arr.slice(Math.max(0, i - k + 1), i + 1);
  const avgK = (arr, i, k) => mean(window_(arr, i, k));             // trailing k-month mean, nulls skipped
  const yearMean = (arr, y) => mean(arr.slice(ix(y + "-01"), ix(y + "-12") + 1));
  // Null-safe arithmetic. JS coerces null to 0 (163615 - null = 163615), which would turn the
  // October 2025 survey gap into a fake "12-month change" equal to the level. Never do that.
  const ok = (x) => x != null && isFinite(x);
  const sub = (a, b) => (ok(a) && ok(b) ? a - b : null);
  // Year-ago base that survives the gap: month i-12 if present, else the nearest earlier month
  // with data (September 2025 when October 2025 is missing). Callers must label `from`.
  const yearBase = (arr, i) => { for (let j = i - 12; j >= i - 14; j--) if (ok(arr[j])) return { v: arr[j], from: M[j], exact: j === i - 12 }; return { v: null, from: null, exact: false }; };
  const yr = (arr, i) => { const b = yearBase(arr, i); return { chg: sub(arr[i], b.v), from: b.from, exact: b.exact }; };
  const ts = (arr, from = "2019-01", to = D.meta.reference_month) =>
    M.slice(ix(from), ix(to) + 1).map((m, j) => ({ m, date: new Date(+m.slice(0, 4), +m.slice(5) - 1, 1), v: arr[ix(from) + j] }));

  // Formatting. Inputs in thousands of people unless noted.
  const nf1 = new Intl.NumberFormat("en-US", { maximumFractionDigits: 1, minimumFractionDigits: 1 });
  const nf0 = new Intl.NumberFormat("en-US", { maximumFractionDigits: 0 });
  const fmt = {
    // Half-up rounding on exact integers: (1865/1000).toFixed(2) gives "1.86" because of binary floating point.
    people: (k) => k == null ? "n/a" : Math.abs(k) >= 1000 ? (Math.abs(k) >= 100000 ? (Math.round(k / 100) / 10).toFixed(1) : (Math.round(k / 10) / 100).toFixed(2)) + "m" : nf0.format(k) + "k",
    k: (k) => k == null ? "n/a" : nf0.format(k) + "k",
    signedK: (k) => k == null ? "n/a" : (k > 0 ? "+" : k < 0 ? "−" : "") + nf0.format(Math.abs(k)) + "k",
    pct: (x, d = 1) => x == null ? "n/a" : (x).toFixed(d) + "%",
    rate: (x, d = 1) => x == null ? "n/a" : (100 * x).toFixed(d) + "%",          // fraction -> %
    pp: (x, d = 2) => x == null ? "n/a" : (x > 0 ? "+" : x < 0 ? "−" : "") + Math.abs(x).toFixed(d) + " pp",
    signed: (x, d = 1) => x == null ? "n/a" : (x > 0 ? "+" : x < 0 ? "−" : "") + Math.abs(x).toFixed(d),
    month: monthLabel,
  };

  const NODES = {
    E: { key: "E", label: "Employed", short: "Employed" },
    U: { key: "U", label: "Unemployed", short: "Unemployed" },
    N: { key: "N", label: "Not in the labor force", short: "Not in labor force" },
  };
  const FLOWS = {
    EU: { from: "E", to: "U", label: "Employed to unemployed", plain: "Lost or left a job and started looking" },
    UE: { from: "U", to: "E", label: "Unemployed to employed", plain: "Found a job" },
    UN: { from: "U", to: "N", label: "Unemployed to not in labor force", plain: "Stopped looking" },
    NU: { from: "N", to: "U", label: "Not in labor force to unemployed", plain: "Started looking" },
    EN: { from: "E", to: "N", label: "Employed to not in labor force", plain: "Left work and stopped looking (retired, school, caregiving)" },
    NE: { from: "N", to: "E", label: "Not in labor force to employed", plain: "Went straight into a job without a search spell" },
  };
  const EDGES = {
    EU: { key: "EU", a: "E", b: "U", fwd: "EU", back: "UE", label: "Employed ↔ Unemployed" },
    UN: { key: "UN", a: "U", b: "N", fwd: "UN", back: "NU", label: "Unemployed ↔ Not in labor force" },
    EN: { key: "EN", a: "E", b: "N", fwd: "EN", back: "NE", label: "Employed ↔ Not in labor force" },
  };

  function flowStats(k, i = L) {
    const lvl = D.series[k], hz = D.hazard[k], c = D.contrib[k];
    return {
      key: k, ...FLOWS[k],
      level: lvl[i], level3: avgK(lvl, i, 3), level2019: yearMean(lvl, 2019), level12ago: lvl[i - 12] ?? null, levelYrBase: yearBase(lvl, i),
      rate: hz[i], rate3: avgK(hz, i, 3), rate2019: yearMean(hz, 2019), rate12ago: hz[i - 12] ?? null, rateYrBase: yearBase(hz, i),
      contrib: c[i], contrib3: avgK(c, i, 3), contrib2019: yearMean(c, 2019),
      levelSeries: (from) => ts(lvl, from), rateSeries: (from) => ts(hz, from), contribSeries: (from) => ts(c, from),
    };
  }

  function nodeStats(n, i = L) {
    const s = D.series[n];
    const inflows = Object.keys(FLOWS).filter((k) => FLOWS[k].to === n).map((k) => flowStats(k, i));
    const outflows = Object.keys(FLOWS).filter((k) => FLOWS[k].from === n).map((k) => flowStats(k, i));
    const stay = D.series[n + n][i];
    const tot = (fs) => (fs.every((f) => ok(f.level)) ? fs.reduce((a, f) => a + f.level, 0) : null);
    const inSum = tot(inflows), outSum = tot(outflows);
    const pop = D.series.E[i] + D.series.U[i] + D.series.N[i];
    return {
      ...NODES[n], stock: s[i], chg1: sub(s[i], s[i - 1]), chg12: sub(s[i], s[i - 12]), chgYr: yr(s, i), share: s[i] / pop,
      stock2019: yearMean(s, 2019), stockSeries: (from) => ts(s, from),
      inflows, outflows, inSum, outSum, netFlow: sub(inSum, outSum),
      stayRate: D.hazard[n + n][i], stayRate2019: yearMean(D.hazard[n + n], 2019),
      // Stock change not explained by matched flows: population controls, sample rotation, attrition.
      margin: ok(s[i]) && ok(s[i - 1]) && ok(inSum) && ok(outSum) ? (s[i] - s[i - 1]) - (inSum - outSum) : null,
    };
  }

  function edgeStats(e, i = L) {
    const E = EDGES[e], f = flowStats(E.fwd, i), b = flowStats(E.back, i);
    return { ...E, fwdStats: f, backStats: b, net: sub(f.level, b.level), net3: sub(f.level3, b.level3), net2019: sub(f.level2019, b.level2019),
             contribNet: ok(f.contrib) && ok(b.contrib) ? f.contrib + b.contrib : null, contribNet3: ok(f.contrib3) && ok(b.contrib3) ? f.contrib3 + b.contrib3 : null };
  }

  function headline(i = L) {
    const S = D.series, pay = S.PAYROLLS, ahe = S.AHE;
    const E = S.E[i], U = S.U[i], N = S.N[i], LF = E + U, POP = LF + N;
    const rev = D.revisions && D.revisions.rows;
    let revisions = null;
    if (rev) {
      const r = Object.fromEntries(rev.map((x) => [x.date.slice(0, 7), x]));
      const m1 = M[i - 1], m2 = M[i - 2];
      const a = r[m1] && r[m1].sa_rev_2nd_minus_1st, b = r[m2] && r[m2].sa_rev_3rd_minus_2nd;
      revisions = { prior: { month: m1, rev: a, now: r[m1] && r[m1].sa_2nd }, prior2: { month: m2, rev: b, now: r[m2] && r[m2].sa_3rd },
                    net: (a ?? 0) + (b ?? 0), firstPrint: r[M[i]] && r[M[i]].sa_1st, build_id: D.revisions.build_id };
    }
    const chg = (k) => pay[i - k + 1] != null && pay[i - k] != null ? pay[i - k + 1] - pay[i - k] : null;
    return {
      payrolls: pay[i], payrollsChg: sub(pay[i], pay[i - 1]), payrolls3: ok(pay[i]) && ok(pay[i - 3]) ? (pay[i] - pay[i - 3]) / 3 : null, payrolls12: ok(pay[i - 12]) ? (pay[i] - pay[i - 12]) / 12 : null,
      payrollsChgSeries: (from = "2023-01") => ts(pay.map((v, j) => (j > 0 && v != null && pay[j - 1] != null ? v - pay[j - 1] : null)), from),
      ur: S.UR[i], urChg: sub(S.UR[i], S.UR[i - 1]), ur12ago: S.UR[i - 12] ?? null, urYr: yr(S.UR, i), urUnrounded: 100 * U / LF,
      urMin12: Math.min(...S.UR.slice(i - 12, i).filter((x) => x != null)),
      lfpr: 100 * LF / POP, epop: 100 * E / POP,
      primeEpop: S.PRIME_EPOP[i], primeEpopChg: sub(S.PRIME_EPOP[i], S.PRIME_EPOP[i - 1]), primeEpop12ago: S.PRIME_EPOP[i - 12] ?? null, primeEpopYr: yr(S.PRIME_EPOP, i),
      primeLfpr: S.PRIME_LFPR[i],
      ahe: ahe[i], aheYoY: ok(ahe[i - 12]) ? 100 * (ahe[i] / ahe[i - 12] - 1) : null, ahe3moAnn: 100 * (Math.pow(ahe[i] / ahe[i - 3], 4) - 1),
      aheMoM: 100 * (ahe[i] / ahe[i - 1] - 1),
      diffusion: S.DIFFUSION[i],
      durMean: S.DUR_MEAN[i], durMedian: S.DUR_MEDIAN[i],
      reasons: ["R_TEMP", "R_PERM", "R_LEAVE", "R_REENT", "R_NEW"].map((k) => ({ key: k, label: D.context_meta[k].label, level: S[k][i], chg12: sub(S[k][i], S[k][i - 12]), chgYr: yr(S[k], i), share: S[k][i] / U })),
      revisions,
    };
  }

  function industries(i = L) {
    return D.industries.map((x) => ({ label: x.label, series_id: x.series_id, level: x.level[i],
      chg1: sub(x.level[i], x.level[i - 1]), chg3: ok(x.level[i - 3]) ? (x.level[i] - x.level[i - 3]) / 3 : null, chg12: sub(x.level[i], x.level[i - 12]),
      series: (from) => ts(x.level, from) }));
  }
  function groups(i = L) {
    return D.groups.map((g) => ({ ...g, latest: g.rate[i], chg12: sub(g.rate[i], g.rate[i - 12]), chgYr: yr(g.rate, i), min24: Math.min(...g.rate.slice(i - 24, i + 1).filter((x) => x != null)),
      series: (from) => ts(g.rate, from) }));
  }

  // Sahm-rule style indicator: 3-mo avg UR minus min of 3-mo avg over prior 12 months.
  function sahm(i = L) {
    const ur = D.series.UR, a3 = (j) => avgK(ur, j, 3);
    const prior = []; for (let j = i - 12; j < i; j++) prior.push(a3(j));
    return a3(i) - Math.min(...prior.filter((x) => x != null));
  }

  window.Hub = {
    sub, yr, yearBase,
    data: D, meta: D.meta, months: M, latest: L, ix, ts, mean, avgK, yearMean, fmt, monthLabel,
    NODES, FLOWS, EDGES, flowStats, nodeStats, edgeStats, headline, industries, groups, sahm,
    gaps: { flows: D.meta.flow_gaps, stocks: D.meta.stock_gaps },
    // Convenience: everything for the current release in one object.
    snapshot(i = L) {
      return { month: M[i], monthLabel: monthLabel(M[i]), release: D.meta.release_date, run: D.meta.run_id,
               headline: headline(i), sahm: sahm(i),
               nodes: { E: nodeStats("E", i), U: nodeStats("U", i), N: nodeStats("N", i) },
               edges: { EU: edgeStats("EU", i), UN: edgeStats("UN", i), EN: edgeStats("EN", i) },
               industries: industries(i), groups: groups(i) };
    },
  };
})();
