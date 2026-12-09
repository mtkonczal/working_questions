/* AI Exposure and Occupation Employment — Working Questions Data Visualization Lab */
(function () {
  const rawEl = document.getElementById("ai-occ-data");
  if (!rawEl) return;
  const DATA = JSON.parse(rawEl.textContent);

  const MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
  const END_IDX = DATA.dates.length - 1;
  const END_DATE = DATA.dates[END_IDX];
  const CHATGPT_IDX = DATA.dates.indexOf("2022-11");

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

  function svgEl(tag, attrs = {}, text = null) {
    const el = document.createElementNS("http://www.w3.org/2000/svg", tag);
    for (const [k, v] of Object.entries(attrs)) el.setAttribute(k, v);
    if (text !== null) el.textContent = text;
    return el;
  }

  function baseIndexForWindow(winKey) {
    if (winKey === "chatgpt" && CHATGPT_IDX >= 0) return CHATGPT_IDX;
    const n = Number(winKey) || 12;
    return Math.max(0, END_IDX - n);
  }

  function winLabel(winKey) {
    if (winKey === "chatgpt") return "Since Nov 2022";
    return `${winKey}-month`;
  }

  function computeMetrics(item, winKey) {
    const empArr = DATA.ts.emp12[item.code];
    const urArr  = DATA.ts.ur12[item.code];
    const baseIdx = baseIndexForWindow(winKey);
    const emp = empArr ? empArr[END_IDX] : null;
    const empBase = empArr ? empArr[baseIdx] : null;
    const empChgK = (emp != null && empBase != null) ? (emp - empBase) : null;
    const empChgPct = (emp != null && empBase != null && empBase > 0) ? (100 * (emp / empBase - 1)) : null;
    const ur = urArr ? urArr[END_IDX] : null;
    return { ...item, emp, empChgK, empChgPct, ur };
  }

  const st = {
    win: "12",
    lvl: "3",
    major: "all",
    sort: "ai_desc",
    search: "",
    jobsRange: "48",
    jobspctRange: "48",
    jobspctFocus: null,
    selectedCode: "M3_15-1200",
    hoveredCode: null
  };

  function getLevelComputed(lvlKey = st.lvl) {
    const raw = DATA.items.filter(d => d.lvl === Number(lvlKey));
    return raw.map(d => computeMetrics(d, st.win));
  }

  function updateLevelCounts() {
    const labels = { "2": "Major groups", "3": "Minor groups", "4": "Detailed" };
    document.querySelectorAll("#level-seg button").forEach(btn => {
      const k = btn.dataset.lvl;
      const n = getLevelComputed(k).filter(d => d.emp != null && d.empChgPct != null && d.ai_exp != null).length;
      btn.textContent = `${labels[k]} (${n})`;
    });
  }

  function updateLegend(maxEmp) {
    const leg = document.getElementById("color-legend");
    leg.innerHTML =
      `<span class="legend-item"><span class="swatch" style="background:#0f5c66"></span>Occupations</span>` +
      `<span class="legend-item"><span class="swatch" style="background:#d55e00"></span>Selected occupation</span>` +
      (st.major !== "all" ? `<span class="legend-item" style="color:var(--accent)">Click empty space to reset to All occupations</span>` : "");

    const refVals = maxEmp > 10000 ? [500, 5000, 15000] : (maxEmp > 2500 ? [250, 1500, 5000] : [250, 1000, 3000]);
    const rFn = e => Math.max(4, Math.min(23, 3.2 + Math.sqrt(e / maxEmp) * 20));
    const chips = refVals.map(v => {
      const r = Math.min(11, Math.max(3.5, rFn(v) * 0.55));
      const dm = Math.ceil(r * 2 + 2);
      return `<span style="display:inline-flex;align-items:center;gap:4px"><svg width="${dm}" height="${dm}"><circle cx="${dm/2}" cy="${dm/2}" r="${r}" fill="none" stroke="#4e5c5e" stroke-width="1.2"/></svg>${fmtJobs(v)}</span>`;
    }).join("");
    document.getElementById("size-key").innerHTML = `<span>Bubble area = 12m avg workers:</span> ${chips}`;
  }

  function renderScatter(items) {
    const svg = document.getElementById("scatter-svg");
    svg.innerHTML = "";
    const W = 960, H = 405;
    svg.setAttribute("viewBox", `0 0 ${W} ${H}`);

    const pad = { top: 26, right: 28, bottom: 44, left: 58 };
    const plotW = W - pad.left - pad.right;
    const plotH = H - pad.top - pad.bottom;

    const bgRect = svgEl("rect", {
      x: 0, y: 0, width: W, height: H, fill: "transparent",
      style: st.major !== "all" ? "cursor:pointer" : "cursor:default"
    });
    bgRect.addEventListener("click", () => {
      if (st.major !== "all") {
        st.major = "all";
        document.getElementById("major-sel").value = "all";
        renderAll();
      }
    });
    svg.appendChild(bgRect);

    const valid = items.filter(d => d.emp != null && d.empChgPct != null && d.ai_exp != null);
    if (!valid.length) return;
    const maxEmp = Math.max(...valid.map(d => d.emp));
    updateLegend(maxEmp);

    const xs = valid.map(d => d.ai_exp);
    const ys = valid.map(d => d.empChgPct);
    const xMin = 0;
    const xMax = Math.min(90, Math.max(40, Math.ceil(Math.max(...xs) / 10) * 10));
    const yMin = Math.max(-30, Math.min(-10, Math.floor(Math.min(...ys) / 5) * 5));
    const yMax = Math.min(35, Math.max(10, Math.ceil(Math.max(...ys) / 5) * 5));

    const sx = x => pad.left + ((Math.max(xMin, Math.min(xMax, x)) - xMin) / (xMax - xMin)) * plotW;
    const sy = y => pad.top + plotH - ((Math.max(yMin, Math.min(yMax, y)) - yMin) / (yMax - yMin)) * plotH;
    const sr = emp => Math.max(4, Math.min(23, 3.2 + Math.sqrt(emp / maxEmp) * 20));

    for (let t = 0; t <= 4; t++) {
      const val = yMin + (t / 4) * (yMax - yMin);
      const py = sy(val);
      svg.appendChild(svgEl("line", { x1: pad.left, x2: W - pad.right, y1: py, y2: py, stroke: "#e6eeee", "stroke-width": 1, "pointer-events": "none" }));
      const r = Math.round(val);
      svg.appendChild(svgEl("text", { x: pad.left - 8, y: py + 4, "text-anchor": "end", "font-family": "Jost, sans-serif", "font-size": "11.5", fill: "#4e5c5e", "pointer-events": "none" }, (r > 0 ? "+" : "") + (r === 0 ? "0" : r) + "%"));
    }

    for (let t = 0; t <= 6; t++) {
      const val = xMin + (t / 6) * (xMax - xMin);
      const px = sx(val);
      if (t > 0 && px - pad.left < 24) continue;
      svg.appendChild(svgEl("line", { x1: px, x2: px, y1: H - pad.bottom, y2: H - pad.bottom + 4, stroke: "#4e5c5e", "stroke-width": 1, "pointer-events": "none" }));
      svg.appendChild(svgEl("text", { x: px, y: H - pad.bottom + 18, "text-anchor": "middle", "font-family": "Jost, sans-serif", "font-size": "11.5", fill: "#4e5c5e", "pointer-events": "none" }, Math.round(val) + "%"));
    }

    // Bold black y = 0% horizontal axis
    if (yMin < 0 && yMax > 0) {
      svg.appendChild(svgEl("line", { x1: pad.left, x2: W - pad.right, y1: sy(0), y2: sy(0), stroke: "#16191d", "stroke-width": 2.2, "pointer-events": "none" }));
    }

    // Dashed All employed horizontal benchmark
    const totArr = DATA.ts.emp12["0000"] || [];
    const baseIdx = baseIndexForWindow(st.win);
    let totPct = null;
    const placed = [
      { x1: W - pad.right - 220, y1: pad.top, x2: W - pad.right, y2: pad.top + 22 },
      { x1: W - pad.right - 220, y1: H - pad.bottom - 24, x2: W - pad.right, y2: H - pad.bottom }
    ];
    if (totArr[END_IDX] != null && totArr[baseIdx] > 0) {
      totPct = 100 * (totArr[END_IDX] / totArr[baseIdx] - 1);
      if (totPct >= yMin && totPct <= yMax) {
        const by = sy(totPct);
        svg.appendChild(svgEl("line", { x1: pad.left, x2: W - pad.right, y1: by, y2: by, stroke: "#8b95a0", "stroke-width": 1.3, "stroke-dasharray": "5,4", "pointer-events": "none" }));
        const lblY = totPct >= 0 ? by - 6 : by + 13;
        svg.appendChild(svgEl("text", {
          x: W - pad.right - 6, y: lblY,
          "text-anchor": "end",
          "font-family": "Jost, sans-serif", "font-size": "11", fill: "#4e5c5e", "pointer-events": "none"
        }, `All employed (${fmtPct(totPct)})`));
        placed.push({ x1: W - pad.right - 150, y1: lblY - 12, x2: W - pad.right, y2: lblY + 4 });
      }
    }

    // Quiet right-hand corner labels (high AI exposure side)
    svg.appendChild(svgEl("text", { x: W - pad.right - 8, y: pad.top + 14, "text-anchor": "end", "font-family": "Jost, sans-serif", "font-size": "12", "font-weight": "600", fill: "#4e5c5e", "pointer-events": "none" }, "Higher AI exposure, adding jobs"));
    svg.appendChild(svgEl("text", { x: W - pad.right - 8, y: H - pad.bottom - 8, "text-anchor": "end", "font-family": "Jost, sans-serif", "font-size": "12", "font-weight": "600", fill: "#4e5c5e", "pointer-events": "none" }, "Higher AI exposure, cutting jobs"));

    const yAxisTxt = st.win === "chatgpt"
      ? `Employment change, Nov 2022–${fmtDateShort(END_DATE)} (%)`
      : `${st.win}-month employment change (%)`;
    svg.appendChild(svgEl("text", { x: pad.left + plotW / 2, y: H - 6, "text-anchor": "middle", "font-family": "Jost, sans-serif", "font-size": "12", "font-weight": "500", fill: "#16191d", "pointer-events": "none" }, "AEI observed AI exposure (%)"));
    svg.appendChild(svgEl("text", {
      x: 15, y: pad.top + plotH / 2, "text-anchor": "middle",
      transform: `rotate(-90 15 ${pad.top + plotH / 2})`,
      "font-family": "Jost, sans-serif", "font-size": "12", "font-weight": "500", fill: "#16191d", "pointer-events": "none"
    }, yAxisTxt));

    const isActiveDot = d => st.major === "all" || d.major === st.major;
    const ordered = [...valid].sort((a, b) => {
      const aT = a.code === st.selectedCode ? 3 : (a.code === st.hoveredCode ? 2 : (isActiveDot(a) ? 1 : 0));
      const bT = b.code === st.selectedCode ? 3 : (b.code === st.hoveredCode ? 2 : (isActiveDot(b) ? 1 : 0));
      return aT !== bT ? aT - bT : b.emp - a.emp;
    });

    const activeSet = valid.filter(isActiveDot);
    const byAi = [...activeSet].sort((a, b) => b.ai_exp - a.ai_exp);
    const byY  = [...activeSet].sort((a, b) => a.empChgPct - b.empChgPct);
    const autoLbl = new Set([
      ...byAi.slice(0, 5).map(d => d.code),
      ...byY.slice(0, 2).map(d => d.code),
      ...byY.slice(-2).map(d => d.code)
    ]);

    const hits = (a, b) => !(a.x2 < b.x1 || a.x1 > b.x2 || a.y2 < b.y1 || a.y1 > b.y2);

    const tip = document.getElementById("scatter-tip");
    const wrap = document.getElementById("scatter-wrap");

    ordered.forEach(d => {
      const active = isActiveDot(d);
      const isSel = d.code === st.selectedCode;
      const isHov = d.code === st.hoveredCode;
      const cx = sx(d.ai_exp), cy = sy(d.empChgPct), r = sr(d.emp);

      const c = svgEl("circle", {
        cx, cy, r: (isSel || isHov) ? r + 1.5 : r,
        fill: isSel ? "#d55e00" : "#0f5c66",
        "fill-opacity": (isSel || isHov) ? 0.92 : (active ? 0.72 : 0.14),
        stroke: (isSel || isHov) ? "#16191d" : (active ? "#ffffff" : "none"),
        "stroke-width": isSel ? 2.4 : (isHov ? 1.8 : 1),
        style: "cursor:pointer"
      });

      const showTip = e => {
        tip.innerHTML =
          `<strong>${d.name}</strong><br>${d.major_name}<br>` +
          `12m avg jobs: ${fmtJobs(d.emp)} (${fmtJobsChg(d.empChgK)} / ${fmtPct(d.empChgPct)})<br>` +
          `AEI observed exposure: <strong>${d.ai_exp.toFixed(1)}%</strong><br>` +
          `12m avg unemp. rate: ${d.ur != null ? d.ur.toFixed(1) + "%" : "—"}`;
        const rc = wrap.getBoundingClientRect();
        let left = e.clientX - rc.left + 12, top = e.clientY - rc.top - 16;
        if (left + 265 > rc.width) left = Math.max(6, left - 275);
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
        if (st.major !== "all" && d.major !== st.major) {
          st.major = "all";
          document.getElementById("major-sel").value = "all";
        }
        renderAll();
      });
      svg.appendChild(c);

      if (isSel || isHov || (active && (st.lvl === "2" || autoLbl.has(d.code)))) {
        const txt = d.name.length > 28 ? d.name.slice(0, 26) + "…" : d.name;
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
            "font-family": "Jost, sans-serif", "font-size": "11",
            "font-weight": (isSel || isHov) ? "600" : "400",
            fill: "#16191d", "pointer-events": "none"
          }, txt));
        }
      }
    });
  }

  function renderBand(items) {
    const majName = DATA.majors.find(m => m.code === st.major)?.name || "All occupations";
    const lvlName = st.lvl === "2" ? "Major groups" : (st.lvl === "3" ? "Minor groups" : "Detailed");
    const q = st.search.trim().toLowerCase();

    const filtered = items
      .filter(d => d.emp != null && d.empChgPct != null && d.ai_exp != null)
      .filter(d => st.major === "all" || d.major === st.major)
      .filter(d => !q || d.name.toLowerCase().includes(q) || d.soc.includes(q));

    filtered.sort((a, b) => {
      if (st.sort === "ai_desc") return b.ai_exp - a.ai_exp;
      if (st.sort === "pct_asc") return a.empChgPct - b.empChgPct;
      if (st.sort === "k_asc") return a.empChgK - b.empChgK;
      if (st.sort === "k_desc") return b.empChgK - a.empChgK;
      if (st.sort === "emp_desc") return b.emp - a.emp;
      if (st.sort === "ur_desc") return (b.ur ?? -1) - (a.ur ?? -1);
      return a.name.localeCompare(b.name);
    });

    const showK = st.sort === "k_asc" || st.sort === "k_desc";
    const showUr = st.sort === "ur_desc";
    const sel = items.find(x => x.code === st.selectedCode);
    document.getElementById("band-title").textContent = `${majName} (${filtered.length} ${lvlName})`;
    const bandSub = document.getElementById("band-sub");
    if (sel && st.lvl !== "2") {
      const parentChain = sel.minor_name ? `${sel.major_name} / ${sel.minor_name}` : sel.major_name;
      const inGroup = st.major === sel.major;
      bandSub.innerHTML =
        `Selected: <strong>${sel.name}</strong> (in ${parentChain}) — ` +
        `<button type="button" class="peer-jump" id="band-peer-btn">${inGroup ? "Show all occupations" : `Filter to ${sel.major_name} peers`}</button>`;
      const pbtn = document.getElementById("band-peer-btn");
      if (pbtn) {
        pbtn.addEventListener("click", () => {
          st.major = inGroup ? "all" : sel.major;
          document.getElementById("major-sel").value = st.major;
          renderAll();
        });
      }
    } else {
      bandSub.textContent = showUr
        ? `Showing ${winLabel(st.win)} job change (%) and 12m avg unemployment rate — hover to locate, click to inspect below`
        : `Showing ${winLabel(st.win)} job change (${showK ? "k" : "%"}) and AEI observed exposure (%) — hover to locate, click to inspect below`;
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
      const v2 = showUr ? (d.ur != null ? `UR ${d.ur.toFixed(1)}%` : "—") : `AEI ${d.ai_exp.toFixed(1)}%`;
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
    const pad = isExport ? { top: 18, right: 125, bottom: 34, left: 66 } : { top: 14, right: 86, bottom: 26, left: 54 };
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
    if (!vals.length) return svg;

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

      const lines = [`<strong>${fmtDateShort(dates[idx])} (12m avg)</strong>`];
      seriesList.forEach((s, si) => {
        const v = (s.values || [])[idx];
        if (v != null && !Number.isNaN(v)) {
          hoverDots[si].setAttribute("cx", px);
          hoverDots[si].setAttribute("cy", sy(v));
          hoverDots[si].setAttribute("visibility", s.dim ? "hidden" : "visible");
          if (!s.dim) {
            lines.push(`<div style="color:${s.color};font-weight:500">${s.name}: ${opts.tipFmt(v)}</div>`);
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

  function syncFigureMeta(prefix, rangeKey, allLabel) {
    const group = document.getElementById(`${prefix}-range-group`);
    if (group) {
      group.querySelectorAll("button[data-range]").forEach(b => b.classList.toggle("on", b.dataset.range === rangeKey));
    }
    const note = document.getElementById(`${prefix}-filter-note`);
    const resetBtn = document.getElementById(`${prefix}-reset-btn`);
    const isCustom = rangeKey !== "48";
    if (note) {
      note.textContent = isCustom ? (rangeKey === "24" ? "2Y" : allLabel) : "";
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

    document.getElementById("ins-name").textContent = d.name;
    const insMeta = document.getElementById("ins-meta");
    const parentText = d.minor_name
      ? `Major group: ${d.major_name} | Minor group: ${d.minor_name}`
      : (st.lvl === "2" ? "SOC Major group" : `Major group: ${d.major_name}`);
    const inGroup = st.major === d.major;
    insMeta.innerHTML =
      `<span>${parentText} | SOC ${d.soc} | Through ${fmtDateShort(END_DATE)}</span>` +
      (st.lvl !== "2"
        ? `<button type="button" class="peer-jump" id="ins-peer-btn">${inGroup ? "Show all occupations" : `Highlight ${d.major_name} peers`}</button>`
        : "");
    const insPeerBtn = document.getElementById("ins-peer-btn");
    if (insPeerBtn) {
      insPeerBtn.addEventListener("click", () => {
        st.major = inGroup ? "all" : d.major;
        document.getElementById("major-sel").value = st.major;
        renderAll();
      });
    }
    document.getElementById("ins-kpis").innerHTML =
      `<div class="ins-kpi"><span>12m avg jobs</span><strong>${fmtJobs(d.emp)}</strong></div>` +
      `<div class="ins-kpi"><span>${winLabel(st.win)} chg</span><strong class="${d.empChgK < 0 ? "neg" : "pos"}">${fmtJobsChg(d.empChgK)} (${fmtPct(d.empChgPct)})</strong></div>` +
      `<div class="ins-kpi"><span>AEI exposure</span><strong>${d.ai_exp.toFixed(1)}%</strong></div>` +
      `<div class="ins-kpi"><span>12m unemp. rate</span><strong>${d.ur != null ? d.ur.toFixed(1) + "%" : "—"}</strong></div>`;

    const empFull = DATA.ts.emp12[d.code] || [];
    const totFull = DATA.ts.emp12["0000"] || [];

    // 1. Total employment (12-month average level)
    const jobsStart = rangeStartIdx(st.jobsRange, 0);
    const jobsDates = DATA.dates.slice(jobsStart, END_IDX + 1);
    document.getElementById("jobs-sub").textContent = `Trailing 12-month average employment (thousands), ${fmtDateShort(jobsDates[0])}–${fmtDateShort(jobsDates[jobsDates.length - 1])}.`;
    syncFigureMeta("jobs", st.jobsRange, "Since Dec 2020");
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
    document.getElementById("jobspct-sub").textContent = `Trailing 12-month average vs. prior 12 months (%), ${fmtDateShort(jobspctDates[0])}–${fmtDateShort(jobspctDates[jobspctDates.length - 1])}.`;
    syncFigureMeta("jobspct", st.jobspctRange, "Since Dec 2021");
    renderInteractiveLegend("jobspct-legend", [
      { id: "occ", label: "Selected occupation", color: "#0f5c66", dashed: false },
      { id: "tot", label: "All employed", color: "#8b95a0", dashed: true }
    ], "jobspctFocus");
    const isDim = id => st.jobspctFocus !== null && st.jobspctFocus !== id;
    drawLineChart("ts-jobspct-svg", "jobspct-tip", jobspctDates, [
      { id: "tot", name: "All employed",        values: toYoy(totFull, jobspctStart, jobspctDates.length), color: "#8b95a0", width: 1.5, dash: "4,3", dim: isDim("tot"), endLabel: v => "All " + fmtPct(v) },
      { id: "occ", name: "Selected occupation", values: toYoy(empFull, jobspctStart, jobspctDates.length), color: "#0f5c66", width: 2.5, dim: isDim("occ"), endLabel: v => fmtPct(v) }
    ], {
      includeZero: true,
      baseline: 0,
      yFmt: v => { const r = Math.round(v); return (r > 0 ? "+" : "") + (r === 0 ? "0" : r) + "%"; },
      tipFmt: v => fmtPct(v)
    });
  }

  function downloadSelectedCsv(rangeKey, minIdx, suffix) {
    const d = currentSelected;
    if (!d) return;
    const startIdx = rangeStartIdx(rangeKey, minIdx);
    const empA = DATA.ts.emp12[d.code] || [];
    const totA = DATA.ts.emp12["0000"] || [];
    const urA  = DATA.ts.ur12[d.code] || [];
    const yoy = (arr, i) => (i >= 12 && arr[i] != null && arr[i - 12] > 0) ? (100 * (arr[i] / arr[i - 12] - 1)).toFixed(2) : "";

    const rows = [["month_ending", "soc_code", "occupation", "emp_12m_avg_k", "emp_12m_yoy_pct", "all_employed_12m_yoy_pct", "unemp_rate_12m_pct", "aei_observed_exposure_pct"]];
    for (let i = startIdx; i <= END_IDX; i++) {
      rows.push([
        DATA.dates[i] + "-01",
        d.soc,
        `"${d.name.replace(/"/g, '""')}"`,
        empA[i] ?? "",
        yoy(empA, i),
        yoy(totA, i),
        urA[i] ?? "",
        d.ai_exp
      ]);
    }
    const blob = new Blob([rows.map(r => r.join(",")).join("\n") + "\n"], { type: "text/csv;charset=utf-8" });
    const a = document.createElement("a");
    a.href = URL.createObjectURL(blob);
    a.download = `cps_occ_${suffix}_${d.soc.replace(/[^0-9A-Za-z]/g, "")}_${END_DATE}.csv`;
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

  const CAPTION_SCATTER = "IPUMS CPS Basic Monthly (trailing 12-month average) and Anthropic Economic Index observed exposure.";
  const CAPTION_TS = {
    jobs: "IPUMS CPS Basic Monthly, trailing 12-month average.",
    jobspct: "IPUMS CPS Basic Monthly, trailing 12-month average vs. prior 12 months."
  };

  // Every occupation plotted at the current level and window; "highlighted" marks the selected major group.
  function downloadScatterCsv() {
    const valid = getLevelComputed().filter(d => d.emp != null && d.empChgPct != null && d.ai_exp != null);
    const q = v => `"${String(v || "").replace(/"/g, '""')}"`;
    const rows = [["soc_code", "occupation", "major_group", "level", "window", "end_month", "emp_12m_avg_k", "emp_change_k", "emp_change_pct", "unemp_rate_12m_pct", "aei_observed_exposure_pct", "highlighted"]];
    valid.forEach(d => {
      rows.push([
        d.soc, q(d.name), q(d.major_name), st.lvl, q(winLabel(st.win)), END_DATE + "-01",
        d.emp.toFixed(2), d.empChgK != null ? d.empChgK.toFixed(2) : "", d.empChgPct.toFixed(2),
        d.ur != null ? d.ur.toFixed(2) : "", d.ai_exp.toFixed(2),
        st.major === "all" || d.major === st.major ? 1 : 0
      ]);
    });
    const blob = new Blob([rows.map(r => r.join(",")).join("\n") + "\n"], { type: "text/csv;charset=utf-8" });
    const a = document.createElement("a");
    a.href = URL.createObjectURL(blob);
    a.download = `cps_occ_scatter_${st.lvl}_${st.win}_${END_DATE}.csv`;
    a.click();
    setTimeout(() => URL.revokeObjectURL(a.href), 1500);
  }

  function buildInspectorVideoSpec(svgId, title, subtitleText, ySpec, captionText, filenameId) {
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
    const spec = { id: filenameId, type: "line", title, subtitle: subtitleText, caption: captionText, series, data, y: Object.assign({}, ySpec) };
    if (rec.opts && rec.opts.baseline != null) spec.ref_lines = [{ value: rec.opts.baseline, solid: true }];
    return spec;
  }

  // Same Copy | PNG | Video bar as every other site chart; the drawer keeps dates and CSV.
  function wireInspectorExport(prefix, svgId, ySpec, cfg) {
    const fileId = () => `cps_occ_${cfg.filePrefix}_${currentSelected.soc.replace(/[^0-9A-Za-z]/g, "")}_${END_DATE}`;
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
          caption: CAPTION_TS[prefix],
          legend: inspectorLegendItems(svgId),
          buildSvg: () => buildExportLineSvg(svgId),
          scaleToPlotWidth: true,
          filename: fileId() + ".png"
        };
        return mode === "copy" ? MacroDeskPng.copyPng(opts) : MacroDeskPng.exportPng(opts);
      },
      onVideo: ({ title, triggerBtn, onTitleChange }) => {
        if (!currentSelected || !window.MacroDeskVideo) return;
        const spec = buildInspectorVideoSpec(svgId, title, document.getElementById(`${prefix}-sub`).textContent, ySpec, CAPTION_TS[prefix], fileId());
        if (spec && MacroDeskVideo.isEligible(spec)) MacroDeskVideo.openVideoDialog(spec, { title, triggerBtn, onTitleChange });
      }
    });
  }

  // Classic academic booktabs (house Style 1A): numbered specification columns, coefficient with SE beneath, stars,
  // Panel A minor groups / Panel B detailed occupations, Yes/— control rows. Column order follows build_data.R's ladder.
  function renderRegressionTable() {
    const table = document.getElementById("reg-table");
    const A = DATA.regressions && DATA.regressions.minor;
    if (!table || !A || !A.length) return;
    const B = (DATA.regressions.detailed || []).length === A.length ? DATA.regressions.detailed : null;
    const k = A.length;
    const prefIdx = A.findIndex(r => r.preferred);
    const stars = p => p < 0.01 ? "***" : p < 0.05 ? "**" : p < 0.10 ? "*" : "";
    const neg = v => (v < 0 ? "−" : "") + Math.abs(v).toFixed(2);
    const cls = (i, extra) => `class="num${i === prefIdx ? " pref-col" : ""}${extra ? " " + extra : ""}"`;
    const cells = fn => A.map((_, i) => `<td ${cls(i)}>${fn(i)}</td>`).join("");
    const heads = ["Baseline", "Major-group FE", "+ Prior trend", "Placebo"];
    // Non-breaking space inside each month, so a narrow screen breaks the window only after the dash.
    const nb = t => t.replace(" ", " ");
    const window12 = `${nb(fmtDateShort(DATA.dates[END_IDX - 12]))}–<wbr>${nb(fmtDateShort(END_DATE))}`;

    function panel(name, rows, n) {
      return `<tr class="panel-row"><th scope="rowgroup" colspan="${k + 1}">${name}</th></tr>` +
        `<tr><th scope="row">AI exposure (per 10 points)</th>${rows.map((r, i) => `<td ${cls(i, "coef")}>${neg(r.b)}<sup>${stars(r.p)}</sup></td>`).join("")}</tr>` +
        `<tr class="se-row"><th scope="row"></th>${rows.map((r, i) => `<td ${cls(i)}>(${r.se.toFixed(2)})</td>`).join("")}</tr>` +
        `<tr><th scope="row">Observations</th>${rows.map((r, i) => `<td ${cls(i)}>${r.n}</td>`).join("")}</tr>` +
        `<tr class="${n ? "" : "panel-end"}"><th scope="row">R<sup>2</sup></th>${rows.map((r, i) => `<td ${cls(i)}>${r.r2.toFixed(2)}</td>`).join("")}</tr>`;
    }

    table.innerHTML =
      `<thead><tr><th scope="col"></th>${A.map((_, i) => `<th scope="col" ${cls(i)}>(${i + 1})</th>`).join("")}</tr>` +
      `<tr class="spec-row"><th scope="col"></th>${A.map((r, i) => `<th scope="col" ${cls(i)}>${heads[i] || ""}</th>`).join("")}</tr></thead>` +
      `<tbody>` +
      panel("Panel A. SOC minor groups", A, Boolean(B)) +
      (B ? panel("Panel B. Detailed occupations", B, false) : "") +
      `<tr class="rule-above"><th scope="row">Major-group fixed effects</th>${cells(i => i >= 1 ? "Yes" : "—")}</tr>` +
      `<tr><th scope="row">Prior-trend control</th>${cells(i => /prior trend/i.test(A[i].label) ? "Yes" : "—")}</tr>` +
      `<tr><th scope="row">Growth window</th>${cells(i => A[i].placebo ? `${nb("Dec 2020")}–<wbr>${nb("Nov 2022")}` : window12)}</tr>` +
      `</tbody>`;

    const noteEl = document.getElementById("reg-note");
    if (noteEl) {
      noteEl.textContent =
        "Coefficients give the percentage-point change in employment growth for a 10-point increase in AEI observed exposure. " +
        "Columns (1)–(3) are weighted by base-period employment; column (3) adds each occupation’s annualized log growth from December 2020 to January 2025. " +
        "Column (4) is a pre-ChatGPT placebo: annualized log growth from December 2020 to November 2022, weighted by December 2020 employment. " +
        "HC1 robust standard errors in parentheses. * p < 0.10, ** p < 0.05, *** p < 0.01. Shaded column is the preferred specification. " +
        "Source: IPUMS CPS Basic Monthly and Anthropic Economic Index. Mike Konczal.";
    }
  }

  function renderAll() {
    document.querySelectorAll("#level-seg button").forEach(b => b.setAttribute("aria-pressed", b.dataset.lvl === st.lvl ? "true" : "false"));
    const items = getLevelComputed();
    const valid = items.filter(d => d.emp != null && d.empChgPct != null && d.ai_exp != null);
    const active = valid.filter(d => st.major === "all" || d.major === st.major);
    if (active.length && !active.some(d => d.code === st.selectedCode)) {
      st.selectedCode = active[0].code;
    }
    renderScatter(items);
    renderBand(items);
    renderInspector(items);
  }

  function init() {
    document.getElementById("viz-sub").textContent =
      `Trailing 12-month CPS employment change through ${DATA.meta.latest_label} versus Anthropic Economic Index observed AI exposure (occupations > ${DATA.meta.min_detail_emp_k}k).`;
    updateLevelCounts();

    const majSel = document.getElementById("major-sel");
    DATA.majors.forEach(m => {
      const o = document.createElement("option");
      o.value = m.code;
      o.textContent = m.name;
      majSel.appendChild(o);
    });
    majSel.value = st.major;
    majSel.addEventListener("change", () => { st.major = majSel.value; renderAll(); });

    document.getElementById("win-sel").addEventListener("change", e => {
      st.win = e.target.value;
      updateLevelCounts();
      renderAll();
    });
    document.getElementById("band-sort").addEventListener("change", e => { st.sort = e.target.value; renderAll(); });
    document.getElementById("band-search").addEventListener("input", e => { st.search = e.target.value; renderAll(); });

    document.querySelectorAll("#level-seg button").forEach(b => {
      b.addEventListener("click", () => { st.lvl = b.dataset.lvl; renderAll(); });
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

    document.getElementById("dl-jobs-csv").addEventListener("click", () => downloadSelectedCsv(st.jobsRange, 0, "jobs"));
    document.getElementById("dl-jobspct-csv").addEventListener("click", () => downloadSelectedCsv(st.jobspctRange, 12, "jobs_yoy"));

    document.getElementById("dl-scatter-csv").addEventListener("click", downloadScatterCsv);

    MacroDeskPng.attachExportBar({
      toolsEl: document.getElementById("scatter-footer-tools"),
      insertBefore: document.getElementById("dl-scatter-csv"),
      pngBtnId: "dl-scatter-png",
      statusEl: document.getElementById("scatter-status"),
      getDefaultTitle: () => {
        const lvlName = st.lvl === "2" ? "Major Groups" : (st.lvl === "3" ? "Minor Groups" : "Detailed Occupations");
        const majName = st.major === "all" ? "" : (" — " + (DATA.majors.find(m => m.code === st.major)?.name || ""));
        return `AI Exposure and ${lvlName} Employment${majName}`;
      },
      getContextKey: () => [st.lvl, st.major, st.win].join("|"),
      onExport: ({ title, mode }) => {
        const svg = document.getElementById("scatter-svg");
        if (!svg) return Promise.resolve();
        const opts = {
          title,
          subtitle: document.getElementById("viz-sub").textContent + ` (${winLabel(st.win)}).`,
          caption: CAPTION_SCATTER,
          legend: [
            { label: "Occupations", color: "#0f5c66", mark: "dot" },
            { label: "Selected occupation", color: "#d55e00", mark: "dot" }
          ],
          svg,
          scaleToPlotWidth: true,
          filename: `cps_occ_scatter_${st.lvl}_${st.win}_${END_DATE}.png`
        };
        return mode === "copy" ? MacroDeskPng.copyPng(opts) : MacroDeskPng.exportPng(opts);
      }
    });

    wireInspectorExport("jobs", "ts-jobs-svg", { suffix: "k", decimals: 0, tick_decimals: 0 }, { titleSuffix: "Total Employment (12-Month Average)", filePrefix: "jobs" });
    wireInspectorExport("jobspct", "ts-jobspct-svg", { suffix: "%", decimals: 1, tick_decimals: 0, signed: true, zero: true }, { titleSuffix: "12-Month Job Growth", filePrefix: "jobs_yoy" });

    renderRegressionTable();
    renderAll();
  }

  init();
})();
