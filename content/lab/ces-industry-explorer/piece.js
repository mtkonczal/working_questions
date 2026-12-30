/* CES Industry Explorer — Working Questions Data Visualization Lab */
(function () {
  const rawEl = document.getElementById("ces-explorer-data");
  if (!rawEl) return;
  const DATA = JSON.parse(rawEl.textContent);

  const MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
  const END_IDX = DATA.dates.length - 1;
  const END_DATE = DATA.dates[END_IDX];
  const CHATGPT_IDX = DATA.dates.indexOf("2022-11");

  // Concise editorial names for crowded scatter labels (full BLS names stay in tooltips & inspector)
  const SHORT_NAMES = {
    "60561400": "Business support services",
    "60561410": "Document preparation",
    "60561420": "Telephone call centers",
    "60561430": "Business service centers",
    "60561440": "Collection agencies",
    "50518000": "Data processing & hosting",
    "55523200": "Securities & commodity brokerage",
    "55523900": "Funds, trusts & vehicles",
    "55523940": "Portfolio management & advice",
    "50513200": "Software publishers",
    "60541500": "Computer systems design",
    "60541511": "Custom computer programming",
    "60541512": "Computer systems design",
    "60541519": "Other computer services",
    "55524200": "Insurance agencies",
    "55524210": "Insurance agencies & brokerages",
    "55524291": "Claims adjusting",
    "60561500": "Travel arrangement",
    "60561510": "Travel agencies",
    "50519000": "Web search portals & info",
    "55522200": "Nondepository credit",
    "50513100": "Book & newspaper publishers",
    "50513110": "Newspaper publishers",
    "50513120": "Periodical publishers",
    "60541200": "Accounting & tax prep",
    "60541211": "Offices of CPAs",
    "55522100": "Depository credit (banking)",
    "55522110": "Commercial banking",
    "55522300": "Credit intermediation svcs",
    "55522320": "Financial transactions processing",
    "55524100": "Insurance carriers",
    "50516200": "Streaming & social media",
    "60541800": "Advertising & PR",
    "60541810": "Advertising agencies",
    "60541820": "PR agencies",
    "60541430": "Graphic design services",
    "60561100": "Office admin services",
    "60541600": "Management & tech consulting",
    "60541610": "Management consulting",
    "41425000": "Wholesale agents & brokers"
  };

  function escHtml(s) {
    return String(s ?? "")
      .replace(/&/g, "&amp;")
      .replace(/</g, "&lt;")
      .replace(/>/g, "&gt;")
      .replace(/"/g, "&quot;");
  }

  function shortLabel(d) {
    if (SHORT_NAMES[d.code]) return SHORT_NAMES[d.code];
    return d.name.length > 28 ? d.name.slice(0, 26) + "…" : d.name;
  }

  function matchQualifier(d) {
    if (!d.ai_match) return "";
    if (d.ai_match.startsWith("parent_")) return ` (inherited from ${d.ai_match.replace("parent_", "parent ")})`;
    if (d.ai_match === "exact_4d_comb") return " (shared OEWS cell)";
    return "";
  }

  function baseIndexForWindow(winKey) {
    if (winKey === "chatgpt" && CHATGPT_IDX >= 0) return CHATGPT_IDX;
    const n = Number(winKey) || 12;
    return Math.max(0, END_IDX - n);
  }

  function winShort(winKey) {
    return winKey === "chatgpt" ? "since Nov 2022" : `${winKey}m`;
  }

  function winPhrase(winKey) {
    return winKey === "chatgpt" ? `Cumulative, Nov 2022–${fmtDateShort(END_DATE)}` : `${winKey}-month`;
  }

  const METRICS = {
    pca: {
      col: "s_pca",
      label: "Consensus (4-measure PCA)",
      short: "PCA",
      sourceNote: "4-measure consensus PCA via May 2025 BLS OEWS.",
      fmt: v => Number(v).toFixed(1),
      bandFmt: v => `PCA ${Number(v).toFixed(1)}`,
      cutFmt: v => `PCA ≥ ${Number(v).toFixed(1)}`
    },
    aei: {
      col: "s_aei",
      label: "Anthropic observed (AEI)",
      short: "AEI",
      sourceNote: "Anthropic AEI observed exposure via May 2025 BLS OEWS.",
      fmt: v => Number(v).toFixed(1) + "%",
      bandFmt: v => `AEI ${Number(v).toFixed(1)}%`,
      cutFmt: v => `AEI ≥ ${Number(v).toFixed(1)}%`
    },
    eloundou: {
      col: "s_eloundou",
      label: "Eloundou et al. (GPT β)",
      short: "GPT β",
      sourceNote: "Eloundou et al. (2023) mean GPT β via May 2025 BLS OEWS.",
      fmt: v => Number(v).toFixed(1) + "%",
      bandFmt: v => `β ${Number(v).toFixed(1)}%`,
      cutFmt: v => `GPT β ≥ ${Number(v).toFixed(1)}%`
    },
    msft: {
      col: "s_msft",
      label: "Microsoft Copilot",
      short: "Copilot",
      sourceNote: "Microsoft Copilot applicability (2025) via May 2025 BLS OEWS.",
      fmt: v => Number(v).toFixed(1) + "%",
      bandFmt: v => `MSFT ${Number(v).toFixed(1)}%`,
      cutFmt: v => `Copilot ≥ ${Number(v).toFixed(1)}%`
    },
    felten_lm: {
      col: "s_felten_lm",
      label: "Felten et al. (LM AIOE)",
      short: "LM-AIOE",
      sourceNote: "Felten et al. (2023) LM-AIOE via May 2025 BLS OEWS.",
      fmt: v => (v > 0 ? "+" : "") + Number(v).toFixed(2),
      bandFmt: v => `LM ${(v > 0 ? "+" : "") + Number(v).toFixed(2)}`,
      cutFmt: v => `LM-AIOE ≥ ${(v > 0 ? "+" : "") + Number(v).toFixed(2)}`
    }
  };

  function fmtDateShort(ym) {
    if (!ym) return "—";
    const [y, m] = ym.split("-");
    return `${MONTHS[Number(m) - 1]} ${y}`;
  }

  function fmtPct(v, signed = true) {
    if (v == null || Number.isNaN(v)) return "—";
    const s = signed && v > 0 ? "+" : "";
    return s + Number(v).toFixed(1) + "%";
  }

  function fmtJobs(v) {
    if (v == null || Number.isNaN(v)) return "—";
    if (Math.abs(v) >= 1000) return (v / 1000).toFixed(2) + "M";
    return Math.round(v).toLocaleString("en-US") + "k";
  }

  function fmtJobsChg(v) {
    if (v == null || Number.isNaN(v)) return "—";
    const s = v > 0 ? "+" : "";
    if (Math.abs(v) >= 1000) return s + (v / 1000).toFixed(2) + "M";
    return s + Number(v).toFixed(1) + "k";
  }

  function fmtDollars(v) {
    if (v == null || Number.isNaN(v)) return "—";
    return "$" + Number(v).toFixed(2);
  }

  function medianVal(arr) {
    const clean = arr.filter(v => v != null && !Number.isNaN(v)).sort((a, b) => a - b);
    if (!clean.length) return null;
    const mid = Math.floor(clean.length / 2);
    return clean.length % 2 ? clean[mid] : (clean[mid - 1] + clean[mid]) / 2;
  }

  function svgEl(tag, attrs = {}, text = null) {
    const el = document.createElementNS("http://www.w3.org/2000/svg", tag);
    for (const [k, v] of Object.entries(attrs)) el.setAttribute(k, v);
    if (text !== null) el.textContent = text;
    return el;
  }

  function calcWageStats(arr, t, winKey = "12") {
    if (!arr) return { lvl: null, pct: null };
    const baseIdx = baseIndexForWindow(winKey);
    const lvl = arr[t] ?? null;
    const base = baseIdx >= 0 ? arr[baseIdx] : null;
    const pct = (lvl != null && base != null && base > 0) ? 100 * (lvl / base - 1) : null;
    return { lvl, pct };
  }

  function activeMetric() {
    return METRICS[st.metric] || METRICS.pca;
  }

  function metricVal(item, key = st.metric) {
    const m = METRICS[key] || METRICS.pca;
    return item[m.col] != null ? item[m.col] : null;
  }

  function computeMetrics(item, t, winKey) {
    const empArr = DATA.ts.emp[item.code];
    const aheArr = DATA.ts.ahe[item.code];
    const pnArr  = DATA.ts.pn[item.code];
    const baseIdx = baseIndexForWindow(winKey);

    const emp = empArr ? empArr[t] : null;
    const empBase = (empArr && baseIdx >= 0) ? empArr[baseIdx] : null;
    const empChgK = (emp != null && empBase != null) ? (emp - empBase) : null;
    const empChgPct = (emp != null && empBase != null && empBase > 0) ? (100 * (emp / empBase - 1)) : null;

    const wAll = calcWageStats(aheArr, t, winKey);
    const wPn  = calcWageStats(pnArr, t, winKey);

    return {
      ...item,
      emp, empChgK, empChgPct,
      aheLvl: wAll.lvl, ahePct: wAll.pct,
      pnLvl: wPn.lvl, pnPct: wPn.pct
    };
  }

  function niceTicks(minVal, maxVal, maxTicks = 7) {
    const steps = [1, 2, 2.5, 5, 10];
    for (const step of steps) {
      const lo = Math.floor(minVal / step) * step;
      const hi = Math.ceil(maxVal / step) * step;
      const count = Math.round((hi - lo) / step) + 1;
      if (count <= maxTicks || step === steps[steps.length - 1]) {
        const ticks = [];
        for (let i = 0; i < count; i++) {
          ticks.push(Number((lo + i * step).toFixed(4)));
        }
        return { min: lo, max: hi, step, ticks };
      }
    }
    return { min: minVal, max: maxVal, step: 5, ticks: [minVal, maxVal] };
  }

  function fmtTickPct(v) {
    if (Math.abs(v) < 1e-9) return "0%";
    const txt = Number.isInteger(v) ? String(v) : v.toFixed(1);
    return (v > 0 ? "+" : "") + txt + "%";
  }

  const st = {
    win: "12",           // "6" | "12" | "24" | "chatgpt"
    lvl: "3d",           // "2" | "3d" | "diff" | "leaf"
    hl: "none",          // "none" | "ai" | "sector" | "pick"
    metric: "pca",       // "pca" | "aei" | "eloundou" | "msft" | "felten_lm"
    aiCut: "top10",      // "top10" | "top15" | "top20" | "top10p" | "top25" | "top50"
    superCut: "top3",    // "top3" | "top5" (for Supersectors)
    sector: "50",        // default sector when hl === "sector"
    picks: new Set(),    // CES industry codes when hl === "pick" (may span any of the 546 items)
    hideBg: false,       // hide background dots in Pick mode (URL: bg=0)
    sort: "pct_asc",
    search: "",
    page: 0,
    jobsRange: "48",
    jobspctRange: "48",
    wagelvlRange: "48",
    wagepctRange: "48",
    jobspctFocus: null,
    wageFocus: null,
    selectedCode: "60540000",
    lastUnpickedCode: null,
    hoveredCode: null
  };

  function loadUrlState() {
    try {
      const p = new URLSearchParams(window.location.search);
      const lvl = p.get("lvl");
      if (lvl === "4") st.lvl = "3d";
      else if (lvl === "6") st.lvl = "leaf";
      else if (["2", "3d", "diff", "leaf"].includes(lvl)) st.lvl = lvl;

      const win = p.get("win");
      if (["6", "12", "24", "chatgpt"].includes(win)) st.win = win;

      const hl = p.get("hl");
      if (["none", "ai", "sector", "pick"].includes(hl)) st.hl = hl;

      const metric = p.get("metric");
      if (metric && METRICS[metric]) st.metric = metric;

      const cut = p.get("cut");
      if (["top10", "top15", "top20", "top10p", "top25", "top50"].includes(cut)) st.aiCut = cut;
      else if (["top3", "top5"].includes(cut)) st.superCut = cut;

      const sec = p.get("sector");
      if (sec && DATA.sectors.some(s => s.code === sec && s.code !== "all")) st.sector = sec;

      const validCodes = new Set(DATA.items.map(d => d.code));
      const picks = p.get("picks");
      if (picks) {
        picks.split(",").map(s => s.trim()).filter(c => c && validCodes.has(c)).forEach(code => st.picks.add(code));
      }
      if (p.get("bg") === "0") st.hideBg = true;

      const sel = p.get("sel");
      if (sel && validCodes.has(sel)) st.selectedCode = sel;
    } catch (_) {}
  }

  function syncUrlState() {
    try {
      const p = new URLSearchParams(window.location.search);
      const embed = p.get("embed");
      const next = new URLSearchParams();
      if (embed) next.set("embed", embed);
      if (st.lvl !== "3d") next.set("lvl", st.lvl);
      if (st.win !== "12") next.set("win", st.win);
      if (st.hl !== "none") next.set("hl", st.hl);
      if (st.hl === "ai") {
        if (st.metric !== "pca") next.set("metric", st.metric);
        if (st.lvl === "2") {
          if (st.superCut !== "top3") next.set("cut", st.superCut);
        } else if (st.aiCut !== "top10") {
          next.set("cut", st.aiCut);
        }
      } else if (st.hl === "sector") {
        next.set("sector", st.sector);
      } else if (st.hl === "pick" && st.picks.size > 0) {
        next.set("picks", Array.from(st.picks).join(","));
        if (st.hideBg) next.set("bg", "0");
      }
      if (st.selectedCode) next.set("sel", st.selectedCode);
      const qs = next.toString();
      const target = window.location.pathname + (qs ? "?" + qs : "") + window.location.hash;
      window.history.replaceState(null, "", target);
    } catch (_) {}
  }

  function getTabRaw(lvlKey = st.lvl) {
    if (lvlKey === "3d") return DATA.items.filter(d => d.in_3d);
    if (lvlKey === "diff") return DATA.items.filter(d => d.in_diff);
    if (lvlKey === "leaf") return DATA.items.filter(d => d.in_leaf);
    return DATA.items.filter(d => d.lvl === Number(lvlKey));
  }

  function getLevelComputed(lvlKey = st.lvl) {
    return getTabRaw(lvlKey).map(d => Object.assign(computeMetrics(d, END_IDX, st.win), { inActiveTab: true }));
  }

  function getAllComputed() {
    const tabCodes = new Set(getTabRaw().map(d => d.code));
    return DATA.items.map(d => Object.assign(computeMetrics(d, END_IDX, st.win), { inActiveTab: tabCodes.has(d.code) }));
  }

  function getPickView() {
    const all = getAllComputed();
    const tabItems = all.filter(d => d.inActiveTab);
    if (st.hl !== "pick") {
      return { all, tabItems, viewItems: tabItems };
    }
    const offTabPicks = all.filter(d => !d.inActiveTab && st.picks.has(d.code));
    return { all, tabItems, viewItems: tabItems.concat(offTabPicks) };
  }

  function naicsLevelLabel(d) {
    if (d.lvl === 2) return "Supersector";
    if (!d.naics_code || d.naics_code === "-") return "Sector group";
    return `${d.lvl - 1}-digit`;
  }

  function suggestMetaTag(d) {
    if (d.lvl === 2) return "Supersector";
    if (!d.naics_code || d.naics_code === "-") return "Sector group";
    return `${d.naics_code} · ${d.lvl - 1}-digit`;
  }

  function itemTokens(d) {
    if (!d.ntoks) return [];
    return Array.isArray(d.ntoks) ? d.ntoks.map(String) : [String(d.ntoks)];
  }

  function hasNaicsOverlap(items) {
    if (items.length <= 1) return false;
    const tokLists = items.map(itemTokens);
    if (tokLists.some(t => t.length === 0)) return true;
    for (let i = 0; i < tokLists.length - 1; i++) {
      for (let j = i + 1; j < tokLists.length; j++) {
        for (const a of tokLists[i]) {
          for (const b of tokLists[j]) {
            if (a.startsWith(b) || b.startsWith(a)) return true;
          }
        }
      }
    }
    return false;
  }

  function updateLevelCounts() {
    const labels = {
      "2": "Supersectors",
      "3d": "3-digit",
      "diff": "4-digit (BLS diffusion)",
      "leaf": "Most detailed"
    };
    document.querySelectorAll("#level-seg button").forEach(btn => {
      const k = btn.dataset.lvl;
      const n = getLevelComputed(k).filter(d => d.emp != null && d.empChgPct != null && d.ahePct != null).length;
      btn.textContent = `${labels[k]} (${n})`;
    });
  }

  // Returns { highlightedCodes: Set, cutoffVal, targetN, label, isHighlightActive }
  function computeHighlight(validItems) {
    if (st.hl === "none") {
      return {
        highlightedCodes: new Set(validItems.map(d => d.code)),
        cutoffVal: null,
        targetN: validItems.length,
        isHighlightActive: false
      };
    }

    if (st.hl === "sector") {
      const hits = validItems.filter(d => d.s2 === st.sector);
      return {
        highlightedCodes: new Set(hits.map(d => d.code)),
        cutoffVal: null,
        targetN: hits.length,
        isHighlightActive: true
      };
    }

    if (st.hl === "pick") {
      const validCodes = new Set(validItems.map(d => d.code));
      const picked = new Set(Array.from(st.picks).filter(c => validCodes.has(c)));
      return {
        highlightedCodes: picked,
        cutoffVal: null,
        targetN: picked.size,
        isHighlightActive: picked.size > 0
      };
    }

    // st.hl === "ai": rank-based cutoff within current level
    const scored = validItems
      .map(d => ({ d, score: metricVal(d) }))
      .filter(x => x.score != null)
      .sort((a, b) => b.score - a.score || (b.d.emp || 0) - (a.d.emp || 0));

    let k;
    if (st.lvl === "2") {
      k = Math.min(st.superCut === "top5" ? 5 : 3, scored.length);
    } else if (st.aiCut === "top10") {
      k = Math.min(10, scored.length);
    } else if (st.aiCut === "top15") {
      k = Math.min(15, scored.length);
    } else if (st.aiCut === "top20") {
      k = Math.min(20, scored.length);
    } else if (st.aiCut === "top10p") {
      k = Math.max(1, Math.round(scored.length * 0.10));
    } else if (st.aiCut === "top50") {
      k = Math.max(1, Math.round(scored.length * 0.50));
    } else {
      k = Math.max(1, Math.round(scored.length * 0.25));
    }

    if (k === 0) {
      return { highlightedCodes: new Set(), cutoffVal: null, targetN: 0, isHighlightActive: true };
    }
    const cutoffVal = scored[k - 1].score;
    // Include ties at the exact cutoff score so rankings are honest
    const selected = scored.filter((x, i) => i < k || x.score >= cutoffVal);
    return {
      highlightedCodes: new Set(selected.map(x => x.d.code)),
      cutoffVal,
      targetN: selected.length,
      requestedK: k,
      isHighlightActive: true
    };
  }

  function updateHighlightControls(validItems, hlInfo) {
    const bar = document.getElementById("hl-bar");
    bar.hidden = st.hl === "none";
    document.getElementById("hl-pane-ai").hidden = st.hl !== "ai";
    document.getElementById("hl-pane-sector").hidden = st.hl !== "sector";
    document.getElementById("hl-pane-pick").hidden = st.hl !== "pick";

    const cutSel = document.getElementById("ai-cut-sel");
    const desiredMode = st.lvl === "2" ? "super" : "detail";
    if (cutSel.dataset.mode !== desiredMode) {
      cutSel.dataset.mode = desiredMode;
      const opts = desiredMode === "super"
        ? [["top3", "Top 3"], ["top5", "Top 5"]]
        : [
            ["top10", "Top 10"],
            ["top15", "Top 15"],
            ["top20", "Top 20"],
            ["top10p", "Top 10%"],
            ["top25", "Top 25%"],
            ["top50", "Top 50%"]
          ];
      cutSel.innerHTML = opts.map(([v, lbl]) => `<option value="${v}">${lbl}</option>`).join("");
    }
    cutSel.value = st.lvl === "2" ? st.superCut : st.aiCut;

    const active = validItems.filter(d => hlInfo.highlightedCodes.has(d.code));
    const rest   = validItems.filter(d => !hlInfo.highlightedCodes.has(d.code));
    const wTag   = winShort(st.win);

    if (st.hl === "ai") {
      const m = activeMetric();
      const totW = active.reduce((s, d) => s + (d.emp || 0), 0);
      const medJobA = medianVal(active.map(d => d.empChgPct));
      const medJobR = medianVal(rest.map(d => d.empChgPct));
      const medWgA  = medianVal(active.map(d => d.ahePct));
      const medWgR  = medianVal(rest.map(d => d.ahePct));
      const numLbl = (hlInfo.requestedK != null && active.length > hlInfo.requestedK)
        ? `Top ${hlInfo.requestedK} (${active.length} with ties)`
        : `Top ${active.length}`;
      const cutLabel = st.lvl === "2"
        ? numLbl
        : (st.aiCut === "top10p" ? `Top 10% (${active.length} of ${validItems.length})`
          : st.aiCut === "top25" ? `Top 25% (${active.length} of ${validItems.length})`
          : st.aiCut === "top50" ? `Top 50% (${active.length} of ${validItems.length})`
          : numLbl);
      const cutStr = hlInfo.cutoffVal != null ? ` (${m.cutFmt(hlInfo.cutoffVal)})` : "";
      const lowCovCount = st.metric === "aei" ? active.filter(d => d.aei_cov != null && d.aei_cov < 75).length : 0;
      const covNote = lowCovCount > 0 ? `; ${lowCovCount} with <75% AEI coverage` : "";
      document.getElementById("ai-bar-stat").textContent =
        `${cutLabel}${cutStr}, ${fmtJobs(totW)} workers — median ${wTag} jobs ${fmtPct(medJobA)} vs ${fmtPct(medJobR)} rest, wages ${fmtPct(medWgA)} vs ${fmtPct(medWgR)}${covNote}`;
    } else if (st.hl === "sector") {
      const secName = DATA.sectors.find(s => s.code === st.sector)?.name || "Sector";
      const totW = active.reduce((s, d) => s + (d.emp || 0), 0);
      const medJobA = medianVal(active.map(d => d.empChgPct));
      const medWgA  = medianVal(active.map(d => d.ahePct));
      document.getElementById("sector-bar-stat").textContent =
        `${secName} (${active.length} of ${validItems.length}), ${fmtJobs(totW)} workers — median ${wTag} jobs ${fmtPct(medJobA)}, wages ${fmtPct(medWgA)}`;
    } else if (st.hl === "pick") {
      const clearBtn = document.getElementById("pick-clear-btn");
      const bgCb = document.getElementById("pick-hide-bg");
      const bgLbl = document.getElementById("pick-bg-label");
      clearBtn.hidden = st.picks.size === 0;
      const noPicks = active.length === 0;
      bgCb.checked = st.hideBg;
      bgCb.disabled = noPicks;
      bgLbl.classList.toggle("is-disabled", noPicks);
      if (noPicks) {
        document.getElementById("pick-bar-stat").textContent =
          "Search all 546 industries above, add a sector, or click bubbles on the scatter to build a custom group.";
      } else {
        const overlaps = hasNaicsOverlap(active);
        const hasOffTab = active.some(d => !d.inActiveTab);
        const hideBgActive = st.hideBg && active.length > 0;
        const totW = active.reduce((s, d) => s + (d.emp || 0), 0);
        const medJobA = medianVal(active.map(d => d.empChgPct));
        const medJobR = medianVal(rest.map(d => d.empChgPct));
        const medWgA  = medianVal(active.map(d => d.ahePct));
        const workerPart = !overlaps ? `, ${fmtJobs(totW)} workers` : "";
        const restPart = (!hasOffTab && !hideBgActive && rest.length > 0) ? ` vs ${fmtPct(medJobR)} rest` : "";
        document.getElementById("pick-bar-stat").textContent =
          `${active.length} highlighted${workerPart} — median ${wTag} jobs ${fmtPct(medJobA)}${restPart}, wages ${fmtPct(medWgA)}`;
      }
      renderPickTokens(active);
    }
  }

  function renderPickTokens(activeItems) {
    const wrap = document.getElementById("pick-tokens");
    wrap.innerHTML = "";
    activeItems.forEach(d => {
      const tok = document.createElement("span");
      tok.className = "pick-token";
      const shortName = d.name.length > 34 ? d.name.slice(0, 32) + "…" : d.name;
      tok.innerHTML = `<span title="${escHtml(d.name)}">${escHtml(shortName)}</span><button type="button" aria-label="Remove ${escHtml(d.name)}">&times;</button>`;
      tok.querySelector("button").addEventListener("click", () => {
        st.picks.delete(d.code);
        if (st.selectedCode === d.code) st.lastUnpickedCode = d.code;
        renderAll();
      });
      wrap.appendChild(tok);
    });
  }

  function scatterLegendItems(hlInfo, hideBgActive = false, omitSelection = false) {
    if (!hlInfo || !hlInfo.isHighlightActive) {
      const base = [{ label: "Industries", color: "#0f5c66", mark: "dot" }];
      if (!omitSelection) base.push({ label: "Selected industry", color: "#d55e00", mark: "dot" });
      return base;
    }
    let activeLbl = "Highlighted industries";
    if (st.hl === "ai") {
      const m = activeMetric();
      const numLbl = (hlInfo.requestedK != null && hlInfo.targetN > hlInfo.requestedK)
        ? `Top ${hlInfo.requestedK} (${hlInfo.targetN} w/ ties)`
        : `Top ${hlInfo.targetN}`;
      const kLbl = st.lvl === "2"
        ? numLbl
        : (st.aiCut === "top10p" ? `Top 10% (${hlInfo.targetN})`
          : st.aiCut === "top25" ? `Top 25% (${hlInfo.targetN})`
          : st.aiCut === "top50" ? `Top 50% (${hlInfo.targetN})`
          : numLbl);
      activeLbl = `Most AI-exposed (${kLbl}, ${m.short})`;
    } else if (st.hl === "sector") {
      activeLbl = DATA.sectors.find(s => s.code === st.sector)?.name || "Highlighted sector";
    } else if (st.hl === "pick") {
      activeLbl = `Picked industries (${hlInfo.targetN})`;
    }
    const base = [{ label: activeLbl, color: "#0f5c66", mark: "dot" }];
    if (!omitSelection) base.push({ label: "Selected industry", color: "#d55e00", mark: "dot" });
    if (!hideBgActive) base.push({ label: "Other industries", color: "#c4ccd1", mark: "dot" });
    return base;
  }

  function updateLegend(maxEmp, hlInfo, offScaleCount = 0, hideBgActive = false) {
    const leg = document.getElementById("color-legend");
    const itemsHtml = scatterLegendItems(hlInfo, hideBgActive).map(it =>
      `<span class="legend-item"><span class="swatch" style="background:${it.color}"></span>${escHtml(it.label)}</span>`
    ).join("");
    const edgeNote = offScaleCount > 0
      ? `<span class="legend-item" style="color:var(--muted)">Dashed ring = off-scale (${offScaleCount} pinned to edge)</span>`
      : "";
    const resetHint = (st.hl === "sector")
      ? `<span class="legend-item" style="color:var(--accent)">Click empty space to clear highlight</span>`
      : "";
    leg.innerHTML = itemsHtml + edgeNote + resetHint;

    const refVals = maxEmp > 10000 ? [500, 5000, 20000] : (maxEmp > 2000 ? [100, 1000, 5000] : [50, 300, 1500]);
    const rFn = e => Math.max(4, Math.min(24, 3.2 + Math.sqrt(e / maxEmp) * 21));
    const chips = refVals.map(v => {
      const r = Math.min(11.5, Math.max(3.5, rFn(v) * 0.55));
      const dm = Math.ceil(r * 2 + 2);
      return `<span style="display:inline-flex;align-items:center;gap:4px"><svg width="${dm}" height="${dm}"><circle cx="${dm/2}" cy="${dm/2}" r="${r}" fill="none" stroke="#4e5c5e" stroke-width="1.2"/></svg>${fmtJobs(v)}</span>`;
    }).join("");
    document.getElementById("size-key").innerHTML = `<span>Bubble area = workers:</span> ${chips}`;
  }

  let lastHlInfo = null;
  let lastScatterItems = null;

  function renderScatter(items, hlInfo, opts = {}) {
    const exportMode = Boolean(opts.exportMode);
    if (!exportMode) {
      lastHlInfo = hlInfo;
      lastScatterItems = items;
    }
    const svg = opts.svgTarget || document.getElementById("scatter-svg");
    svg.innerHTML = "";
    const W = exportMode ? (opts.exportWidth || 760) : 1000;
    const H = exportMode ? (opts.exportHeight || 380) : 435;
    svg.setAttribute("viewBox", `0 0 ${W} ${H}`);
    if (exportMode) {
      svg.setAttribute("width", String(W));
      svg.setAttribute("height", String(H));
    }

    const pad = { top: 44, right: 24, bottom: 46, left: 48 };
    const plotW = W - pad.left - pad.right;
    const plotH = H - pad.top - pad.bottom;

    if (!exportMode) {
      const bgRect = svgEl("rect", {
        x: 0, y: 0, width: W, height: H, fill: "transparent",
        style: st.hl === "sector" ? "cursor:pointer" : "cursor:default"
      });
      bgRect.addEventListener("click", () => {
        if (st.hl === "sector") {
          st.hl = "none";
          renderAll();
        }
      });
      svg.appendChild(bgRect);
    }

    const valid = items.filter(d => d.emp != null && d.empChgPct != null && d.ahePct != null);
    if (!valid.length) return;
    const isActiveDot = d => !hlInfo.isHighlightActive || hlInfo.highlightedCodes.has(d.code);
    const activeSet = valid.filter(isActiveDot);
    const hideBgActive = st.hl === "pick" && st.hideBg && activeSet.length > 0;
    const plotted = hideBgActive ? activeSet : valid;
    const maxEmp = Math.max(...plotted.map(d => d.emp));
    const tpB = calcWageStats(DATA.ts.ahe["05000000"], END_IDX, st.win);

    const xs = plotted.map(d => d.empChgPct);
    const ys = plotted.map(d => d.ahePct);
    let xRawMin, xRawMax, yRawMin, yRawMax;
    if (hideBgActive) {
      const xLo = Math.min(0, ...xs), xHi = Math.max(0, ...xs);
      const xPad = Math.max(2, (xHi - xLo) * 0.16);
      xRawMin = xLo - xPad;
      xRawMax = xHi + xPad;
      const yAnchors = tpB.pct != null ? [0, tpB.pct] : [0];
      const yLo = Math.min(...yAnchors, ...ys), yHi = Math.max(...yAnchors, ...ys);
      const yPad = Math.max(2, (yHi - yLo) * 0.16);
      yRawMin = yLo - yPad;
      yRawMax = yHi + yPad;
    } else if (st.win === "chatgpt") {
      xRawMin = Math.max(-45, Math.min(-15, Math.min(...xs) - 2));
      xRawMax = Math.min(50, Math.max(20, Math.max(...xs) + 2));
      yRawMin = Math.max(-10, Math.min(0, Math.min(...ys) - 2));
      yRawMax = Math.min(45, Math.max(25, Math.max(...ys) + 2));
    } else {
      xRawMin = Math.max(st.win === "24" ? -30 : -25, Math.min(-6, Math.min(...xs)));
      xRawMax = Math.min(st.win === "24" ? 25 : 20, Math.max(6, Math.max(...xs)));
      yRawMin = Math.max(st.win === "24" ? -15 : -12, Math.min(-2, Math.min(...ys) - 1.5));
      yRawMax = Math.min(st.win === "24" ? 24 : 18, Math.max(st.win === "6" ? 6 : 8, Math.max(...ys)));
    }

    const xGrid = niceTicks(xRawMin, xRawMax, exportMode ? 7 : 9);
    const yGrid = niceTicks(yRawMin, yRawMax, exportMode ? 6 : 8);
    const xMin = xGrid.min, xMax = xGrid.max;
    const yMin = yGrid.min, yMax = yGrid.max;

    const isOffScale = d => d.empChgPct < xMin || d.empChgPct > xMax || d.ahePct < yMin || d.ahePct > yMax;
    const offScaleCount = plotted.filter(isOffScale).length;
    if (!exportMode) updateLegend(maxEmp, hlInfo, offScaleCount, hideBgActive);

    const sx = x => pad.left + ((Math.max(xMin, Math.min(xMax, x)) - xMin) / (xMax - xMin)) * plotW;
    const sy = y => pad.top + plotH - ((Math.max(yMin, Math.min(yMax, y)) - yMin) / (yMax - yMin)) * plotH;
    const sr = emp => Math.max(4, Math.min(24, 3.2 + Math.sqrt(emp / maxEmp) * 21));

    yGrid.ticks.forEach(val => {
      const py = sy(val);
      svg.appendChild(svgEl("line", { x1: pad.left, x2: W - pad.right, y1: py, y2: py, stroke: "#e6eeee", "stroke-width": 1, "pointer-events": "none" }));
      svg.appendChild(svgEl("text", { x: pad.left - 8, y: py + 4, "text-anchor": "end", "font-family": "Jost, sans-serif", "font-size": "11.5", fill: "#4e5c5e", "pointer-events": "none" }, fmtTickPct(val)));
    });

    xGrid.ticks.forEach(val => {
      const px = sx(val);
      svg.appendChild(svgEl("line", { x1: px, x2: px, y1: H - pad.bottom, y2: H - pad.bottom + 4, stroke: "#4e5c5e", "stroke-width": 1, "pointer-events": "none" }));
      svg.appendChild(svgEl("text", { x: px, y: H - pad.bottom + 18, "text-anchor": "middle", "font-family": "Jost, sans-serif", "font-size": "11.5", fill: "#4e5c5e", "pointer-events": "none" }, fmtTickPct(val)));
    });

    const yAxisTitle = st.win === "chatgpt"
      ? `Cumulative hourly wage growth, Nov 2022–${fmtDateShort(END_DATE)} (%)`
      : `${st.win}-month hourly wage growth, all employees (%)`;
    const xAxisTitle = st.win === "chatgpt"
      ? `Cumulative job growth, Nov 2022–${fmtDateShort(END_DATE)} (%)`
      : `${st.win}-month job growth (%)`;
    svg.appendChild(svgEl("text", {
      x: 10, y: 20, "text-anchor": "start",
      "font-family": "Jost, sans-serif", "font-size": "13", "font-weight": "600", fill: "#16191d", "pointer-events": "none"
    }, yAxisTitle));
    svg.appendChild(svgEl("text", {
      x: pad.left + plotW / 2, y: H - 8, "text-anchor": "middle",
      "font-family": "Jost, sans-serif", "font-size": "13", "font-weight": "600", fill: "#16191d", "pointer-events": "none"
    }, xAxisTitle));

    if (yMin < 0 && yMax > 0) {
      svg.appendChild(svgEl("line", { x1: pad.left, x2: W - pad.right, y1: sy(0), y2: sy(0), stroke: "#8b95a0", "stroke-width": 1.2, "pointer-events": "none" }));
    }
    if (xMin < 0 && xMax > 0) {
      svg.appendChild(svgEl("line", { x1: sx(0), x2: sx(0), y1: pad.top, y2: H - pad.bottom, stroke: "#16191d", "stroke-width": 2.2, "pointer-events": "none" }));
    }

    let yB = null;
    let avgLblBox = null;
    if (tpB.pct != null && tpB.pct >= yMin && tpB.pct <= yMax) {
      yB = sy(tpB.pct);
      svg.appendChild(svgEl("line", { x1: pad.left, x2: W - pad.right, y1: yB, y2: yB, stroke: "#16191d", "stroke-width": 2, "stroke-dasharray": "6,4", "pointer-events": "none" }));
      const avgText = `Private-sector avg (${fmtPct(tpB.pct)})`;
      const inLeftCornerBand = (yB - 22 < pad.top + 52) || (yB > H - pad.bottom - 54);
      const lblX = inLeftCornerBand ? pad.left + 170 : pad.left + 8;
      const lblY = (yB - 20 < pad.top + 4) ? yB + 16 : yB - 7;
      const lblW = avgText.length * 6.3 + 10;
      svg.appendChild(svgEl("rect", {
        x: lblX - 4, y: lblY - 12, width: lblW, height: 16,
        fill: "#ffffff", "fill-opacity": "0.88", "pointer-events": "none"
      }));
      svg.appendChild(svgEl("text", {
        x: lblX, y: lblY, "text-anchor": "start",
        "font-family": "Jost, sans-serif", "font-size": "11.5", "font-weight": "600", fill: "#16191d", "pointer-events": "none"
      }, avgText));
      avgLblBox = { x1: lblX - 6, y1: lblY - 14, x2: lblX + lblW + 2, y2: lblY + 4 };
    }

    const boxW = 148, boxH = 44;
    const corners = [
      { x: pad.left + 8,              y: pad.top + 6,                a: "start", tx: pad.left + 8,       y1: pad.top + 18,             y2: pad.top + 36,             l1: "Fewer jobs", l2: "Faster wage growth" },
      { x: W - pad.right - 8 - boxW,  y: pad.top + 6,                a: "end",   tx: W - pad.right - 8,  y1: pad.top + 18,             y2: pad.top + 36,             l1: "More jobs",  l2: "Faster wage growth" },
      { x: pad.left + 8,              y: H - pad.bottom - 6 - boxH,  a: "start", tx: pad.left + 8,       y1: H - pad.bottom - 26,      y2: H - pad.bottom - 8,       l1: "Fewer jobs", l2: "Slower wage growth" },
      { x: W - pad.right - 8 - boxW,  y: H - pad.bottom - 6 - boxH,  a: "end",   tx: W - pad.right - 8,  y1: H - pad.bottom - 26,      y2: H - pad.bottom - 8,       l1: "More jobs",  l2: "Slower wage growth" }
    ];
    corners.forEach(q => {
      [ { y: q.y1, text: q.l1 }, { y: q.y2, text: q.l2 } ].forEach(row => {
        svg.appendChild(svgEl("text", {
          x: q.tx, y: row.y, "text-anchor": q.a,
          "font-family": "Jost, sans-serif", "font-size": "14", "font-weight": "700",
          fill: "#16191d", "paint-order": "stroke", stroke: "#ffffff", "stroke-width": "4",
          "stroke-linejoin": "round", "pointer-events": "none"
        }, row.text));
      });
    });

    const ordered = [...plotted].sort((a, b) => {
      const aT = (!exportMode && a.code === st.selectedCode) ? 3 : ((!exportMode && a.code === st.hoveredCode) ? 2 : (isActiveDot(a) ? 1 : 0));
      const bT = (!exportMode && b.code === st.selectedCode) ? 3 : ((!exportMode && b.code === st.hoveredCode) ? 2 : (isActiveDot(b) ? 1 : 0));
      return aT !== bT ? aT - bT : b.emp - a.emp;
    });

    const tip = document.getElementById("scatter-tip");
    const wrap = document.getElementById("scatter-wrap");

    let autoLbl;
    if (st.hl === "ai") {
      // Label all highlighted dots up to 20 (Top 10, Top 15, Top 20, Supersectors); cap at 12 for percentage cuts
      const byScore = [...activeSet].sort((a, b) => (metricVal(b) ?? -999) - (metricVal(a) ?? -999));
      const cap = activeSet.length <= 20 ? activeSet.length : 12;
      autoLbl = new Set(byScore.slice(0, cap).map(d => d.code));
    } else if (st.hl === "pick" && hlInfo.isHighlightActive) {
      // Label up to 25 picked industries (largest first if more than 25)
      const bySize = [...activeSet].sort((a, b) => b.emp - a.emp);
      autoLbl = new Set(bySize.slice(0, 25).map(d => d.code));
    } else if (st.hl === "sector" && activeSet.length <= 14) {
      autoLbl = new Set(activeSet.map(d => d.code));
    } else {
      const byX = [...activeSet].sort((a, b) => a.empChgPct - b.empChgPct);
      autoLbl = new Set([
        ...byX.slice(0, 4).map(d => d.code),
        ...byX.slice(-3).map(d => d.code)
      ]);
    }

    const placed = [
      ...(yB != null ? [{ x1: pad.left, y1: yB - 4, x2: W - pad.right, y2: yB + 4 }] : []),
      ...(avgLblBox ? [avgLblBox] : []),
      ...corners.map(q => ({ x1: q.x - 6, y1: q.y - 6, x2: q.x + boxW + 6, y2: q.y + boxH + 6 })),
      ...(activeSet.length <= 25 ? activeSet.map(d => {
        const bx = sx(d.empChgPct), by = sy(d.ahePct), br = sr(d.emp) + 2;
        return { x1: bx - br, y1: by - br, x2: bx + br, y2: by + br };
      }) : [])
    ];
    const hits = (a, b) => !(a.x2 < b.x1 || a.x1 > b.x2 || a.y2 < b.y1 || a.y1 > b.y2);

    const m = activeMetric();
    const labelQueue = [];

    ordered.forEach(d => {
      const active = isActiveDot(d);
      const isSel = !exportMode && d.code === st.selectedCode;
      const isHov = !exportMode && d.code === st.hoveredCode;
      const clamped = isOffScale(d);
      const cx = sx(d.empChgPct), cy = sy(d.ahePct), r = sr(d.emp);

      const dotFill = isSel ? "#d55e00" : (active ? "#0f5c66" : "#8b95a0");
      const dotOpacity = (isSel || isHov) ? 0.94 : (active ? 0.78 : (clamped ? 0.32 : 0.16));

      const c = svgEl("circle", {
        cx, cy, r: (isSel || isHov) ? r + 1.5 : r,
        fill: dotFill,
        "fill-opacity": dotOpacity,
        stroke: (isSel || isHov) ? "#16191d" : (clamped ? "#4e5c5e" : (active ? "#ffffff" : "none")),
        "stroke-width": isSel ? 2.4 : (isHov ? 1.8 : (clamped ? 1.3 : 1)),
        "stroke-dasharray": (!isSel && !isHov && clamped) ? "2.5,2" : "none",
        style: "cursor:pointer"
      });

      const matchTag = matchQualifier(d);
      const aeiWarn = (d.aei_cov != null && d.aei_cov < 75)
        ? ` <span class="tip-warn">(${Math.round(d.aei_cov)}% SOC cov)</span>`
        : "";
      const mVal = metricVal(d);
      const extraMetric = st.metric !== "pca"
        ? `<br>${escHtml(m.label)}: <strong>${mVal != null ? escHtml(m.fmt(mVal)) : "—"}</strong>${st.metric === "aei" ? aeiWarn : ""}`
        : "";
      const tierLine = (d.t_grow != null && d.t_auto != null)
        ? `<br>OpenAI tiers: ${Math.round(d.t_grow)}% grow, ${Math.round(d.t_auto)}% auto risk`
        : "";
      const edgeLine = clamped ? `<br><span class="tip-warn">Off-scale (pinned to axis edge)</span>` : "";

      const showTip = e => {
        tip.innerHTML =
          `<strong>${escHtml(d.name)}</strong><br>${escHtml(d.s2_name)}<br>` +
          `Jobs: ${fmtJobs(d.emp)} (${fmtJobsChg(d.empChgK)} / ${fmtPct(d.empChgPct)})<br>` +
          `Pay: ${fmtDollars(d.aheLvl)}/hr (${fmtPct(d.ahePct)} ${st.win === "chatgpt" ? "since Nov 2022" : `over ${st.win}m`})<br>` +
          `Consensus PCA: <strong>${d.s_pca != null ? d.s_pca.toFixed(1) : "—"}</strong>${escHtml(matchTag)}` +
          extraMetric + tierLine + edgeLine;
        const rc = wrap.getBoundingClientRect();
        let left = e.clientX - rc.left + 12, top = e.clientY - rc.top - 16;
        if (left + 295 > rc.width) left = Math.max(6, left - 305);
        tip.style.left = left + "px"; tip.style.top = Math.max(6, top) + "px";
        tip.classList.add("visible");
      };
      if (!exportMode) {
        c.addEventListener("mouseenter", showTip);
        c.addEventListener("mousemove", showTip);
        c.addEventListener("mouseleave", () => tip.classList.remove("visible"));
        c.addEventListener("click", evt => {
          evt.stopPropagation();
          if (st.hl === "pick" && !st.picks.has(d.code)) {
            st.picks.add(d.code);
          }
          st.lastUnpickedCode = null;
          st.selectedCode = d.code;
          st.scrollToSelected = true;
          renderAll();
        });
      }
      svg.appendChild(c);

      if (isSel || isHov || (active && (st.lvl === "2" || autoLbl.has(d.code)))) {
        labelQueue.push({ d, cx, cy, r, isSel, isHov, score: metricVal(d) ?? 0 });
      }
    });

    labelQueue.sort((a, b) => {
      const aP = a.isSel ? 3 : (a.isHov ? 2 : 1);
      const bP = b.isSel ? 3 : (b.isHov ? 2 : 1);
      if (aP !== bP) return bP - aP;
      return st.hl === "ai" ? (b.score - a.score) : (b.d.emp - a.d.emp);
    });

    labelQueue.forEach(({ d, cx, cy, r, isSel, isHov }) => {
      const txt = shortLabel(d);
      const ew = txt.length * 5.8 + 6;
      // Near offsets first, then callout offsets with subtle leader lines so Top 10 fits cleanly
      const offsets = [
        { dx: r + 6, dy: 4, a: "start", ldr: false },
        { dx: -(r + 6), dy: 4, a: "end", ldr: false },
        { dx: 0, dy: -(r + 6), a: "middle", ldr: false },
        { dx: 0, dy: r + 14, a: "middle", ldr: false },
        { dx: r + 6, dy: -(r + 5), a: "start", ldr: false },
        { dx: -(r + 6), dy: -(r + 5), a: "end", ldr: false },
        { dx: r + 6, dy: r + 13, a: "start", ldr: false },
        { dx: -(r + 6), dy: r + 13, a: "end", ldr: false }
      ];
      // Radial callout rings with leader lines for crowded clusters (e.g. Top 10)
      for (const dist of [20, 42, 68]) {
        for (let k = 0; k < 12; k++) {
          const ang = (k / 12) * Math.PI * 2 - Math.PI * 0.75;
          const dx = Math.round(Math.cos(ang) * (r + dist));
          const dy = Math.round(Math.sin(ang) * (r + dist));
          const a = dx > 10 ? "start" : (dx < -10 ? "end" : "middle");
          offsets.push({ dx, dy, a, ldr: true });
        }
      }
      let chosen = null;
      for (const o of offsets) {
        const lx = cx + o.dx, ly = cy + o.dy;
        const x1 = o.a === "start" ? lx : (o.a === "end" ? lx - ew : lx - ew / 2);
        const box = { x1: x1 - 2, y1: ly - 12, x2: x1 + ew + 2, y2: ly + 3 };
        if (x1 > pad.left && x1 + ew < W - pad.right && ly > pad.top + 10 && ly < H - pad.bottom - 6 && !placed.some(b => hits(box, b))) {
          chosen = { lx, ly, a: o.a, box, ldr: o.ldr };
          break;
        }
      }
      if (chosen) {
        placed.push(chosen.box);
        if (chosen.ldr) {
          const tx = chosen.a === "start" ? chosen.lx - 3 : (chosen.a === "end" ? chosen.lx + 3 : chosen.lx);
          const ty = chosen.ly - 4;
          svg.appendChild(svgEl("line", {
            x1: cx, y1: cy, x2: tx, y2: ty,
            stroke: "#8b95a0", "stroke-width": 0.9, "pointer-events": "none"
          }));
        }
        svg.appendChild(svgEl("text", {
          x: chosen.lx, y: chosen.ly, "text-anchor": chosen.a,
          "font-family": "Jost, sans-serif",
          "font-size": (isSel || isHov) ? "11.5" : "11",
          "font-weight": (isSel || isHov) ? "600" : "500",
          fill: (isSel || isHov) ? "#16191d" : "#2b3436",
          "paint-order": "stroke", stroke: "#ffffff", "stroke-width": "3", "stroke-linejoin": "round",
          "pointer-events": "none"
        }, txt));
      }
    });
  }

  const PAGE_SIZE = 15; // three columns of five; the CSS row count must match

  function renderBand(items, hlInfo) {
    const lvlName = st.lvl === "2" ? "Supersectors" : (st.lvl === "3d" ? "3-digit" : (st.lvl === "diff" ? "4-digit (BLS diffusion)" : "Most detailed"));
    const q = st.search.trim().toLowerCase();
    const m = activeMetric();

    const validAll = items.filter(d => d.emp != null && d.empChgPct != null && d.ahePct != null);

    // Filter directory when Sector or Most AI-exposed is active; show all in Pick mode so user can toggle any row
    const baseList = (st.hl === "sector" || st.hl === "ai")
      ? validAll.filter(d => hlInfo.highlightedCodes.has(d.code))
      : validAll;

    const filtered = baseList.filter(d =>
      !q || d.name.toLowerCase().includes(q) || d.code.includes(q) || (d.naics_code && d.naics_code.includes(q))
    );

    filtered.sort((a, b) => {
      if (st.hl === "pick") {
        const aP = st.picks.has(a.code) ? 1 : 0;
        const bP = st.picks.has(b.code) ? 1 : 0;
        if (aP !== bP) return bP - aP;
      }
      if (st.sort === "pct_asc") return a.empChgPct - b.empChgPct;
      if (st.sort === "k_asc") return a.empChgK - b.empChgK;
      if (st.sort === "k_desc") return b.empChgK - a.empChgK;
      if (st.sort === "ai_desc") return (metricVal(b) ?? -999) - (metricVal(a) ?? -999);
      if (st.sort === "emp_desc") return b.emp - a.emp;
      if (st.sort === "pay_desc") return (b.aheLvl ?? 0) - (a.aheLvl ?? 0);
      return a.name.localeCompare(b.name);
    });

    const showK = st.sort === "k_asc" || st.sort === "k_desc";
    const showAi = st.sort === "ai_desc" || st.hl === "ai";
    const sel = validAll.find(x => x.code === st.selectedCode);

    let headTitle = `All private (${filtered.length} ${lvlName})`;
    if (st.hl === "sector") {
      const secName = DATA.sectors.find(s => s.code === st.sector)?.name || "Sector";
      headTitle = `${secName} (${filtered.length} ${lvlName})`;
    } else if (st.hl === "ai") {
      headTitle = `Most AI-exposed by ${m.short} (${filtered.length} ${lvlName})`;
    } else if (st.hl === "pick") {
      headTitle = `All ${lvlName} (${hlInfo.targetN} highlighted)`;
    }
    document.getElementById("band-title").textContent = headTitle;

    const bandSub = document.getElementById("band-sub");
    if (st.hl === "pick") {
      bandSub.textContent = "Click any industry to add and inspect; remove via the × chips above or the Inspector";
    } else if (sel && st.lvl !== "2") {
      const inSec = st.hl === "sector" && st.sector === sel.s2;
      bandSub.innerHTML =
        `Selected: <strong>${escHtml(sel.name)}</strong> (${escHtml(sel.s2_name)}) — ` +
        `<button type="button" class="peer-jump" id="band-peer-btn">${inSec ? "Show all private industries" : `Highlight ${escHtml(sel.s2_name)} peers`}</button>`;
      const pbtn = document.getElementById("band-peer-btn");
      if (pbtn) {
        pbtn.addEventListener("click", () => {
          if (inSec) {
            st.hl = "none";
          } else {
            st.hl = "sector";
            st.sector = sel.s2;
            document.getElementById("sector-sel").value = st.sector;
          }
          renderAll();
        });
      }
    } else {
      bandSub.textContent = showAi
        ? `Showing ${winShort(st.win)} job change (%) and ${m.label} — hover to locate, click to inspect`
        : `Showing ${winShort(st.win)} job change (${showK ? "k" : "%"}) and hourly pay ($/hr) — hover to locate, click to inspect`;
    }

    // Search and sort run on the full list above; only then is it cut into pages.
    // A different list, order or search goes back to page 1; a click on a dot opens that dot's page.
    const listKey = [q, st.sort, st.metric, st.win, st.hl, filtered.map(d => d.code).sort().join()].join("|");
    if (listKey !== st.listKey) { st.listKey = listKey; st.page = 0; }
    if (st.scrollToSelected) {
      const at = filtered.findIndex(d => d.code === st.selectedCode);
      if (at >= 0) st.page = Math.floor(at / PAGE_SIZE);
      st.scrollToSelected = false;
    }
    const lastPage = Math.max(0, Math.ceil(filtered.length / PAGE_SIZE) - 1);
    st.page = Math.min(st.page, lastPage);
    const start = st.page * PAGE_SIZE;
    const pageItems = filtered.slice(start, start + PAGE_SIZE);
    document.getElementById("band-range").textContent = filtered.length
      ? `${start + 1}–${start + pageItems.length} of ${filtered.length}` : "0 results";
    document.getElementById("band-prev").disabled = st.page === 0;
    document.getElementById("band-next").disabled = st.page === lastPage;

    const grid = document.getElementById("band-grid");
    grid.innerHTML = "";
    if (!filtered.length) {
      const none = document.createElement("p");
      none.className = "band-empty";
      none.textContent = "No industries match in the current view";
      grid.appendChild(none);
    }
    pageItems.forEach(d => {
      const btn = document.createElement("button");
      btn.type = "button";
      const isSel = d.code === st.selectedCode;
      const isPicked = st.hl === "pick" && st.picks.has(d.code);
      btn.className = "band-item" + (isPicked ? " is-picked" : "") + (isSel ? " is-selected" : "");
      const cls = d.empChgPct < 0 ? "neg" : (d.empChgPct > 0 ? "pos" : "");
      const v1 = showK ? fmtJobsChg(d.empChgK) : fmtPct(d.empChgPct);
      const mv = metricVal(d);
      const v2 = showAi ? (mv != null ? m.bandFmt(mv) : "—") : `${fmtDollars(d.aheLvl)}/hr`;
      const mark = isPicked ? `<span class="pick-mark" aria-hidden="true"></span>` : "";
      btn.innerHTML =
        `<span class="band-item-name" title="${escHtml(d.name)}">${mark}${escHtml(d.name)}</span>` +
        `<span class="band-item-vals"><span class="${cls}">${v1}</span><span style="color:var(--muted)">${escHtml(v2)}</span></span>`;
      btn.addEventListener("mouseenter", () => { st.hoveredCode = d.code; renderScatter(items, hlInfo); });
      btn.addEventListener("mouseleave", () => { st.hoveredCode = null; renderScatter(items, hlInfo); });
      btn.addEventListener("click", () => {
        if (st.hl === "pick" && !st.picks.has(d.code)) {
          st.picks.add(d.code);
        }
        st.lastUnpickedCode = null;
        st.selectedCode = d.code;
        renderAll();
      });
      grid.appendChild(btn);
    });
  }

  function rangeStartIdx(rangeKey, minIdx = 0) {
    if (rangeKey === "all") return minIdx;
    const n = Number(rangeKey) || 48;
    return Math.max(minIdx, END_IDX - (n - 1));
  }

  function rangeLabel(rangeKey, allLabel = "All") {
    if (rangeKey === "24") return "2Y";
    if (rangeKey === "all") return allLabel;
    return "4Y";
  }

  const inspectorCharts = {};

  function drawLineChart(svgOrId, tipId, dates, seriesList, opts) {
    const isDetached = typeof svgOrId !== "string";
    const svg = isDetached ? svgOrId : document.getElementById(svgOrId);
    const tip = tipId ? document.getElementById(tipId) : null;
    if (!isDetached) inspectorCharts[svgOrId] = { dates, seriesList, opts };
    svg.innerHTML = "";
    if (tip) tip.classList.remove("visible");

    const isExport = Boolean(opts && opts.exportMode);
    const W = isExport ? (opts.exportWidth || 760) : 460;
    const H = isExport ? (opts.exportHeight || 355) : 198;
    const pad = isExport ? { top: 16, right: 112, bottom: 32, left: 60 } : { top: 14, right: 94, bottom: 26, left: 54 };
    const fontSize = isExport ? "12.5" : "10.5";
    const minEndGap = isExport ? 19 : 16;
    if (isExport) {
      svg.setAttribute("viewBox", `0 0 ${W} ${H}`);
      svg.setAttribute("width", String(W));
      svg.setAttribute("height", String(H));
    }
    const plotW = W - pad.left - pad.right;
    const plotH = H - pad.top - pad.bottom;

    const vals = [];
    seriesList.forEach(s => (s.values || []).forEach(v => { if (v != null && !Number.isNaN(v)) vals.push(v); }));
    if (!vals.length) {
      svg.appendChild(svgEl("text", { x: W / 2, y: H / 2, "text-anchor": "middle", "font-family": "Jost, sans-serif", "font-size": "12", fill: "#4e5c5e" }, "No series published"));
      return svg;
    }

    let yMin = Math.min(...vals), yMax = Math.max(...vals);
    if (opts.includeZero) { yMin = Math.min(yMin, 0); yMax = Math.max(yMax, 0); }
    const sp = Math.max(1, yMax - yMin);
    yMin -= sp * 0.08; yMax += sp * 0.1;

    const sx = i => pad.left + (i / Math.max(1, dates.length - 1)) * plotW;
    const sy = v => pad.top + plotH - ((v - yMin) / (yMax - yMin)) * plotH;

    for (let t = 0; t <= 3; t++) {
      const val = yMin + (t / 3) * (yMax - yMin);
      const py = sy(val);
      svg.appendChild(svgEl("line", { x1: pad.left, x2: W - pad.right, y1: py, y2: py, stroke: "#e6eeee", "stroke-width": 1 }));
      svg.appendChild(svgEl("text", { x: pad.left - 7, y: py + 4, "text-anchor": "end", "font-family": "Jost, sans-serif", "font-size": fontSize, fill: "#4e5c5e" }, opts.yFmt(val, yMax - yMin)));
    }

    if (opts.baseline != null && opts.baseline >= yMin && opts.baseline <= yMax) {
      const by = sy(opts.baseline);
      svg.appendChild(svgEl("line", { x1: pad.left, x2: W - pad.right, y1: by, y2: by, stroke: "#16191d", "stroke-width": 1 }));
    }

    const janIndices = [];
    dates.forEach((ds, i) => { if (ds.endsWith("-01")) janIndices.push(i); });
    const yearStep = janIndices.length > 6 ? 2 : 1;
    janIndices.forEach((i, k) => {
      if (k % yearStep !== 0 && k !== janIndices.length - 1) return;
      const px = sx(i);
      svg.appendChild(svgEl("text", { x: i === 0 ? px + 2 : px, y: H - 6, "text-anchor": i === 0 ? "start" : "middle", "font-family": "Jost, sans-serif", "font-size": fontSize, fill: "#4e5c5e" }, dates[i].slice(0, 4)));
    });

    const endLbls = [];
    seriesList.forEach(s => {
      const arr = s.values || [];
      let d = "", started = false, last = null;
      arr.forEach((v, i) => {
        if (v == null || Number.isNaN(v)) { started = false; return; }
        const px = sx(i), py = sy(v);
        d += (started ? " L " : "M ") + px.toFixed(1) + " " + py.toFixed(1);
        started = true;
        last = { x: px, y: py, v };
      });
      const op = s.dim ? "0.22" : "1";
      if (d) svg.appendChild(svgEl("path", { d, fill: "none", stroke: s.color, "stroke-width": s.width || 2.2, "stroke-dasharray": s.dash || "none", opacity: op }));
      if (last && s.endLabel) {
        svg.appendChild(svgEl("circle", { cx: last.x, cy: last.y, r: isExport ? 3.5 : 3, fill: s.color, opacity: op }));
        endLbls.push({ y: last.y, col: s.color, op, txt: s.endLabel(last.v) });
      }
    });

    endLbls.sort((a, b) => a.y - b.y);
    for (let iter = 0; iter < 8; iter++) {
      for (let i = 1; i < endLbls.length; i++) {
        const diff = endLbls[i].y - endLbls[i - 1].y;
        if (diff < minEndGap) { const sh = (minEndGap - diff) / 2; endLbls[i - 1].y -= sh; endLbls[i].y += sh; }
      }
    }
    endLbls.forEach(l => {
      svg.appendChild(svgEl("text", {
        x: W - pad.right + 8,
        y: Math.max(pad.top + 8, Math.min(H - pad.bottom - 2, l.y)) + 4,
        "font-family": "Jost, sans-serif", "font-size": fontSize, "font-weight": "600", fill: l.col, opacity: l.op
      }, l.txt));
    });

    if (isExport) return svg;

    const hoverLayer = svgEl("g", { class: "hover-layer" });
    const guide = svgEl("line", { x1: pad.left, x2: pad.left, y1: pad.top, y2: H - pad.bottom, stroke: "#8b95a0", "stroke-width": 1, "stroke-dasharray": "3,3", visibility: "hidden" });
    hoverLayer.appendChild(guide);
    const hoverDots = seriesList.map(s => {
      const c = svgEl("circle", { r: 4, fill: s.color, stroke: "#ffffff", "stroke-width": 1.5, visibility: "hidden" });
      hoverLayer.appendChild(c);
      return c;
    });
    svg.appendChild(hoverLayer);

    const hit = svgEl("rect", { x: pad.left, y: pad.top, width: plotW, height: plotH, fill: "transparent", style: "cursor:crosshair" });
    hit.addEventListener("pointermove", e => {
      const rect = svg.getBoundingClientRect();
      const relX = ((e.clientX - rect.left) / rect.width) * W;
      const idx = Math.max(0, Math.min(dates.length - 1, Math.round(((relX - pad.left) / plotW) * (dates.length - 1))));
      const px = sx(idx);
      guide.setAttribute("x1", px);
      guide.setAttribute("x2", px);
      guide.setAttribute("visibility", "visible");

      const lines = [`<strong>${fmtDateShort(dates[idx])}</strong>`];
      seriesList.forEach((s, si) => {
        const v = (s.values || [])[idx];
        if (v != null && !Number.isNaN(v)) {
          hoverDots[si].setAttribute("cx", px);
          hoverDots[si].setAttribute("cy", sy(v));
          hoverDots[si].setAttribute("visibility", s.dim ? "hidden" : "visible");
          if (!s.dim) {
            const label = s.name ? `${s.name}: ` : "";
            lines.push(`<div style="color:${s.color};font-weight:500">${label}${opts.tipFmt(v)}</div>`);
          }
        } else {
          hoverDots[si].setAttribute("visibility", "hidden");
        }
      });

      if (tip) {
        tip.innerHTML = lines.join("");
        tip.classList.add("visible");
        const plotBox = svg.parentElement.getBoundingClientRect();
        const tipX = e.clientX - plotBox.left;
        const tipY = e.clientY - plotBox.top;
        const flip = tipX > plotBox.width * 0.62;
        tip.style.left = (flip ? Math.max(4, tipX - tip.offsetWidth - 12) : tipX + 12) + "px";
        tip.style.top = Math.max(4, tipY - 24) + "px";
      }
    });
    hit.addEventListener("pointerleave", () => {
      guide.setAttribute("visibility", "hidden");
      hoverDots.forEach(c => c.setAttribute("visibility", "hidden"));
      if (tip) tip.classList.remove("visible");
    });
    svg.appendChild(hit);
  }

  function renderInteractiveLegend(elId, entries, focusKey) {
    const leg = document.getElementById(elId);
    if (!leg) return;
    const currentFocus = st[focusKey];
    leg.innerHTML = "";
    entries.forEach(ent => {
      const btn = document.createElement("button");
      btn.type = "button";
      const isFocused = currentFocus === ent.id;
      const isDim = currentFocus !== null && !isFocused;
      btn.className = isFocused ? "focused" : (isDim ? "dim" : "");
      btn.setAttribute("aria-pressed", isFocused ? "true" : "false");
      btn.innerHTML = `<i class="${ent.dashed ? "dashed" : ""}" style="background:${ent.color}"></i>${ent.label}`;
      btn.addEventListener("click", () => {
        st[focusKey] = st[focusKey] === ent.id ? null : ent.id;
        renderInspector(getAllComputed());
      });
      leg.appendChild(btn);
    });
    const reset = document.createElement("button");
    reset.type = "button";
    reset.className = "legend-reset";
    reset.textContent = "Reset";
    reset.hidden = currentFocus === null;
    reset.addEventListener("click", () => {
      st[focusKey] = null;
      renderInspector(getAllComputed());
    });
    leg.appendChild(reset);
  }

  function syncFigureMeta(prefix, rangeKey, allLabel = "All") {
    const group = document.getElementById(`${prefix}-range-group`);
    if (group) {
      group.querySelectorAll("button[data-range]").forEach(b => {
        b.classList.toggle("on", b.dataset.range === rangeKey);
      });
    }
    const note = document.getElementById(`${prefix}-filter-note`);
    const resetBtn = document.getElementById(`${prefix}-reset-btn`);
    const isCustom = rangeKey !== "48";
    if (note) {
      note.textContent = isCustom ? rangeLabel(rangeKey, allLabel) : "";
      note.hidden = !isCustom;
    }
    if (resetBtn) resetBtn.hidden = !isCustom;
  }

  let currentSelected = null;

  function renderInspector(items) {
    const d = items.find(x => x.code === st.selectedCode) || items[0];
    if (!d) return;
    currentSelected = d;

    const toYoy = (arr, startIdx, len) => Array.from({ length: len }, (_, k) => {
      const i = startIdx + k;
      return (i >= 12 && arr[i] != null && arr[i - 12] > 0) ? 100 * (arr[i] / arr[i - 12] - 1) : null;
    });

    const m = activeMetric();
    const mv = metricVal(d);
    const matchTag = matchQualifier(d);
    const lowCov = (st.metric === "aei" && d.aei_cov != null && d.aei_cov < 75) ? ` (${Math.round(d.aei_cov)}% cov)` : "";

    document.getElementById("ins-name").textContent = d.name;
    const insMeta = document.getElementById("ins-meta");
    const inSec = st.hl === "sector" && st.sector === d.s2;
    const isPicked = st.hl === "pick" && st.picks.has(d.code);
    insMeta.innerHTML =
      `<span>Sector: ${escHtml(d.s2_name)} | CES ${escHtml(d.code)}${d.naics_code && d.naics_code !== "-" ? ` | NAICS ${escHtml(d.naics_code)}` : ""} | Through ${fmtDateShort(END_DATE)}</span>` +
      (st.lvl !== "2"
        ? `<button type="button" class="peer-jump" id="ins-peer-btn">${inSec ? "Clear sector highlight" : `Highlight ${escHtml(d.s2_name)} peers`}</button>`
        : "") +
      `<button type="button" class="peer-jump" id="ins-pick-btn">${isPicked ? "Remove from picks" : "Add to picked highlight"}</button>`;

    const insPeerBtn = document.getElementById("ins-peer-btn");
    if (insPeerBtn) {
      insPeerBtn.addEventListener("click", () => {
        if (inSec) st.hl = "none";
        else {
          st.hl = "sector";
          st.sector = d.s2;
          document.getElementById("sector-sel").value = st.sector;
        }
        renderAll();
      });
    }
    const insPickBtn = document.getElementById("ins-pick-btn");
    if (insPickBtn) {
      insPickBtn.addEventListener("click", () => {
        if (st.hl !== "pick") st.hl = "pick";
        if (st.picks.has(d.code)) st.picks.delete(d.code);
        else st.picks.add(d.code);
        renderAll();
      });
    }

    const tierStr = (d.t_grow != null && d.t_auto != null)
      ? `${Math.round(d.t_grow)}% grow / ${Math.round(d.t_auto)}% auto`
      : "—";

    document.getElementById("ins-kpis").innerHTML =
      `<div class="ins-kpi"><span>${fmtDateShort(END_DATE)} jobs</span><strong>${fmtJobs(d.emp)}</strong></div>` +
      `<div class="ins-kpi"><span>Job chg (${winShort(st.win)})</span><strong class="${d.empChgK < 0 ? "neg" : "pos"}">${fmtJobsChg(d.empChgK)} (${fmtPct(d.empChgPct)})</strong></div>` +
      `<div class="ins-kpi"><span>Hourly pay (${winShort(st.win)})</span><strong>${fmtDollars(d.aheLvl)}/hr (${fmtPct(d.ahePct)})</strong></div>` +
      `<div class="ins-kpi"><span>${m.short} exposure</span><strong>${mv != null ? m.fmt(mv) : "—"}${matchTag}${lowCov}</strong></div>` +
      `<div class="ins-kpi"><span>OpenAI tiers</span><strong>${tierStr}</strong></div>`;

    const empFull   = DATA.ts.emp[d.code] || [];
    const tpEmpFull = DATA.ts.emp["05000000"] || [];
    const aheFull   = DATA.ts.ahe[d.code] || [];
    const pnFull    = DATA.ts.pn[d.code] || [];
    const tpAheFull = DATA.ts.ahe["05000000"] || [];

    // 1. Total jobs
    const jobsStart = rangeStartIdx(st.jobsRange, 0);
    const jobsDates = DATA.dates.slice(jobsStart, END_IDX + 1);
    document.getElementById("jobs-sub").textContent = `Monthly payroll employment (thousands, SA), ${fmtDateShort(jobsDates[0])}–${fmtDateShort(jobsDates[jobsDates.length - 1])}.`;
    syncFigureMeta("jobs", st.jobsRange, "Since 2019");
    drawLineChart("ts-jobs-svg", "jobs-tip", jobsDates, [
      { id: "emp", name: "Total jobs", values: empFull.slice(jobsStart, END_IDX + 1), color: "#0f5c66", width: 2.5, endLabel: v => fmtJobs(v) }
    ], {
      includeZero: false,
      yFmt: (v, sp) => v >= 1000 ? (v / 1000).toFixed(sp >= 400 ? 1 : 2) + "M" : Math.round(v).toLocaleString("en-US") + "k",
      tipFmt: v => fmtJobs(v)
    });

    // 2. 12-month job growth
    const jobspctStart = rangeStartIdx(st.jobspctRange, 12);
    const jobspctDates = DATA.dates.slice(jobspctStart, END_IDX + 1);
    document.getElementById("jobspct-sub").textContent = `12-month percent change in payrolls (SA), ${fmtDateShort(jobspctDates[0])}–${fmtDateShort(jobspctDates[jobspctDates.length - 1])}.`;
    syncFigureMeta("jobspct", st.jobspctRange, "Since 2020");
    renderInteractiveLegend("jobspct-legend", [
      { id: "ind", label: "Selected industry", color: "#0f5c66", dashed: false },
      { id: "tp",  label: "Total private", color: "#8b95a0", dashed: true }
    ], "jobspctFocus");
    const isJobDim = id => st.jobspctFocus !== null && st.jobspctFocus !== id;
    drawLineChart("ts-jobspct-svg", "jobspct-tip", jobspctDates, [
      { id: "tp",  name: "Total private",     values: toYoy(tpEmpFull, jobspctStart, jobspctDates.length), color: "#8b95a0", width: 1.5, dash: "4,3", dim: isJobDim("tp"),  endLabel: v => "Priv " + fmtPct(v) },
      { id: "ind", name: "Selected industry", values: toYoy(empFull,   jobspctStart, jobspctDates.length), color: "#0f5c66", width: 2.5, dim: isJobDim("ind"), endLabel: v => fmtPct(v) }
    ], {
      includeZero: true,
      baseline: 0,
      yFmt: v => { const r = Math.round(v); return (r > 0 ? "+" : "") + (r === 0 ? "0" : r) + "%"; },
      tipFmt: v => fmtPct(v)
    });

    const wageLegendEntries = [
      { id: "all", label: "All employees", color: "#0f5c66", dashed: false },
      { id: "pn",  label: "Prod & nonsupervisory", color: "#d55e00", dashed: false },
      { id: "tp",  label: "Total private", color: "#8b95a0", dashed: true }
    ];
    const isWageDim = id => st.wageFocus !== null && st.wageFocus !== id;

    // 3. Average hourly earnings ($/hr)
    const wagelvlStart = rangeStartIdx(st.wagelvlRange, 0);
    const wagelvlDates = DATA.dates.slice(wagelvlStart, END_IDX + 1);
    document.getElementById("wagelvl-sub").textContent = `Dollars per hour (SA), ${fmtDateShort(wagelvlDates[0])}–${fmtDateShort(wagelvlDates[wagelvlDates.length - 1])}.`;
    syncFigureMeta("wagelvl", st.wagelvlRange, "Since 2019");
    renderInteractiveLegend("wagelvl-legend", wageLegendEntries, "wageFocus");
    drawLineChart("ts-wagelvl-svg", "wagelvl-tip", wagelvlDates, [
      { id: "tp",  name: "Total private", values: tpAheFull.slice(wagelvlStart, END_IDX + 1), color: "#8b95a0", width: 1.5, dash: "4,3", dim: isWageDim("tp"),  endLabel: v => "Priv " + fmtDollars(v) },
      { id: "pn",  name: "Prod & nonsup", values: pnFull.slice(wagelvlStart, END_IDX + 1),    color: "#d55e00", width: 2.0, dim: isWageDim("pn"),  endLabel: v => "PN " + fmtDollars(v) },
      { id: "all", name: "All employees", values: aheFull.slice(wagelvlStart, END_IDX + 1),   color: "#0f5c66", width: 2.5, dim: isWageDim("all"), endLabel: v => "All " + fmtDollars(v) }
    ], {
      includeZero: false,
      yFmt: v => "$" + v.toFixed(0),
      tipFmt: v => fmtDollars(v)
    });

    // 4. Hourly earnings growth (% YoY)
    const wagepctStart = rangeStartIdx(st.wagepctRange, 12);
    const wagepctDates = DATA.dates.slice(wagepctStart, END_IDX + 1);
    document.getElementById("wagepct-sub").textContent = `Year-over-year percent change (SA), ${fmtDateShort(wagepctDates[0])}–${fmtDateShort(wagepctDates[wagepctDates.length - 1])}.`;
    syncFigureMeta("wagepct", st.wagepctRange, "Since 2020");
    renderInteractiveLegend("wagepct-legend", wageLegendEntries, "wageFocus");
    drawLineChart("ts-wagepct-svg", "wagepct-tip", wagepctDates, [
      { id: "tp",  name: "Total private", values: toYoy(tpAheFull, wagepctStart, wagepctDates.length), color: "#8b95a0", width: 1.5, dash: "4,3", dim: isWageDim("tp"),  endLabel: v => "Priv " + fmtPct(v) },
      { id: "pn",  name: "Prod & nonsup", values: toYoy(pnFull,    wagepctStart, wagepctDates.length), color: "#d55e00", width: 2.0, dim: isWageDim("pn"),  endLabel: v => "PN " + fmtPct(v) },
      { id: "all", name: "All employees", values: toYoy(aheFull,   wagepctStart, wagepctDates.length), color: "#0f5c66", width: 2.5, dim: isWageDim("all"), endLabel: v => "All " + fmtPct(v) }
    ], {
      includeZero: true,
      baseline: 0,
      yFmt: v => { const r = Math.round(v); return (r > 0 ? "+" : "") + (r === 0 ? "0" : r) + "%"; },
      tipFmt: v => fmtPct(v)
    });
  }

  function downloadSelectedCsv(rangeKey = "48", minIdx = 0, suffix = "") {
    const d = currentSelected;
    if (!d) return;
    const startIdx = rangeStartIdx(rangeKey, minIdx);
    const empA = DATA.ts.emp[d.code] || [];
    const tpEmpA = DATA.ts.emp["05000000"] || [];
    const aheA = DATA.ts.ahe[d.code] || [];
    const pnA  = DATA.ts.pn[d.code] || [];
    const tpA  = DATA.ts.ahe["05000000"] || [];

    const yoy = (arr, i) => (i >= 12 && arr[i] != null && arr[i - 12] > 0) ? (100 * (arr[i] / arr[i - 12] - 1)).toFixed(2) : "";
    const rows = [["date", "industry_code", "naics_code", "industry_name", "total_jobs_k", "jobs_yoy_pct", "total_private_jobs_yoy_pct", "all_ahe_usd", "all_ahe_yoy_pct", "pn_ahe_usd", "pn_ahe_yoy_pct", "total_private_ahe_usd", "total_private_ahe_yoy_pct"]];
    for (let i = startIdx; i <= END_IDX; i++) {
      rows.push([
        DATA.dates[i] + "-01",
        d.code,
        d.naics_code || "",
        `"${d.name.replace(/"/g, '""')}"`,
        empA[i] ?? "",
        yoy(empA, i),
        yoy(tpEmpA, i),
        aheA[i] ?? "",
        yoy(aheA, i),
        pnA[i] ?? "",
        yoy(pnA, i),
        tpA[i] ?? "",
        yoy(tpA, i)
      ]);
    }
    const blob = new Blob([rows.map(r => r.join(",")).join("\n") + "\n"], { type: "text/csv;charset=utf-8" });
    const a = document.createElement("a");
    a.href = URL.createObjectURL(blob);
    a.download = `ces_${suffix ? suffix + "_" : ""}${d.code}_${END_DATE}.csv`;
    a.click();
    setTimeout(() => URL.revokeObjectURL(a.href), 1500);
  }

  function downloadScatterCsv() {
    const view = getPickView();
    const valid = view.viewItems.filter(d => d.emp != null && d.empChgPct != null && d.ahePct != null);
    const hlInfo = computeHighlight(valid);
    const active = valid.filter(d => hlInfo.highlightedCodes.has(d.code));
    const exportRows = (st.hl === "pick" && st.hideBg && active.length > 0) ? active : valid;
    const baseIdx = baseIndexForWindow(st.win);
    const winMonths = END_IDX - baseIdx;
    const baseDate = DATA.dates[baseIdx] + "-01";
    const winSlug = st.win === "chatgpt" ? "since2022-11" : `${st.win}m`;
    const q = v => `"${String(v ?? "").replace(/"/g, '""')}"`;
    const rows = [[
      "industry_code", "naics_code", "naics_level", "in_active_tab", "industry_name", "sector_code", "sector_name",
      "window_months", "base_date", "end_date", "employment_k", "emp_change_k", "emp_change_pct",
      "ahe_usd", "ahe_change_pct",
      "pca_consensus_0_100", "aei_observed_pct", "eloundou_gpt_beta_pct", "msft_copilot_pct", "felten_lm_aioe_z",
      "openai_grow_pct", "openai_reorg_pct", "openai_auto_pct", "openai_less_pct",
      "pca_cov_pct", "aei_cov_pct", "oews_match_level", "oews_own_code", "highlighted"
    ]];
    exportRows.forEach(d => {
      rows.push([
        d.code, q(d.naics_code), q(naicsLevelLabel(d)), d.inActiveTab ? 1 : 0, q(d.name), d.s2, q(d.s2_name),
        winMonths, baseDate, END_DATE + "-01",
        d.emp != null ? d.emp : "",
        d.empChgK != null ? d.empChgK.toFixed(2) : "",
        d.empChgPct != null ? d.empChgPct.toFixed(2) : "",
        d.aheLvl != null ? d.aheLvl.toFixed(2) : "",
        d.ahePct != null ? d.ahePct.toFixed(2) : "",
        d.s_pca != null ? d.s_pca.toFixed(1) : "",
        d.s_aei != null ? d.s_aei.toFixed(2) : "",
        d.s_eloundou != null ? d.s_eloundou.toFixed(2) : "",
        d.s_msft != null ? d.s_msft.toFixed(2) : "",
        d.s_felten_lm != null ? d.s_felten_lm.toFixed(2) : "",
        d.t_grow != null ? d.t_grow.toFixed(1) : "",
        d.t_reorg != null ? d.t_reorg.toFixed(1) : "",
        d.t_auto != null ? d.t_auto.toFixed(1) : "",
        d.t_less != null ? d.t_less.toFixed(1) : "",
        d.pca_cov != null ? d.pca_cov.toFixed(1) : "",
        d.aei_cov != null ? d.aei_cov.toFixed(1) : "",
        d.ai_match || "",
        q(d.ai_own),
        hlInfo.highlightedCodes.has(d.code) ? 1 : 0
      ]);
    });
    const blob = new Blob([rows.map(r => r.join(",")).join("\n") + "\n"], { type: "text/csv;charset=utf-8" });
    const a = document.createElement("a");
    a.href = URL.createObjectURL(blob);
    a.download = `ces_scatter_${st.lvl}_${st.hl}_${winSlug}_${END_DATE}.csv`;
    a.click();
    setTimeout(() => URL.revokeObjectURL(a.href), 1500);
  }

  function buildExportLineSvg(svgId, exportWidth, exportHeight) {
    const rec = inspectorCharts[svgId];
    if (!rec) return document.getElementById(svgId);
    const out = document.createElementNS("http://www.w3.org/2000/svg", "svg");
    drawLineChart(out, null, rec.dates, rec.seriesList, Object.assign({}, rec.opts, { exportMode: true, exportWidth, exportHeight }));
    return out;
  }

  function inspectorLegendItems(svgId) {
    const rec = inspectorCharts[svgId];
    if (!rec || !rec.seriesList || rec.seriesList.length <= 1) return [];
    return rec.seriesList
      .filter(s => !s.dim && s.name)
      .map(s => ({ label: s.name, color: s.color, dash: s.dash ? s.dash.replace(/,/g, " ") : null }));
  }

  function buildInspectorVideoSpec(svgId, defaultTitle, subtitleText, ySpec, filenameId) {
    const rec = inspectorCharts[svgId];
    if (!rec || !rec.dates || !rec.dates.length) return null;
    const activeSer = rec.seriesList.filter(s => !s.dim);
    const chosen = activeSer.length ? activeSer : rec.seriesList;
    const series = chosen.map(s => ({
      key: s.id,
      label: s.name || s.id,
      color: s.color,
      dash: s.dash ? String(s.dash).replace(/,/g, " ") : undefined
    }));
    const data = rec.dates.map((ym, i) => {
      const row = { date: ym + "-01" };
      chosen.forEach(s => { row[s.id] = (s.values && s.values[i] != null && !Number.isNaN(s.values[i])) ? s.values[i] : null; });
      return row;
    });
    let y = Object.assign({}, ySpec || {});
    if (svgId === "ts-jobs-svg") {
      let maxVal = 0;
      chosen.forEach(s => (s.values || []).forEach(v => { if (v != null && !Number.isNaN(v)) maxVal = Math.max(maxVal, Math.abs(v)); }));
      y.decimals = maxVal < 100 ? 1 : 0;
    }
    const spec = {
      id: filenameId,
      type: "line",
      title: defaultTitle,
      subtitle: subtitleText,
      caption: "BLS, Current Employment Statistics, seasonally adjusted.",
      series,
      data,
      y
    };
    if (rec.opts && rec.opts.baseline != null) {
      spec.ref_lines = [{ value: rec.opts.baseline, solid: true }];
    }
    return spec;
  }

  function wireInspectorExport(prefix, svgId, ySpec, cfg) {
    MacroDeskPng.attachExportBar({
      toolsEl: document.getElementById(`${prefix}-footer-tools`),
      insertBefore: document.getElementById(`${prefix}-drawer-toggle`),
      pngBtnId: `dl-${prefix}-png`,
      videoBtnId: `dl-${prefix}-video`,
      statusEl: document.getElementById(`${prefix}-status`),
      getDefaultTitle: () => currentSelected ? `${currentSelected.name}: ${cfg.titleSuffix}` : cfg.titleSuffix,
      getDefaultSubtitle: () => document.getElementById(`${prefix}-sub`).textContent,
      getContextKey: () => currentSelected ? currentSelected.code : "",
      onExport: ({ title, subtitle, mode }) => {
        if (!currentSelected) return Promise.resolve();
        const opts = {
          title,
          subtitle: subtitle !== undefined ? subtitle : document.getElementById(`${prefix}-sub`).textContent,
          caption: "BLS, Current Employment Statistics, seasonally adjusted.",
          legend: inspectorLegendItems(svgId),
          buildSvg: (plotW, targetH) => buildExportLineSvg(svgId, plotW, targetH),
          scaleToPlotWidth: true,
          filename: `ces_${cfg.filePrefix}_${currentSelected.code}_${END_DATE}.png`
        };
        return mode === "copy" ? MacroDeskPng.copyPng(opts) : MacroDeskPng.exportPng(opts);
      },
      onVideo: ({ title, subtitle, triggerBtn, onTitleChange, onSubtitleChange }) => {
        if (!currentSelected || !window.MacroDeskVideo) return;
        const spec = buildInspectorVideoSpec(
          svgId,
          title,
          subtitle !== undefined ? subtitle : document.getElementById(`${prefix}-sub`).textContent,
          ySpec,
          `ces_${cfg.filePrefix}_${currentSelected.code}_${END_DATE}`
        );
        if (spec && MacroDeskVideo.isEligible(spec)) {
          MacroDeskVideo.openVideoDialog(spec, { title, subtitle: spec.subtitle, triggerBtn, onTitleChange, onSubtitleChange });
        }
      }
    });
  }

  function updatePickSuggestions() {
    const box = document.getElementById("pick-suggest");
    const input = document.getElementById("pick-search");
    const q = input.value.trim().toLowerCase();
    if (!q) {
      box.hidden = true;
      box.innerHTML = "";
      return;
    }
    const items = getAllComputed().filter(d => d.emp != null && d.empChgPct != null && d.ahePct != null);
    const scoreHit = d => {
      const nc = (d.naics_code || "").toLowerCase();
      const toks = itemTokens(d).map(t => t.toLowerCase());
      const nm = d.name.toLowerCase();
      if (nc === q || toks.includes(q)) return 0;
      if (nc.startsWith(q) || toks.some(t => t.startsWith(q))) return 1;
      if (nm.startsWith(q)) return 2;
      if (nm.includes(q)) return 3;
      if (d.s2_name.toLowerCase().includes(q)) return 4;
      return -1;
    };
    const hits = items
      .filter(d => !st.picks.has(d.code))
      .map(d => ({ d, rank: scoreHit(d) }))
      .filter(x => x.rank >= 0)
      .sort((a, b) => a.rank - b.rank || (b.d.emp || 0) - (a.d.emp || 0))
      .slice(0, 14)
      .map(x => x.d);

    if (!hits.length) {
      box.hidden = true;
      box.innerHTML = "";
      return;
    }
    box.innerHTML = "";
    hits.forEach(d => {
      const btn = document.createElement("button");
      btn.type = "button";
      btn.setAttribute("role", "option");
      btn.innerHTML = `<span>${escHtml(d.name)}</span><span class="ps-meta">${escHtml(suggestMetaTag(d))}</span>`;
      btn.addEventListener("click", () => {
        st.picks.add(d.code);
        st.selectedCode = d.code;
        input.value = "";
        box.hidden = true;
        renderAll();
      });
      box.appendChild(btn);
    });
    box.hidden = false;
  }

  function updateCaption() {
    const cap = document.getElementById("scatter-cap");
    if (!cap) return;
    if (st.hl === "ai") {
      cap.textContent = `BLS, Current Employment Statistics, seasonally adjusted; ${activeMetric().sourceNote} Mike Konczal.`;
    } else {
      cap.textContent = "BLS, Current Employment Statistics, seasonally adjusted; AI exposure via May 2025 BLS OEWS. Mike Konczal.";
    }
  }

  function renderAll() {
    document.querySelectorAll("#level-seg button").forEach(b => b.setAttribute("aria-pressed", b.dataset.lvl === st.lvl ? "true" : "false"));
    document.querySelectorAll("#hl-seg button").forEach(b => b.setAttribute("aria-pressed", b.dataset.hl === st.hl ? "true" : "false"));

    const view = getPickView();
    const items = view.viewItems;
    const valid = items.filter(d => d.emp != null && d.empChgPct != null && d.ahePct != null);
    const allValid = view.all.filter(d => d.emp != null && d.empChgPct != null && d.ahePct != null);
    const hlInfo = computeHighlight(valid);

    const active = hlInfo.isHighlightActive
      ? valid.filter(d => hlInfo.highlightedCodes.has(d.code))
      : valid;

    // Keep selection if it is plotted in this view, or if it was just unpicked in Pick mode;
    // otherwise default to the first highlighted dot (e.g. when opening a shared ?picks= link).
    const selOk = valid.some(d => d.code === st.selectedCode) ||
      (st.hl === "pick" && st.selectedCode === st.lastUnpickedCode && allValid.some(d => d.code === st.selectedCode));
    if (!selOk) {
      st.selectedCode = (active.length ? active[0] : valid[0])?.code || st.selectedCode;
      st.lastUnpickedCode = null;
    }

    updateHighlightControls(valid, hlInfo);
    updateCaption();
    renderScatter(items, hlInfo);
    renderBand(items, hlInfo);
    renderInspector(view.all);
    syncUrlState();
  }

  function init() {
    loadUrlState();

    document.getElementById("viz-sub").textContent =
      `Through ${DATA.meta.detail_label} — BLS publishes detailed industry wages one month behind the ${DATA.meta.headline_label} headline jobs report (seasonally adjusted).`;

    updateLevelCounts();

    const secSel = document.getElementById("sector-sel");
    const pickSecSel = document.getElementById("pick-add-sector");
    const placeholder = document.createElement("option");
    placeholder.value = "";
    placeholder.textContent = "Choose sector...";
    pickSecSel.appendChild(placeholder);

    DATA.sectors.filter(s => s.code !== "all").forEach(s => {
      const o1 = document.createElement("option");
      o1.value = s.code;
      o1.textContent = s.name;
      secSel.appendChild(o1);

      const o2 = document.createElement("option");
      o2.value = s.code;
      o2.textContent = s.name;
      pickSecSel.appendChild(o2);
    });
    secSel.value = st.sector;
    secSel.addEventListener("change", () => { st.sector = secSel.value; renderAll(); });

    pickSecSel.addEventListener("change", () => {
      const s2 = pickSecSel.value;
      if (!s2) return;
      const items = getLevelComputed().filter(d => d.emp != null && d.empChgPct != null && d.ahePct != null && d.s2 === s2);
      items.forEach(d => st.picks.add(d.code));
      pickSecSel.value = "";
      renderAll();
    });

    document.getElementById("pick-clear-btn").addEventListener("click", () => {
      st.picks.clear();
      renderAll();
    });

    document.getElementById("pick-hide-bg").addEventListener("change", e => {
      st.hideBg = e.target.checked;
      renderAll();
    });

    const pickSearch = document.getElementById("pick-search");
    const pickSuggest = document.getElementById("pick-suggest");
    pickSearch.addEventListener("input", updatePickSuggestions);
    pickSearch.addEventListener("focus", updatePickSuggestions);
    pickSearch.addEventListener("keydown", e => {
      if (e.key === "Escape") {
        pickSuggest.hidden = true;
      } else if (e.key === "ArrowDown" && !pickSuggest.hidden) {
        const first = pickSuggest.querySelector("button");
        if (first) { e.preventDefault(); first.focus(); }
      }
    });
    pickSuggest.addEventListener("keydown", e => {
      const opts = Array.from(pickSuggest.querySelectorAll("button"));
      const idx = opts.indexOf(document.activeElement);
      if (e.key === "Escape") {
        pickSuggest.hidden = true;
        pickSearch.focus();
      } else if (e.key === "ArrowDown" && idx >= 0) {
        e.preventDefault();
        opts[(idx + 1) % opts.length].focus();
      } else if (e.key === "ArrowUp" && idx >= 0) {
        e.preventDefault();
        if (idx === 0) pickSearch.focus();
        else opts[idx - 1].focus();
      }
    });
    document.addEventListener("click", e => {
      if (!e.target.closest(".pick-search-wrap")) {
        pickSuggest.hidden = true;
      }
    });

    if (st.hl === "ai") {
      st.sort = "ai_desc";
      document.getElementById("band-sort").value = "ai_desc";
    }

    const metricSel = document.getElementById("metric-sel");
    metricSel.value = st.metric;
    metricSel.addEventListener("change", () => { st.metric = metricSel.value; renderAll(); });

    const cutSel = document.getElementById("ai-cut-sel");
    cutSel.addEventListener("change", () => {
      if (st.lvl === "2") st.superCut = cutSel.value;
      else st.aiCut = cutSel.value;
      renderAll();
    });

    const winSel = document.getElementById("win-sel");
    winSel.value = st.win;
    winSel.addEventListener("change", e => {
      st.win = e.target.value;
      updateLevelCounts();
      renderAll();
    });

    document.getElementById("band-sort").addEventListener("change", e => { st.sort = e.target.value; renderAll(); });
    document.getElementById("band-search").addEventListener("input", e => { st.search = e.target.value; renderAll(); });
    document.getElementById("band-prev").addEventListener("click", () => { st.page -= 1; renderAll(); });
    document.getElementById("band-next").addEventListener("click", () => { st.page += 1; renderAll(); });

    document.querySelectorAll("#level-seg button").forEach(b => {
      b.addEventListener("click", () => { st.lvl = b.dataset.lvl; renderAll(); });
    });

    document.querySelectorAll("#hl-seg button").forEach(b => {
      b.addEventListener("click", () => {
        st.hl = b.dataset.hl;
        if (st.hl === "ai" && st.sort === "pct_asc") {
          st.sort = "ai_desc";
          document.getElementById("band-sort").value = "ai_desc";
        }
        renderAll();
      });
    });

    function wireDrawer(prefix, stateKey) {
      const toggle = document.getElementById(`${prefix}-drawer-toggle`);
      const drawer = document.getElementById(`${prefix}-drawer`);
      if (toggle && drawer) {
        toggle.addEventListener("click", () => {
          const open = drawer.hidden;
          drawer.hidden = !open;
          toggle.setAttribute("aria-expanded", String(open));
          toggle.textContent = open ? "Hide options" : "Dates / CSV";
        });
      }
      const group = document.getElementById(`${prefix}-range-group`);
      if (group) {
        group.querySelectorAll("button[data-range]").forEach(btn => {
          btn.addEventListener("click", () => {
            st[stateKey] = btn.dataset.range;
            renderInspector(getAllComputed());
          });
        });
      }
      const resetBtn = document.getElementById(`${prefix}-reset-btn`);
      if (resetBtn) {
        resetBtn.addEventListener("click", () => {
          st[stateKey] = "48";
          renderInspector(getAllComputed());
        });
      }
    }

    wireDrawer("jobs", "jobsRange");
    wireDrawer("jobspct", "jobspctRange");
    wireDrawer("wagelvl", "wagelvlRange");
    wireDrawer("wagepct", "wagepctRange");

    document.getElementById("dl-jobs-csv").addEventListener("click", () => downloadSelectedCsv(st.jobsRange, 0, "jobs"));
    document.getElementById("dl-jobspct-csv").addEventListener("click", () => downloadSelectedCsv(st.jobspctRange, 12, "jobs_yoy"));
    document.getElementById("dl-wagelvl-csv").addEventListener("click", () => downloadSelectedCsv(st.wagelvlRange, 0, "wages_level"));
    document.getElementById("dl-wagepct-csv").addEventListener("click", () => downloadSelectedCsv(st.wagepctRange, 12, "wages_yoy"));

    document.getElementById("dl-scatter-csv").addEventListener("click", downloadScatterCsv);

    MacroDeskPng.attachExportBar({
      toolsEl: document.getElementById("scatter-footer-tools"),
      insertBefore: document.getElementById("dl-scatter-csv"),
      pngBtnId: "dl-scatter-png",
      statusEl: document.getElementById("scatter-status"),
      getDefaultTitle: () => {
        const lvlName = st.lvl === "2" ? "Supersectors" : (st.lvl === "3d" ? "3-Digit Industries" : (st.lvl === "diff" ? "4-Digit Industries" : "Most Detailed Industries"));
        if (st.hl === "ai") return `Jobs and Wages in the Most AI-Exposed ${lvlName}`;
        if (st.hl === "sector") {
          const secName = DATA.sectors.find(s => s.code === st.sector)?.name || "";
          return `Jobs and Wages Across ${lvlName} — ${secName}`;
        }
        if (st.hl === "pick" && lastHlInfo && lastHlInfo.targetN > 0) {
          return `Jobs and Wages Across Selected ${lvlName}`;
        }
        return `Jobs and Wages Across ${lvlName}`;
      },
      getDefaultSubtitle: () => {
        const subParts = [`${winPhrase(st.win)} payroll and hourly earnings change through ${DATA.meta.detail_label} (seasonally adjusted).`];
        if (st.hl === "ai") subParts.push(`Highlighted by ${activeMetric().label}.`);
        return subParts.join(" ");
      },
      getContextKey: () => [st.lvl, st.hl, st.metric, st.lvl === "2" ? st.superCut : st.aiCut, st.sector, Array.from(st.picks).sort().join(","), st.hideBg ? "0" : "1", st.win].join("|"),
      onExport: ({ title, subtitle, mode }) => {
        const svg = document.getElementById("scatter-svg");
        if (!svg) return Promise.resolve();
        const hideBgActive = st.hl === "pick" && st.hideBg && lastHlInfo && lastHlInfo.targetN > 0;
        const opts = {
          title,
          subtitle: subtitle !== undefined ? subtitle : `${winPhrase(st.win)} payroll and hourly earnings change through ${DATA.meta.detail_label} (seasonally adjusted).`,
          caption: document.getElementById("scatter-cap").textContent,
          legend: scatterLegendItems(lastHlInfo, hideBgActive, true),
          buildSvg: (plotW, targetH) => {
            const out = document.createElementNS("http://www.w3.org/2000/svg", "svg");
            renderScatter(lastScatterItems || getPickView().viewItems, lastHlInfo, {
              svgTarget: out, exportMode: true, exportWidth: plotW, exportHeight: Math.max(360, targetH || 380)
            });
            return out;
          },
          scaleToPlotWidth: true,
          filename: `ces_scatter_${st.lvl}_${st.hl}_${st.win}_${END_DATE}.png`
        };
        return mode === "copy" ? MacroDeskPng.copyPng(opts) : MacroDeskPng.exportPng(opts);
      }
    });

    wireInspectorExport("jobs", "ts-jobs-svg", { suffix: "k", tick_decimals: 0 }, { titleSuffix: "Total Jobs", filePrefix: "jobs" });
    wireInspectorExport("jobspct", "ts-jobspct-svg", { suffix: "%", decimals: 1, tick_decimals: 0, signed: true, zero: true }, { titleSuffix: "12-Month Job Growth", filePrefix: "jobs_yoy" });
    wireInspectorExport("wagelvl", "ts-wagelvl-svg", { prefix: "$", decimals: 2, tick_decimals: 0 }, { titleSuffix: "Average Hourly Earnings", filePrefix: "wages_level" });
    wireInspectorExport("wagepct", "ts-wagepct-svg", { suffix: "%", decimals: 1, tick_decimals: 0, signed: true, zero: true }, { titleSuffix: "Hourly Earnings Growth", filePrefix: "wages_yoy" });

    renderAll();
  }

  init();
})();
