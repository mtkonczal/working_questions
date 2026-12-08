/* CES Industry Explorer — Working Questions Data Visualization Lab */
(function () {
  const rawEl = document.getElementById("ces-explorer-data");
  if (!rawEl) return;
  const DATA = JSON.parse(rawEl.textContent);

  const MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
  const END_IDX = DATA.dates.length - 1;
  const END_DATE = DATA.dates[END_IDX];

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

  function svgEl(tag, attrs = {}, text = null) {
    const el = document.createElementNS("http://www.w3.org/2000/svg", tag);
    for (const [k, v] of Object.entries(attrs)) el.setAttribute(k, v);
    if (text !== null) el.textContent = text;
    return el;
  }

  function calcWageStats(arr, t, wMonths = 12) {
    if (!arr) return { lvl: null, pct: null };
    const lvl = arr[t] ?? null;
    const base = (t - wMonths >= 0) ? arr[t - wMonths] : null;
    const pct = (lvl != null && base != null && base > 0) ? 100 * (lvl / base - 1) : null;
    return { lvl, pct };
  }

  function computeMetrics(item, t, wMonths) {
    const empArr = DATA.ts.emp[item.code];
    const aheArr = DATA.ts.ahe[item.code];
    const pnArr  = DATA.ts.pn[item.code];

    const emp = empArr ? empArr[t] : null;
    const empBase = (empArr && t - wMonths >= 0) ? empArr[t - wMonths] : null;
    const empChgK = (emp != null && empBase != null) ? (emp - empBase) : null;
    const empChgPct = (emp != null && empBase != null && empBase > 0) ? (100 * (emp / empBase - 1)) : null;

    const wAll = calcWageStats(aheArr, t, wMonths);
    const wPn  = calcWageStats(pnArr, t, wMonths);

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
    win: 12,
    lvl: "4",
    sector: "all",
    aiMode: false,       // Default to clean monochrome highlight; AI exposure is a single toggle button
    aiCut: "all",        // "all" | "15" | "20" | "25" | "top25"
    sort: "pct_asc",
    search: "",
    jobsRange: "48",     // "24" | "48" | "all"
    jobspctRange: "48",  // "24" | "48" | "all"
    wagelvlRange: "48",  // "24" | "48" | "all"
    wagepctRange: "48",  // "24" | "48" | "all"
    jobspctFocus: null,  // null | "ind" | "tp"
    wageFocus: null,     // null | "all" | "pn" | "tp"
    selectedCode: "31336000",
    hoveredCode: null
  };

  function getLevelComputed(lvlKey = st.lvl) {
    const raw = lvlKey === "diff"
      ? DATA.items.filter(d => d.in_diff)
      : DATA.items.filter(d => d.lvl === Number(lvlKey));
    return raw.map(d => computeMetrics(d, END_IDX, st.win));
  }

  function updateLevelCounts() {
    const labels = {
      "2": "Supersectors",
      "4": "3-digit",
      "diff": "4-digit / Diffusion",
      "6": "5-digit"
    };
    document.querySelectorAll("#level-seg button").forEach(btn => {
      const k = btn.dataset.lvl;
      const n = getLevelComputed(k).filter(d => d.emp != null && d.empChgPct != null && d.ahePct != null).length;
      btn.textContent = `${labels[k]} (${n})`;
    });
  }

  function getAiThreshold(validItems) {
    if (!st.aiMode || st.aiCut === "all") return -Infinity;
    if (st.aiCut === "top25") {
      const exps = validItems.map(d => d.ai_exp).filter(v => v != null).sort((a, b) => a - b);
      if (!exps.length) return -Infinity;
      return exps[Math.floor(exps.length * 0.75)];
    }
    return Number(st.aiCut);
  }

  function passesAiFilter(d, thresh) {
    if (!st.aiMode || thresh === -Infinity) return true;
    return d.ai_exp != null && d.ai_exp >= thresh;
  }

  function dotColor(d) {
    if (!st.aiMode) return d.code === st.selectedCode ? "#d55e00" : "#0f5c66";
    if (d.ai_exp == null) return "#8b95a0";
    if (d.ai_exp >= 25) return "#d55e00";
    if (d.ai_exp >= 15) return "#e0a81e";
    if (d.ai_exp >= 8)  return "#2f7eb2";
    return "#8b95a0";
  }

  function updateLegend(maxEmp) {
    const leg = document.getElementById("color-legend");
    if (!st.aiMode) {
      leg.innerHTML =
        `<span class="legend-item"><span class="swatch" style="background:#0f5c66"></span>Industries</span>` +
        `<span class="legend-item"><span class="swatch" style="background:#d55e00"></span>Selected industry</span>` +
        (st.sector !== "all" ? `<span class="legend-item" style="color:var(--accent)">Click empty space to reset to All private</span>` : "");
    } else {
      leg.innerHTML =
        `<span class="legend-item"><span class="swatch" style="background:#d55e00"></span>Very high (&ge;25%)</span>` +
        `<span class="legend-item"><span class="swatch" style="background:#e0a81e"></span>High (15–25%)</span>` +
        `<span class="legend-item"><span class="swatch" style="background:#2f7eb2"></span>Moderate (8–15%)</span>` +
        `<span class="legend-item"><span class="swatch" style="background:#8b95a0"></span>Low (&lt;8%)</span>`;
    }

    const refVals = maxEmp > 10000 ? [500, 5000, 20000] : (maxEmp > 2000 ? [100, 1000, 5000] : [50, 300, 1500]);
    const rFn = e => Math.max(4, Math.min(24, 3.2 + Math.sqrt(e / maxEmp) * 21));
    const chips = refVals.map(v => {
      const r = Math.min(11.5, Math.max(3.5, rFn(v) * 0.55));
      const dm = Math.ceil(r * 2 + 2);
      return `<span style="display:inline-flex;align-items:center;gap:4px"><svg width="${dm}" height="${dm}"><circle cx="${dm/2}" cy="${dm/2}" r="${r}" fill="none" stroke="#4e5c5e" stroke-width="1.2"/></svg>${fmtJobs(v)}</span>`;
    }).join("");
    document.getElementById("size-key").innerHTML = `<span>Bubble area = workers:</span> ${chips}`;
  }

  function renderScatter(items) {
    const svg = document.getElementById("scatter-svg");
    svg.innerHTML = "";
    const W = 1000, H = 435;
    svg.setAttribute("viewBox", `0 0 ${W} ${H}`);

    const pad = { top: 44, right: 24, bottom: 46, left: 48 };
    const plotW = W - pad.left - pad.right;
    const plotH = H - pad.top - pad.bottom;

    // Transparent background click target: clicking empty plot space resets highlighted sector to All private
    const bgRect = svgEl("rect", {
      x: 0, y: 0, width: W, height: H, fill: "transparent",
      style: st.sector !== "all" ? "cursor:pointer" : "cursor:default"
    });
    bgRect.addEventListener("click", () => {
      if (st.sector !== "all") {
        st.sector = "all";
        document.getElementById("sector-sel").value = "all";
        renderAll();
      }
    });
    svg.appendChild(bgRect);

    const valid = items.filter(d => d.emp != null && d.empChgPct != null && d.ahePct != null);
    if (!valid.length) return;
    const maxEmp = Math.max(...valid.map(d => d.emp));
    const aiThresh = getAiThreshold(valid);
    updateLegend(maxEmp);

    const aiFiltered = valid.filter(d => (st.sector === "all" || d.s2 === st.sector) && passesAiFilter(d, aiThresh));
    if (st.aiMode) {
      const totW = aiFiltered.reduce((s, d) => s + (d.emp || 0), 0);
      const pcts = aiFiltered.map(d => d.empChgPct).sort((a, b) => a - b);
      const med = pcts.length ? pcts[Math.floor(pcts.length / 2)] : null;
      const cutNote = st.aiCut === "top25" ? ` (>=${aiThresh.toFixed(1)}%)` : "";
      document.getElementById("ai-bar-stat").textContent =
        `${aiFiltered.length} of ${valid.length} industries${cutNote} | ${fmtJobs(totW)} workers | Median ${st.win}m job chg: ${fmtPct(med)}`;
    }

    const xs = valid.map(d => d.empChgPct);
    const ys = valid.map(d => d.ahePct);
    const xRawMin = Math.max(st.win === 24 ? -30 : -25, Math.min(-6, Math.min(...xs)));
    const xRawMax = Math.min(st.win === 24 ? 25 : 20, Math.max(6, Math.max(...xs)));
    const yRawMin = Math.max(st.win === 24 ? -15 : -12, Math.min(-2, Math.min(...ys) - 1.5));
    const yRawMax = Math.min(st.win === 24 ? 24 : 18, Math.max(st.win === 6 ? 6 : 8, Math.max(...ys)));

    const xGrid = niceTicks(xRawMin, xRawMax, 9);
    const yGrid = niceTicks(yRawMin, yRawMax, 8);
    const xMin = xGrid.min, xMax = xGrid.max;
    const yMin = yGrid.min, yMax = yGrid.max;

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

    // Horizontal y-axis title above top-left, x-axis title centered below
    svg.appendChild(svgEl("text", {
      x: 10, y: 20, "text-anchor": "start",
      "font-family": "Jost, sans-serif", "font-size": "13", "font-weight": "600", fill: "#16191d", "pointer-events": "none"
    }, `${st.win}-month hourly wage growth, all employees (%)`));
    svg.appendChild(svgEl("text", {
      x: pad.left + plotW / 2, y: H - 8, "text-anchor": "middle",
      "font-family": "Jost, sans-serif", "font-size": "13", "font-weight": "600", fill: "#16191d", "pointer-events": "none"
    }, `${st.win}-month job growth (%)`));

    // Secondary 0% wage hairline when within bounds
    if (yMin < 0 && yMax > 0) {
      svg.appendChild(svgEl("line", { x1: pad.left, x2: W - pad.right, y1: sy(0), y2: sy(0), stroke: "#8b95a0", "stroke-width": 1.2, "pointer-events": "none" }));
    }

    // Primary quadrant crosshairs: 0% job growth and private-sector average wage growth
    if (xMin < 0 && xMax > 0) {
      svg.appendChild(svgEl("line", { x1: sx(0), x2: sx(0), y1: pad.top, y2: H - pad.bottom, stroke: "#16191d", "stroke-width": 2.2, "pointer-events": "none" }));
    }

    const tpB = calcWageStats(DATA.ts.ahe["05000000"], END_IDX, st.win);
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

    // Four bold corner quadrant labels (sentence case, white text halo over gridlines)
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

    const isActiveDot = d => (st.sector === "all" || d.s2 === st.sector) && passesAiFilter(d, aiThresh);

    const ordered = [...valid].sort((a, b) => {
      const aT = a.code === st.selectedCode ? 3 : (a.code === st.hoveredCode ? 2 : (isActiveDot(a) ? 1 : 0));
      const bT = b.code === st.selectedCode ? 3 : (b.code === st.hoveredCode ? 2 : (isActiveDot(b) ? 1 : 0));
      return aT !== bT ? aT - bT : b.emp - a.emp;
    });

    const tip = document.getElementById("scatter-tip");
    const wrap = document.getElementById("scatter-wrap");

    const activeSet = valid.filter(isActiveDot);
    const byX = [...activeSet].sort((a, b) => a.empChgPct - b.empChgPct);
    const autoLbl = new Set([
      ...byX.slice(0, 4).map(d => d.code),
      ...byX.slice(-3).map(d => d.code)
    ]);

    const placed = [
      ...(yB != null ? [{ x1: pad.left, y1: yB - 4, x2: W - pad.right, y2: yB + 4 }] : []),
      ...(avgLblBox ? [avgLblBox] : []),
      ...corners.map(q => ({ x1: q.x - 6, y1: q.y - 6, x2: q.x + boxW + 6, y2: q.y + boxH + 6 })),
      ...(activeSet.length <= 15 ? activeSet.map(d => {
        const bx = sx(d.empChgPct), by = sy(d.ahePct), br = sr(d.emp) + 2;
        return { x1: bx - br, y1: by - br, x2: bx + br, y2: by + br };
      }) : [])
    ];
    const hits = (a, b) => !(a.x2 < b.x1 || a.x1 > b.x2 || a.y2 < b.y1 || a.y1 > b.y2);

    const labelQueue = [];
    ordered.forEach(d => {
      const active = isActiveDot(d);
      const isSel = d.code === st.selectedCode;
      const isHov = d.code === st.hoveredCode;
      const cx = sx(d.empChgPct), cy = sy(d.ahePct), r = sr(d.emp);

      const c = svgEl("circle", {
        cx, cy, r: (isSel || isHov) ? r + 1.5 : r,
        fill: dotColor(d),
        "fill-opacity": (isSel || isHov) ? 0.92 : (active ? 0.72 : 0.14),
        stroke: (isSel || isHov) ? "#16191d" : (active ? "#ffffff" : "none"),
        "stroke-width": isSel ? 2.4 : (isHov ? 1.8 : 1),
        style: "cursor:pointer"
      });

      const matchTag = (d.ai_match && d.ai_match.startsWith("parent_")) ? ` (${d.ai_match.replace("parent_", "parent ")})` : "";
      const showTip = e => {
        tip.innerHTML =
          `<strong>${d.name}</strong><br>${d.s2_name}<br>` +
          `Jobs: ${fmtJobs(d.emp)} (${fmtJobsChg(d.empChgK)} / ${fmtPct(d.empChgPct)})<br>` +
          `Pay: ${fmtDollars(d.aheLvl)}/hr (${fmtPct(d.ahePct)} over ${st.win}m)<br>` +
          `AEI exposure: ${d.ai_exp != null ? d.ai_exp.toFixed(1) + "%" + matchTag : "—"}`;
        const rc = wrap.getBoundingClientRect();
        let left = e.clientX - rc.left + 12, top = e.clientY - rc.top - 16;
        if (left + 255 > rc.width) left = Math.max(6, left - 270);
        tip.style.left = left + "px"; tip.style.top = Math.max(6, top) + "px";
        tip.classList.add("visible");
      };
      c.addEventListener("mouseenter", showTip);
      c.addEventListener("mousemove", showTip);
      c.addEventListener("mouseleave", () => tip.classList.remove("visible"));
      c.addEventListener("click", evt => {
        evt.stopPropagation();
        st.selectedCode = d.code;
        st.scrollToSelected = true;
        // Clicking an industry outside the currently highlighted sector frees the sector filter to All private
        if (st.sector !== "all" && d.s2 !== st.sector) {
          st.sector = "all";
          document.getElementById("sector-sel").value = "all";
        }
        renderAll();
      });
      svg.appendChild(c);

      if (isSel || isHov || (active && (st.lvl === "2" || autoLbl.has(d.code)))) {
        labelQueue.push({ d, cx, cy, r, isSel, isHov });
      }
    });

    // Place selected and hovered industry labels first so neighbors never crowd them out
    labelQueue.sort((a, b) => (b.isSel ? 2 : (b.isHov ? 1 : 0)) - (a.isSel ? 2 : (a.isHov ? 1 : 0)));
    labelQueue.forEach(({ d, cx, cy, r, isSel, isHov }) => {
      const txt = d.name.length > 26 ? d.name.slice(0, 24) + "…" : d.name;
      const ew = txt.length * 6 + 6;
      const offsets = [
        { dx: r + 6, dy: 4, a: "start" },
        { dx: -(r + 6), dy: 4, a: "end" },
        { dx: 0, dy: -(r + 6), a: "middle" },
        { dx: 0, dy: r + 14, a: "middle" }
      ];
      let chosen = null;
      for (const o of offsets) {
        const lx = cx + o.dx, ly = cy + o.dy;
        const x1 = o.a === "start" ? lx : (o.a === "end" ? lx - ew : lx - ew / 2);
        const box = { x1: x1 - 2, y1: ly - 12, x2: x1 + ew + 2, y2: ly + 3 };
        if (x1 > pad.left && x1 + ew < W - pad.right && ly > pad.top + 10 && ly < H - pad.bottom - 6 && !placed.some(b => hits(box, b))) {
          chosen = { lx, ly, a: o.a, box };
          break;
        }
      }
      if (chosen) {
        placed.push(chosen.box);
        svg.appendChild(svgEl("text", {
          x: chosen.lx, y: chosen.ly, "text-anchor": chosen.a,
          "font-family": "Jost, sans-serif",
          "font-size": (isSel || isHov) ? "11.5" : "11",
          "font-weight": (isSel || isHov) ? "600" : "400",
          fill: (isSel || isHov) ? "#16191d" : "#3a4547",
          "pointer-events": "none"
        }, txt));
      }
    });
  }

  function renderBand(items) {
    const secName = DATA.sectors.find(s => s.code === st.sector)?.name || "All private";
    const lvlName = st.lvl === "2" ? "Supersectors" : (st.lvl === "4" ? "3-digit" : (st.lvl === "diff" ? "4-digit / Diffusion" : "5-digit"));
    const q = st.search.trim().toLowerCase();

    const validAll = items.filter(d => d.emp != null && d.empChgPct != null && d.ahePct != null);
    const aiThresh = getAiThreshold(validAll);

    const filtered = validAll
      .filter(d => (st.sector === "all" || d.s2 === st.sector) && passesAiFilter(d, aiThresh))
      .filter(d => !q || d.name.toLowerCase().includes(q) || d.code.includes(q));

    filtered.sort((a, b) => {
      if (st.sort === "pct_asc") return a.empChgPct - b.empChgPct;
      if (st.sort === "k_asc") return a.empChgK - b.empChgK;
      if (st.sort === "k_desc") return b.empChgK - a.empChgK;
      if (st.sort === "ai_desc") return (b.ai_exp ?? -1) - (a.ai_exp ?? -1);
      if (st.sort === "emp_desc") return b.emp - a.emp;
      if (st.sort === "pay_desc") return (b.aheLvl ?? 0) - (a.aheLvl ?? 0);
      return a.name.localeCompare(b.name);
    });

    const showK = st.sort === "k_asc" || st.sort === "k_desc";
    const showAi = st.sort === "ai_desc";
    const sel = validAll.find(x => x.code === st.selectedCode);
    document.getElementById("band-title").textContent = `${secName} (${filtered.length} ${lvlName})`;
    const bandSub = document.getElementById("band-sub");
    if (sel && st.lvl !== "2") {
      const inSec = st.sector === sel.s2;
      bandSub.innerHTML =
        `Selected: <strong>${sel.name}</strong> (Sector: ${sel.s2_name}) — ` +
        `<button type="button" class="peer-jump" id="band-peer-btn">${inSec ? "Show all private industries" : `Filter to ${sel.s2_name} peers`}</button>`;
      const pbtn = document.getElementById("band-peer-btn");
      if (pbtn) {
        pbtn.addEventListener("click", () => {
          st.sector = inSec ? "all" : sel.s2;
          document.getElementById("sector-sel").value = st.sector;
          renderAll();
        });
      }
    } else {
      bandSub.textContent = showAi
        ? `Showing ${st.win}m job change (%) and AEI observed exposure (%) — hover to locate, click to inspect`
        : (showK
          ? `Showing ${st.win}m job change (k) and hourly pay ($/hr) — hover to locate, click to inspect below`
          : `Showing ${st.win}m job change (%) and hourly pay ($/hr) — hover to locate, click to inspect below`);
    }

    const grid = document.getElementById("band-grid");
    grid.innerHTML = "";
    let selectedEl = null;
    filtered.forEach(d => {
      const btn = document.createElement("button");
      btn.type = "button";
      const isSel = d.code === st.selectedCode;
      btn.className = "band-item" + (isSel ? " is-selected" : "");
      if (isSel) selectedEl = btn;
      const cls = d.empChgPct < 0 ? "neg" : (d.empChgPct > 0 ? "pos" : "");
      const v1 = showK ? fmtJobsChg(d.empChgK) : fmtPct(d.empChgPct);
      const v2 = showAi ? (d.ai_exp != null ? `AEI ${d.ai_exp.toFixed(1)}%` : "—") : `${fmtDollars(d.aheLvl)}/hr`;
      btn.innerHTML =
        `<span class="band-item-name" title="${d.name}">${d.name}</span>` +
        `<span class="band-item-vals"><span class="${cls}">${v1}</span><span style="color:var(--muted)">${v2}</span></span>`;
      btn.addEventListener("mouseenter", () => { st.hoveredCode = d.code; renderScatter(items); });
      btn.addEventListener("mouseleave", () => { st.hoveredCode = null; renderScatter(items); });
      btn.addEventListener("click", () => { st.selectedCode = d.code; renderAll(); });
      grid.appendChild(btn);
    });
    if (st.scrollToSelected && selectedEl) {
      selectedEl.scrollIntoView({ block: "nearest" });
      st.scrollToSelected = false;
    }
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
    const W = isExport ? 900 : 460;
    const H = isExport ? 375 : 198;
    const pad = isExport ? { top: 18, right: 125, bottom: 34, left: 66 } : { top: 14, right: 94, bottom: 26, left: 54 };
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

    // Interactive hover crosshair & tooltip (ignored in static PNG export)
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
        renderInspector(getLevelComputed());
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
      renderInspector(getLevelComputed());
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

    const matchTag = (d.ai_match && d.ai_match.startsWith("parent_")) ? ` (${d.ai_match.replace("parent_", "parent ")})` : "";
    document.getElementById("ins-name").textContent = d.name;
    const insMeta = document.getElementById("ins-meta");
    const inSec = st.sector === d.s2;
    insMeta.innerHTML =
      `<span>Sector: ${d.s2_name} | CES ${d.code} | Through ${fmtDateShort(END_DATE)}</span>` +
      (st.lvl !== "2"
        ? `<button type="button" class="peer-jump" id="ins-peer-btn">${inSec ? "Show all private" : `Highlight ${d.s2_name} peers`}</button>`
        : "");
    const insPeerBtn = document.getElementById("ins-peer-btn");
    if (insPeerBtn) {
      insPeerBtn.addEventListener("click", () => {
        st.sector = inSec ? "all" : d.s2;
        document.getElementById("sector-sel").value = st.sector;
        renderAll();
      });
    }
    document.getElementById("ins-kpis").innerHTML =
      `<div class="ins-kpi"><span>${fmtDateShort(END_DATE)} jobs</span><strong>${fmtJobs(d.emp)}</strong></div>` +
      `<div class="ins-kpi"><span>${st.win}m job chg</span><strong class="${d.empChgK < 0 ? "neg" : "pos"}">${fmtJobsChg(d.empChgK)} (${fmtPct(d.empChgPct)})</strong></div>` +
      `<div class="ins-kpi"><span>Hourly pay (${st.win}m)</span><strong>${fmtDollars(d.aheLvl)}/hr (${fmtPct(d.ahePct)})</strong></div>` +
      `<div class="ins-kpi"><span>AEI exposure</span><strong>${d.ai_exp != null ? d.ai_exp.toFixed(1) + "%" : "—"}${matchTag}</strong></div>` +
      `<div class="ins-kpi"><span>Prod/nonsup (${st.win}m)</span><strong>${d.pnLvl != null ? `${fmtDollars(d.pnLvl)} (${fmtPct(d.pnPct)})` : "—"}</strong></div>`;

    const empFull   = DATA.ts.emp[d.code] || [];
    const tpEmpFull = DATA.ts.emp["05000000"] || [];
    const aheFull   = DATA.ts.ahe[d.code] || [];
    const pnFull    = DATA.ts.pn[d.code] || [];
    const tpAheFull = DATA.ts.ahe["05000000"] || [];

    // 1. Total jobs (level)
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

    // 2. 12-month job growth (% YoY)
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

  // Working Questions-style CSV export for the selected industry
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
    const rows = [["date", "industry_code", "industry_name", "total_jobs_k", "jobs_yoy_pct", "total_private_jobs_yoy_pct", "all_ahe_usd", "all_ahe_yoy_pct", "pn_ahe_usd", "pn_ahe_yoy_pct", "total_private_ahe_usd", "total_private_ahe_yoy_pct"]];
    for (let i = startIdx; i <= END_IDX; i++) {
      rows.push([
        DATA.dates[i] + "-01",
        d.code,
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
    const items = getLevelComputed();
    const valid = items.filter(d => d.emp != null && d.empChgPct != null && d.ahePct != null);
    const aiThresh = getAiThreshold(valid);
    const active = valid.filter(d => (st.sector === "all" || d.s2 === st.sector) && passesAiFilter(d, aiThresh));
    const rows = [["industry_code", "industry_name", "sector_code", "window_months", "end_date", "employment_k", "emp_change_k", "emp_change_pct", "ahe_usd", "ahe_change_pct", "aei_observed_exposure_pct"]];
    active.forEach(d => {
      rows.push([
        d.code,
        `"${String(d.name || "").replace(/"/g, '""')}"`,
        d.s2,
        st.win,
        END_DATE + "-01",
        d.emp != null ? d.emp : "",
        d.empChgK != null ? d.empChgK.toFixed(2) : "",
        d.empChgPct != null ? d.empChgPct.toFixed(2) : "",
        d.aheLvl != null ? d.aheLvl.toFixed(2) : "",
        d.ahePct != null ? d.ahePct.toFixed(2) : "",
        d.ai_exp != null ? d.ai_exp.toFixed(2) : ""
      ]);
    });
    const blob = new Blob([rows.map(r => r.join(",")).join("\n") + "\n"], { type: "text/csv;charset=utf-8" });
    const a = document.createElement("a");
    a.href = URL.createObjectURL(blob);
    a.download = `ces_scatter_${st.lvl}_${st.win}m_${END_DATE}.csv`;
    a.click();
    setTimeout(() => URL.revokeObjectURL(a.href), 1500);
  }

  function buildExportLineSvg(svgId) {
    const rec = inspectorCharts[svgId];
    if (!rec) return document.getElementById(svgId);
    const out = document.createElementNS("http://www.w3.org/2000/svg", "svg");
    drawLineChart(out, null, rec.dates, rec.seriesList, Object.assign({}, rec.opts, { exportMode: true }));
    return out;
  }

  function inspectorLegendItems(svgId) {
    const rec = inspectorCharts[svgId];
    if (!rec || !rec.seriesList || rec.seriesList.length <= 1) return [];
    return rec.seriesList
      .filter(s => !s.dim && s.name)
      .map(s => ({ label: s.name, color: s.color, dash: s.dash ? s.dash.replace(/,/g, " ") : null }));
  }

  function scatterLegendItems() {
    if (!st.aiMode) {
      return [
        { label: "Industries", color: "#0f5c66", mark: "dot" },
        { label: "Selected industry", color: "#d55e00", mark: "dot" }
      ];
    }
    return [
      { label: "Very high (>=25%)", color: "#d55e00", mark: "dot" },
      { label: "High (15–25%)", color: "#e0a81e", mark: "dot" },
      { label: "Moderate (8–15%)", color: "#2f7eb2", mark: "dot" },
      { label: "Low (<8%)", color: "#8b95a0", mark: "dot" }
    ];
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
      getContextKey: () => currentSelected ? currentSelected.code : "",
      onExport: ({ title, mode }) => {
        if (!currentSelected) return Promise.resolve();
        const opts = {
          title,
          subtitle: document.getElementById(`${prefix}-sub`).textContent,
          caption: "BLS, Current Employment Statistics, seasonally adjusted.",
          legend: inspectorLegendItems(svgId),
          buildSvg: () => buildExportLineSvg(svgId),
          scaleToPlotWidth: true,
          filename: `ces_${cfg.filePrefix}_${currentSelected.code}_${END_DATE}.png`
        };
        return mode === "copy" ? MacroDeskPng.copyPng(opts) : MacroDeskPng.exportPng(opts);
      },
      onVideo: ({ title, triggerBtn, onTitleChange }) => {
        if (!currentSelected || !window.MacroDeskVideo) return;
        const spec = buildInspectorVideoSpec(
          svgId,
          title,
          document.getElementById(`${prefix}-sub`).textContent,
          ySpec,
          `ces_${cfg.filePrefix}_${currentSelected.code}_${END_DATE}`
        );
        if (spec && MacroDeskVideo.isEligible(spec)) {
          MacroDeskVideo.openVideoDialog(spec, { title, triggerBtn, onTitleChange });
        }
      }
    });
  }

  function renderAll() {
    document.querySelectorAll("#level-seg button").forEach(b => b.setAttribute("aria-pressed", b.dataset.lvl === st.lvl ? "true" : "false"));
    document.getElementById("ai-toggle-btn").setAttribute("aria-pressed", st.aiMode ? "true" : "false");
    document.querySelectorAll("#ai-cut-seg button").forEach(b => b.setAttribute("aria-pressed", b.dataset.cut === st.aiCut ? "true" : "false"));
    document.getElementById("ai-bar").hidden = !st.aiMode;

    const items = getLevelComputed();
    const valid = items.filter(d => d.emp != null && d.empChgPct != null && d.ahePct != null);
    const aiThresh = getAiThreshold(valid);
    const active = valid.filter(d => (st.sector === "all" || d.s2 === st.sector) && passesAiFilter(d, aiThresh));
    if (active.length && !active.some(d => d.code === st.selectedCode)) {
      st.selectedCode = active[0].code;
    }

    renderScatter(items);
    renderBand(items);
    renderInspector(items);
  }

  function init() {
    document.getElementById("viz-sub").textContent =
      `Through ${DATA.meta.detail_label}, seasonally adjusted (BLS detailed industries lag the headline jobs report by one month).`;

    updateLevelCounts();

    const secSel = document.getElementById("sector-sel");
    DATA.sectors.forEach(s => {
      const o = document.createElement("option");
      o.value = s.code;
      o.textContent = s.name;
      secSel.appendChild(o);
    });
    secSel.value = st.sector;
    secSel.addEventListener("change", () => { st.sector = secSel.value; renderAll(); });

    document.getElementById("win-sel").addEventListener("change", e => {
      st.win = Number(e.target.value);
      updateLevelCounts();
      renderAll();
    });
    document.getElementById("band-sort").addEventListener("change", e => { st.sort = e.target.value; renderAll(); });
    document.getElementById("band-search").addEventListener("input", e => { st.search = e.target.value; renderAll(); });

    document.querySelectorAll("#level-seg button").forEach(b => {
      b.addEventListener("click", () => { st.lvl = b.dataset.lvl; renderAll(); });
    });
    document.getElementById("ai-toggle-btn").addEventListener("click", () => {
      st.aiMode = !st.aiMode;
      renderAll();
    });
    document.querySelectorAll("#ai-cut-seg button").forEach(b => {
      b.addEventListener("click", () => { st.aiCut = b.dataset.cut; renderAll(); });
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
            renderInspector(getLevelComputed());
          });
        });
      }
      const resetBtn = document.getElementById(`${prefix}-reset-btn`);
      if (resetBtn) {
        resetBtn.addEventListener("click", () => {
          st[stateKey] = "48";
          renderInspector(getLevelComputed());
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
        const lvlName = st.lvl === "2" ? "Supersectors" : (st.lvl === "4" ? "3-Digit Industries" : (st.lvl === "diff" ? "4-Digit Industries" : "5-Digit Industries"));
        const secName = st.sector === "all" ? "" : (" — " + (DATA.sectors.find(s => s.code === st.sector)?.name || ""));
        return `Jobs and Wages Across ${lvlName}${secName}`;
      },
      getContextKey: () => [st.lvl, st.sector, st.win].join("|"),
      onExport: ({ title, mode }) => {
        const svg = document.getElementById("scatter-svg");
        if (!svg) return Promise.resolve();
        const opts = {
          title,
          subtitle: document.getElementById("viz-sub").textContent + ` (${st.win}-month change).`,
          caption: "BLS, Current Employment Statistics, seasonally adjusted; AEI observed exposure via May 2025 BLS OEWS.",
          legend: scatterLegendItems(),
          svg,
          scaleToPlotWidth: true,
          filename: `ces_scatter_${st.lvl}_${st.win}m_${END_DATE}.png`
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
