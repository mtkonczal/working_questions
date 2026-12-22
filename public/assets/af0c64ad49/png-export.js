/* Shared canonical PNG export for Working Macro (briefings, questions, releases, and Data Visualization Lab).
 * Produces a 3x retina 800px-logical (2400px-wide, ~3:2 target) PNG tuned for Substack, email, and social:
 * optional Deep Teal accent rule, Newsreader display title, Jost subtitle/legend/caption, 1px footer rule,
 * left-aligned source caption (stripping trailing Mike Konczal attribution),
 * and right-aligned "Mike Konczal | workingmacro.org" mark (Charcoal Newsreader, #b2c2c4 hairline, Deep Teal Jost).
 * Zero external network calls. */
(function (global) {
  "use strict";

  var fontCssCache = {};

  function tok(name, fallback) {
    if (!global.document || !global.getComputedStyle) return fallback;
    var v = global.getComputedStyle(global.document.documentElement).getPropertyValue(name).trim();
    return v || fallback;
  }

  function stripAttribution(caption) {
    return String(caption || "")
      .replace(/(?:^|\s+)(?:Calculations by\s+)?Mike Konczal\.?\s*$/i, "")
      .replace(/\s*[·|]\s*$/, "")
      .trim();
  }

  function embeddedFontCss(fontFamily) {
    var primary = String(fontFamily || tok("--chart-font", "'Jost', Arial, sans-serif")).split(",")[0].replace(/["']/g, "").trim();
    var display = String(tok("--display", "'Newsreader', Georgia, serif")).split(",")[0].replace(/["']/g, "").trim();
    var key = primary + "|" + display;
    if (fontCssCache[key]) return fontCssCache[key];

    var wanted = {};
    if (primary) wanted[primary] = true;
    if (display) wanted[display] = true;

    var jobs = [];
    if (global.document && global.document.styleSheets) {
      Array.prototype.forEach.call(global.document.styleSheets, function (sheet) {
        var rules;
        try { rules = sheet.cssRules; } catch (e) { return; }
        Array.prototype.forEach.call(rules || [], function (r) {
          if (r.type !== 5) return;
          var fam = r.style.getPropertyValue("font-family").replace(/["']/g, "").trim();
          if (!wanted[fam]) return;
          var m = /url\(["']?([^"')]+)["']?\)/.exec(r.style.getPropertyValue("src"));
          if (!m) return;
          var url = new URL(m[1], sheet.href || global.document.baseURI).href;
          var weight = r.style.getPropertyValue("font-weight") || "400";
          jobs.push(
            fetch(url).then(function (res) { return res.blob(); }).then(function (blob) {
              return new Promise(function (ok) {
                var fr = new FileReader();
                fr.onload = function () {
                  ok("@font-face{font-family:'" + fam + "';font-weight:" + weight + ";src:url(" + fr.result + ")}");
                };
                fr.readAsDataURL(blob);
              });
            }).catch(function () { return ""; })
          );
        });
      });
    }
    fontCssCache[key] = Promise.all(jobs).then(function (parts) { return parts.join(""); });
    return fontCssCache[key];
  }

  function inlineSvgStyles(liveSvg, cloneSvg, fallbackFont) {
    if (!liveSvg || !liveSvg.isConnected || !global.getComputedStyle) return;
    var sel = "text, line, path, rect, circle, polyline, polygon";
    var srcNodes = liveSvg.querySelectorAll(sel);
    var dstNodes = cloneSvg.querySelectorAll(sel);
    if (srcNodes.length !== dstNodes.length) return;
    var props = ["fill", "fill-opacity", "stroke", "stroke-width", "stroke-dasharray", "stroke-opacity", "opacity", "font-size", "font-weight", "paint-order", "text-anchor"];
    for (var i = 0; i < srcNodes.length; i++) {
      var src = srcNodes[i], dst = dstNodes[i];
      var st = global.getComputedStyle(src);
      for (var j = 0; j < props.length; j++) {
        var val = st.getPropertyValue(props[j]);
        if (val) dst.style.setProperty(props[j], val);
      }
      if (src.tagName && src.tagName.toLowerCase() === "text") {
        var ff = st.getPropertyValue("font-family");
        dst.style.fontFamily = ff || fallbackFont;
      }
    }
  }

  function wrapLines(ctx, text, maxWidth) {
    var words = String(text || "").split(/\s+/).filter(Boolean);
    var lines = [], cur = "";
    words.forEach(function (wd) {
      var t = cur ? cur + " " + wd : wd;
      if (ctx.measureText(t).width > maxWidth && cur) {
        lines.push(cur);
        cur = wd;
      } else {
        cur = t;
      }
    });
    if (cur) lines.push(cur);
    return lines;
  }

  function parseSvgDims(svgNode, fallbackW, fallbackH) {
    var w = +svgNode.getAttribute("width") || 0;
    var h = +svgNode.getAttribute("height") || 0;
    var vb = (svgNode.getAttribute("viewBox") || "").trim().split(/[\s,]+/).map(Number);
    if (vb.length === 4 && vb[2] > 0 && vb[3] > 0) {
      if (!w) w = vb[2];
      if (!h) h = vb[3];
    }
    if ((!w || !h) && svgNode.getBoundingClientRect) {
      var rc = svgNode.getBoundingClientRect();
      if (!w && rc.width > 0) w = rc.width;
      if (!h && rc.height > 0) h = rc.height;
    }
    return { width: w || fallbackW || 900, height: h || fallbackH || 420 };
  }

  function el(tag, attrs, children) {
    var e = global.document.createElement(tag);
    Object.keys(attrs || {}).forEach(function (k) {
      if (k === "text") e.textContent = attrs[k];
      else if (k === "class") e.className = attrs[k];
      else e.setAttribute(k, attrs[k]);
    });
    (children || []).forEach(function (c) { e.appendChild(c); });
    return e;
  }

  function openTitleDialog(opts) {
    opts = opts || {};
    var doc = global.document;
    var saved = null;
    if (opts.specId) {
      var overrides = doc.getElementById("png-titles");
      if (overrides) {
        try { saved = JSON.parse(overrides.textContent)[opts.specId]; } catch (e) {}
      }
    }
    var defaultTitle = saved || opts.defaultTitle || "";
    var input = el("input", { type: "text" });
    input.value = defaultTitle;
    var cancel = el("button", { type: "button", text: "Cancel" });
    var submit = el("button", { type: "submit", text: "Download PNG" });
    var form = el("form", {}, [
      el("label", { text: "PNG title" }, [input]),
      el("div", { class: "title-actions" }, [cancel, submit])
    ]);
    var dialog = el("dialog", { class: "title-dialog", "aria-label": "Download PNG" }, [form]);
    doc.body.append(dialog);

    if (doc.documentElement.classList.contains("embedded") && opts.triggerBtn && opts.triggerBtn.getBoundingClientRect) {
      var rect = opts.triggerBtn.getBoundingClientRect();
      var viewH = Math.max(global.innerHeight || doc.documentElement.clientHeight || 0, 300);
      var topPx = Math.max(24, Math.min(viewH - 220, Math.round(rect.top - 140)));
      dialog.style.margin = "0 auto";
      dialog.style.top = topPx + "px";
      dialog.style.bottom = "auto";
    }

    dialog.showModal();
    input.focus();
    input.select();
    if (doc.documentElement.classList.contains("embedded") && dialog.scrollIntoView) {
      try { dialog.scrollIntoView({ block: "nearest" }); } catch (e) {}
    }

    cancel.onclick = function () { dialog.close(); };
    dialog.onclose = function () {
      dialog.remove();
      if (opts.triggerBtn && opts.triggerBtn.focus) opts.triggerBtn.focus();
    };
    form.onsubmit = function (event) {
      event.preventDefault();
      var chosen = input.value.trim();
      dialog.close();
      if (typeof opts.onDownload === "function") opts.onDownload(chosen);
    };
  }

  function choosePngTitle(button, spec, download) {
    button._wqPngHandler = { spec: spec, run: download };
    button.addEventListener("click", function () {
      openTitleDialog({
        specId: spec.id,
        defaultTitle: spec.title || spec.png_title || "",
        triggerBtn: button,
        onDownload: function (title) {
          download(Object.assign({}, spec, { title: title }));
        }
      });
    });
  }

  function triggerDownload(blob, filename) {
    var doc = global.document;
    var a = doc.createElement("a");
    var url = URL.createObjectURL(blob);
    a.href = url;
    a.download = filename;
    doc.body.appendChild(a);
    a.click();
    a.remove();
    setTimeout(function () { URL.revokeObjectURL(url); }, 1000);
  }

  function exportPng(opts) {
    opts = opts || {};
    var doc = global.document;
    var container = opts.container || null;
    var article = container && container.closest ? container.closest(".briefing") : null;
    var FONT = tok("--chart-font", "'Jost', Arial, sans-serif");
    var NAVY = tok("--ink", "#16191d");
    var BG = article ? tok("--bg", "#ffffff") : tok("--bg", "#ffffff");
    var MUTED = tok("--muted", "#4e5c5e");
    var RULE = tok("--rule", "#d2dfe0");
    var ACCENT = tok("--accent", "#0f5c66");
    var PIPE = "#b2c2c4";
    var displayFont = tok("--display", "'Newsreader', Georgia, serif");

    var PAD = 20, TOP = 20, BOT = 16;
    var barW = 32, barH = 3, barGap = 6;
    var titleFont = "500 26px " + displayFont;
    var titleStep = 31;
    var subFont = "400 15px " + FONT;
    var subStep = 21;
    var legFont = "500 13.5px " + FONT;
    var legStep = 20;
    var capFont = "400 13px " + FONT;
    var capStep = 17;
    var brandName = "Mike Konczal";
    var brandSite = "workingmacro.org";
    var brandText = brandName + " | " + brandSite;
    var brandNameFont = "500 14px " + displayFont;
    var brandSiteFont = "500 13px " + FONT;
    var pipeGap = 8, pipeW = 1, pipeH = 12;

    var initialSvg = opts.svg || null;
    var initialDims = initialSvg ? parseSvgDims(initialSvg, 900, 420) : { width: 900, height: 420 };
    var w = opts.width || (opts.preserveWidth && !opts.buildSvg ? Math.max(800, initialDims.width + PAD * 2) : 800);
    var S = w <= 900 ? 3 : 2;
    var plotW = w - PAD * 2;

    var probe = doc.createElement("canvas").getContext("2d");
    probe.font = titleFont;
    var titleLines = wrapLines(probe, opts.title || "", plotW);
    probe.font = subFont;
    var subLines = wrapLines(probe, opts.subtitle || "", plotW);
    probe.font = brandNameFont;
    var brandNameW = probe.measureText(brandName).width;
    probe.font = brandSiteFont;
    if ("letterSpacing" in probe) probe.letterSpacing = "0.1px";
    var brandSiteW = probe.measureText(brandSite).width;
    if ("letterSpacing" in probe) probe.letterSpacing = "0px";
    var brandW = brandNameW + pipeGap + pipeW + pipeGap + brandSiteW + 20;
    var pngCaption = stripAttribution(opts.caption || "");
    probe.font = capFont;
    var capLines = wrapLines(probe, pngCaption, Math.max(220, plotW - brandW));

    var legendItems = (opts.legend || []).filter(function (q) {
      return q && q.label && !(q.opacity != null && q.opacity < 1);
    });
    probe.font = legFont;
    var legendRows = legendItems.length ? 1 : 0, lx = PAD;
    legendItems.forEach(function (q) {
      var ww = 20 + probe.measureText(q.label).width + 20;
      if (lx + ww > w - PAD && lx > PAD) { legendRows++; lx = PAD; }
      lx += ww;
    });

    var showBar = opts.accentBar !== false && titleLines.length > 0;
    var headH = TOP
      + (showBar ? barH + barGap : 0)
      + titleLines.length * titleStep
      + (subLines.length ? 3 + subLines.length * subStep : 0)
      + (legendRows ? 10 + legendRows * legStep : 2)
      + 8;
    var footH = 26 + Math.max(0, capLines.length - 1) * capStep + BOT;

    var svgNode = initialSvg;
    var svgW = initialDims.width;
    var svgH = initialDims.height;

    if (typeof opts.buildSvg === "function") {
      var targetH = opts.png_layout === "natural" ? null : Math.max(320, Math.round(533 - headH - footH));
      svgNode = opts.buildSvg(plotW, targetH);
      var builtDims = parseSvgDims(svgNode, plotW, targetH || 420);
      svgW = builtDims.width;
      svgH = builtDims.height;
    }

    var afterPlot = opts.afterPlot || null;
    var extraH = afterPlot && afterPlot.height ? afterPlot.height : 0;

    function finishCanvas(drawBodyFn, bodyW, bodyH, drawX) {
      var contentH = bodyH + extraH;
      var totalH = headH + contentH + footH;
      var c = doc.createElement("canvas");
      c.width = w * S;
      c.height = totalH * S;
      var g = c.getContext("2d");
      g.scale(S, S);
      g.fillStyle = BG;
      g.fillRect(0, 0, w, totalH);

      var y0 = TOP;
      if (showBar) {
        g.fillStyle = ACCENT;
        g.fillRect(PAD, y0, barW, barH);
        y0 += barH + barGap;
      }
      if (titleLines.length) {
        g.fillStyle = NAVY;
        g.font = titleFont;
        titleLines.forEach(function (ln) { y0 += titleStep; g.fillText(ln, PAD, y0 - 7); });
      }
      if (subLines.length) {
        y0 += 3;
        g.fillStyle = MUTED;
        g.font = subFont;
        subLines.forEach(function (ln) { y0 += subStep; g.fillText(ln, PAD, y0 - 5); });
      }
      if (legendItems.length) {
        var x = PAD;
        g.font = legFont;
        y0 += 10 + legStep;
        legendItems.forEach(function (s) {
          var ww = 20 + g.measureText(s.label).width + 20;
          if (x + ww > w - PAD && x > PAD) { x = PAD; y0 += legStep; }
          g.save();
          if (s.mark === "dot") {
            g.fillStyle = s.color;
            g.beginPath();
            g.arc(x + 6, y0 - 8, 4.5, 0, Math.PI * 2);
            g.fill();
          } else if (s.dash) {
            g.strokeStyle = s.color;
            g.lineWidth = 2.6;
            g.setLineDash([4, 3]);
            g.beginPath();
            g.moveTo(x, y0 - 8);
            g.lineTo(x + 14, y0 - 8);
            g.stroke();
          } else {
            g.fillStyle = s.color;
            if (s.mark === "bar") g.globalAlpha = 0.35;
            g.fillRect(x, y0 - 10, 14, 4);
          }
          g.restore();
          g.fillStyle = NAVY;
          g.fillText(s.label, x + 20, y0 - 4);
          x += ww;
        });
      }

      drawBodyFn(g, drawX, headH, bodyW, bodyH);

      if (afterPlot && typeof afterPlot.draw === "function") {
        g.save();
        afterPlot.draw(g, PAD, headH + bodyH, plotW);
        g.restore();
      }

      g.strokeStyle = RULE;
      g.lineWidth = 1;
      g.beginPath();
      g.moveTo(PAD, headH + contentH + 8);
      g.lineTo(w - PAD, headH + contentH + 8);
      g.stroke();

      var baseY = headH + contentH + 26;
      g.fillStyle = MUTED;
      g.font = capFont;
      capLines.forEach(function (ln, i) { g.fillText(ln, PAD, baseY + i * capStep); });

      g.save();
      g.textBaseline = "alphabetic";
      g.textAlign = "right";
      g.fillStyle = ACCENT;
      g.font = brandSiteFont;
      if ("letterSpacing" in g) g.letterSpacing = "0.1px";
      var drawnSiteW = g.measureText(brandSite).width;
      g.fillText(brandSite, w - PAD, baseY);
      if ("letterSpacing" in g) g.letterSpacing = "0px";

      var pipeX = Math.round((w - PAD) - drawnSiteW - pipeGap - pipeW);
      g.fillStyle = PIPE;
      g.fillRect(pipeX, baseY - 10, pipeW, pipeH);

      g.fillStyle = NAVY;
      g.font = brandNameFont;
      g.fillText(brandName, pipeX - pipeGap, baseY);
      g.restore();

      return new Promise(function (resolve, reject) {
        c.toBlob(function (blob) {
          if (!blob) { reject(new Error("Empty image")); return; }
          var filename = opts.filename || "chart.png";
          if (!opts.noDownload) triggerDownload(blob, filename);
          var info = { filename: filename, width: c.width, height: c.height, plotWidth: plotW, drawWidth: bodyW, drawX: drawX, title: opts.title || "", caption: pngCaption, brandText: brandText, blob: blob };
          global.MacroDeskPng._lastExport = info;
          if (typeof opts.onDone === "function") opts.onDone(info);
          resolve(info);
        }, "image/png");
      });
    }

    var fontsReady = (doc.fonts && doc.fonts.ready) ? doc.fonts.ready.catch(function () {}) : Promise.resolve();

    if (typeof opts.drawBody === "function") {
      var bodyH = opts.bodyHeight || 360;
      return fontsReady.then(function () {
        return finishCanvas(function (g, x, y, bw, bh) { opts.drawBody(g, x, y, bw, bh); }, plotW, bodyH, PAD);
      }).catch(function (err) {
        if (typeof opts.onError === "function") opts.onError(err);
        throw err;
      });
    }

    if (!svgNode) {
      var missingErr = new Error("No chart SVG or body renderer provided");
      if (typeof opts.onError === "function") opts.onError(missingErr);
      return Promise.reject(missingErr);
    }

    var scaleToPlot = opts.scaleToPlotWidth !== undefined ? Boolean(opts.scaleToPlotWidth) : !opts.preserveWidth;
    var drawW = (opts.buildSvg || scaleToPlot) ? plotW : Math.min(plotW, svgW);
    var drawH = svgW > 0 ? Math.round(svgH * (drawW / svgW)) : svgH;
    var drawX = Math.round((w - drawW) / 2);

    var clone = svgNode.cloneNode(true);
    if (opts.inlineStyles) inlineSvgStyles(svgNode, clone, FONT);
    if (article || opts.inlineStyles) clone.style.fontFamily = tok("--body", FONT);
    var stripSel = 'g[aria-label="tip"], .hover-layer, .hover-rule, .inspection-line' + (opts.stripSelectors ? ", " + opts.stripSelectors : "");
    clone.querySelectorAll(stripSel).forEach(function (n) { n.remove(); });
    if (typeof opts.prepareClone === "function") opts.prepareClone(clone, svgW, svgH);
    clone.setAttribute("xmlns", "http://www.w3.org/2000/svg");
    if (!clone.getAttribute("viewBox") && svgW > 0 && svgH > 0) {
      clone.setAttribute("viewBox", "0 0 " + svgW + " " + svgH);
    }
    if (drawW !== svgW || drawH !== svgH) {
      clone.setAttribute("width", drawW);
      clone.setAttribute("height", drawH);
    }

    return Promise.all([fontsReady, embeddedFontCss(FONT)]).then(function (res) {
      var css = res[1];
      if (css) {
        var st = doc.createElementNS("http://www.w3.org/2000/svg", "style");
        st.textContent = css;
        clone.insertBefore(st, clone.firstChild);
      }
      var svgStr = new XMLSerializer().serializeToString(clone);
      var img = new Image();
      return new Promise(function (resolve, reject) {
        img.onload = function () {
          finishCanvas(function (g, x, y, bw, bh) { g.drawImage(img, x, y, bw, bh); }, drawW, drawH, drawX)
            .then(resolve, reject);
        };
        img.onerror = function () { reject(new Error("SVG rasterization failed")); };
        img.src = "data:image/svg+xml;charset=utf-8," + encodeURIComponent(svgStr);
      });
    }).catch(function (err) {
      if (typeof opts.onError === "function") opts.onError(err);
      throw err;
    });
  }

  function copyPng(opts) {
    if (!global.navigator || !global.navigator.clipboard || typeof global.navigator.clipboard.write !== "function" || typeof global.ClipboardItem !== "function") {
      var err = new Error("Clipboard PNG copy is unavailable in this context");
      err.code = "CLIPBOARD_UNAVAILABLE";
      return Promise.reject(err);
    }
    var infoPromise = exportPng(Object.assign({}, opts, { noDownload: true }));
    var blobPromise = infoPromise.then(function (info) { return info.blob; });
    return global.navigator.clipboard.write([new global.ClipboardItem({ "image/png": blobPromise })])
      .then(function () { return infoPromise; });
  }

  var activeExportPopovers = [];
  var exportListenersBound = false;

  function closeAllExportPopovers(restoreFocus) {
    var closedAny = false;
    activeExportPopovers.slice().forEach(function (entry) {
      if (!entry.root.isConnected) return;
      if (entry.isOpen && entry.isOpen()) closedAny = true;
      entry.close(restoreFocus);
    });
    activeExportPopovers = activeExportPopovers.filter(function (entry) { return entry.root.isConnected; });
    return closedAny;
  }

  function ensureExportListeners() {
    if (exportListenersBound || !global.document) return;
    exportListenersBound = true;
    global.document.addEventListener("click", function (ev) {
      if (!ev.target || !ev.target.closest || !ev.target.closest(".fig-title-pop, .fig-act-group")) {
        closeAllExportPopovers(false);
      }
    });
    global.document.addEventListener("keydown", function (ev) {
      if (ev.key === "Escape" && closeAllExportPopovers(true)) {
        ev.preventDefault();
      }
    });
  }

  function attachExportBar(opts) {
    opts = opts || {};
    var doc = global.document;
    var toolsEl = opts.toolsEl;
    if (!doc || !toolsEl) return null;
    ensureExportListeners();

    var prevGroup = toolsEl.querySelector(".fig-act-group");
    if (prevGroup) prevGroup.remove();
    var prevPop = toolsEl.querySelector(".fig-title-pop");
    if (prevPop) prevPop.remove();

    var statusEl = opts.statusEl || null;
    if (!statusEl && opts.anchorEl && opts.anchorEl.parentNode) {
      var existingStatus = opts.anchorEl.nextElementSibling;
      if (existingStatus && existingStatus.classList.contains("fig-action-status")) {
        statusEl = existingStatus;
      } else {
        statusEl = el("p", { class: "fig-action-status", role: "status", "aria-live": "polite" });
        opts.anchorEl.insertAdjacentElement("afterend", statusEl);
      }
    }

    var statusTimer = null;
    function setStatus(msg, ms) {
      if (!statusEl) return;
      if (statusTimer) { clearTimeout(statusTimer); statusTimer = null; }
      statusEl.textContent = msg || "";
      if (msg && ms) {
        statusTimer = setTimeout(function () {
          if (statusEl) statusEl.textContent = "";
        }, ms);
      }
    }

    function readDefaultTitle() {
      return typeof opts.getDefaultTitle === "function" ? String(opts.getDefaultTitle() || "") : String(opts.defaultTitle || "");
    }
    var hasSubtitleField = typeof opts.getDefaultSubtitle === "function" || opts.defaultSubtitle !== undefined;
    function readDefaultSubtitle() {
      return typeof opts.getDefaultSubtitle === "function" ? String(opts.getDefaultSubtitle() || "") : String(opts.defaultSubtitle || "");
    }
    function readContextKey() {
      return typeof opts.getContextKey === "function" ? String(opts.getContextKey() || "") : "";
    }

    var lastContextKey = readContextKey();
    var defaultTitle = readDefaultTitle();
    var customTitle = defaultTitle;
    var defaultSubtitle = hasSubtitleField ? readDefaultSubtitle() : "";
    var customSubtitle = null;
    var armed = null;

    function syncContext() {
      var key = readContextKey();
      var nextDefault = readDefaultTitle();
      var nextSubDefault = hasSubtitleField ? readDefaultSubtitle() : "";
      if (key !== lastContextKey) {
        lastContextKey = key;
        defaultTitle = nextDefault;
        customTitle = nextDefault;
        defaultSubtitle = nextSubDefault;
        customSubtitle = null;
      } else {
        if (nextDefault && nextDefault !== defaultTitle) {
          if (!customTitle || customTitle === defaultTitle) customTitle = nextDefault;
          defaultTitle = nextDefault;
        }
        if (hasSubtitleField && nextSubDefault !== defaultSubtitle) {
          if (customSubtitle === null || customSubtitle.trim() === defaultSubtitle.trim()) customSubtitle = null;
          defaultSubtitle = nextSubDefault;
        }
      }
    }

    var copyAttrs = { type: "button", class: "fig-act-btn", "data-fig-action": "copy", "aria-expanded": "false", text: "Copy" };
    if (opts.copyBtnId) copyAttrs.id = opts.copyBtnId;
    var pngAttrs = { type: "button", class: "fig-act-btn", "data-fig-action": "png", "aria-expanded": "false", text: "PNG" };
    if (opts.pngBtnId) pngAttrs.id = opts.pngBtnId;
    if (opts.pngBtnName) pngAttrs.name = opts.pngBtnName;

    var copyBtn = el("button", copyAttrs);
    var pngBtn = el("button", pngAttrs);
    var videoBtn = null;
    if (typeof opts.onVideo === "function") {
      var videoAttrs = { type: "button", class: "fig-act-btn", "data-fig-action": "video", text: "Video" };
      if (opts.videoBtnId) videoAttrs.id = opts.videoBtnId;
      videoBtn = el("button", videoAttrs);
    }

    var actChildren = [copyBtn, pngBtn];
    if (videoBtn) actChildren.push(videoBtn);
    var actGroup = el("div", { class: "fig-act-group" }, actChildren);

    var titlePop = el("div", { class: "fig-title-pop", role: "dialog", "aria-label": hasSubtitleField ? "Confirm or edit chart title and subtitle" : "Confirm or edit chart title" });
    titlePop.hidden = true;
    var popPrompt = el("p", { class: "fig-pop-prompt" });
    var titleInputId = "fig-title-" + Math.random().toString(36).slice(2, 9);
    var titleLabel = el("label", { "for": titleInputId, text: "Chart title" });
    var titleReset = el("button", { type: "button", class: "fig-pop-reset", text: "Reset" });
    titleReset.hidden = true;
    var titleInput = el("input", { id: titleInputId, type: "text", class: "fig-pop-input" });
    titleInput.value = customTitle;
    var subReset = null;
    var subInput = null;
    var formKids = [
      popPrompt,
      el("div", { class: "fig-pop-head" }, [titleLabel, titleReset]),
      titleInput
    ];
    if (hasSubtitleField) {
      var subInputId = "fig-sub-" + Math.random().toString(36).slice(2, 9);
      var subLabel = el("label", { "for": subInputId, text: "Subtitle" });
      subReset = el("button", { type: "button", class: "fig-pop-reset", text: "Reset" });
      subReset.hidden = true;
      subInput = el("input", { id: subInputId, type: "text", class: "fig-pop-input" });
      subInput.value = defaultSubtitle;
      formKids.push(el("div", { class: "fig-pop-head fig-pop-sub-head" }, [subLabel, subReset]));
      formKids.push(subInput);
    }
    var popSubmit = el("button", { type: "submit", class: "fig-pop-submit" });
    formKids.push(el("div", { class: "fig-pop-actions" }, [
      el("span", { class: "fig-pop-hint", text: "Press Enter or click again" }),
      popSubmit
    ]));
    var popForm = el("form", {}, formKids);
    titlePop.appendChild(popForm);

    function syncTitleReset() {
      var cur = titleInput.value.trim() || defaultTitle;
      titleReset.hidden = cur === defaultTitle;
    }
    function syncSubReset() {
      if (!subInput || !subReset) return;
      subReset.hidden = subInput.value.trim() === defaultSubtitle.trim();
    }

    titleInput.addEventListener("input", function () {
      customTitle = titleInput.value;
      syncTitleReset();
    });
    titleReset.addEventListener("click", function () {
      syncContext();
      customTitle = defaultTitle;
      titleInput.value = defaultTitle;
      syncTitleReset();
      if (global.matchMedia && global.matchMedia("(pointer: fine)").matches) {
        titleInput.focus();
        titleInput.select();
      }
    });
    if (subInput && subReset) {
      subInput.addEventListener("input", function () {
        customSubtitle = subInput.value.trim() === defaultSubtitle.trim() ? null : subInput.value;
        syncSubReset();
      });
      subReset.addEventListener("click", function () {
        syncContext();
        customSubtitle = null;
        subInput.value = defaultSubtitle;
        syncSubReset();
        if (global.matchMedia && global.matchMedia("(pointer: fine)").matches) {
          subInput.focus();
          subInput.select();
        }
      });
    }

    function closePop(restoreFocus) {
      var prev = armed;
      armed = null;
      titlePop.hidden = true;
      copyBtn.setAttribute("aria-expanded", "false");
      pngBtn.setAttribute("aria-expanded", "false");
      if (restoreFocus && prev) {
        (prev === "copy" ? copyBtn : pngBtn).focus();
      }
    }

    var parentDialog = toolsEl.closest ? toolsEl.closest("dialog") : null;
    if (parentDialog) {
      parentDialog.addEventListener("cancel", function (ev) {
        if (!titlePop.hidden) {
          ev.preventDefault();
          closePop(true);
        }
      });
    }

    activeExportPopovers.push({
      root: toolsEl,
      isOpen: function () { return !titlePop.hidden; },
      close: closePop
    });

    function runExport(mode) {
      syncContext();
      var chosen = titleInput.value.trim() || defaultTitle;
      customTitle = chosen;
      var chosenSub = hasSubtitleField ? subInput.value.trim() : undefined;
      if (hasSubtitleField) {
        customSubtitle = chosenSub === defaultSubtitle.trim() ? null : chosenSub;
      }
      closePop(false);
      if (typeof opts.onExport !== "function") return;
      try {
        var payload = hasSubtitleField ? { title: chosen, subtitle: chosenSub, mode: mode } : { title: chosen, mode: mode };
        Promise.resolve(opts.onExport(payload)).then(function () {
          setStatus(mode === "copy" ? "Copied PNG to clipboard" : "Downloaded PNG", mode === "copy" ? 2500 : 2000);
        }).catch(function (err) {
          if (mode === "copy") {
            var needsHttps = (err && err.code === "CLIPBOARD_UNAVAILABLE") || (global.location && global.location.protocol === "file:");
            setStatus(needsHttps ? "Clipboard copy requires HTTPS; click PNG to download." : "Could not copy PNG; click PNG to download.", 4000);
          } else {
            setStatus("Could not export PNG", 3500);
          }
        });
      } catch (err) {
        setStatus(mode === "copy" ? "Could not copy PNG; click PNG to download." : "Could not export PNG", 4000);
      }
    }

    function arm(mode) {
      syncContext();
      if (armed === mode) {
        runExport(mode);
        return;
      }
      closeAllExportPopovers(false);
      armed = mode;
      var btn = mode === "copy" ? copyBtn : pngBtn;
      var what = hasSubtitleField ? "current text" : "current title";
      popPrompt.textContent = mode === "copy"
        ? "Click Copy again for " + what + ", or edit below:"
        : "Click PNG again for " + what + ", or edit below:";
      popSubmit.textContent = mode === "copy" ? "Copy PNG" : "Download PNG";
      titleInput.value = customTitle || defaultTitle;
      syncTitleReset();
      if (hasSubtitleField && subInput) {
        subInput.value = customSubtitle !== null ? customSubtitle : defaultSubtitle;
        syncSubReset();
      }
      titlePop.hidden = false;
      btn.setAttribute("aria-expanded", "true");
      if (global.matchMedia && global.matchMedia("(pointer: fine)").matches) {
        titleInput.focus();
        titleInput.select();
      }
    }

    copyBtn.addEventListener("click", function (ev) { ev.stopPropagation(); arm("copy"); });
    pngBtn.addEventListener("click", function (ev) { ev.stopPropagation(); arm("png"); });
    if (videoBtn) {
      videoBtn.addEventListener("click", function (ev) {
        ev.stopPropagation();
        syncContext();
        closeAllExportPopovers(false);
        var vidOpts = {
          title: (titleInput.value.trim() || customTitle || defaultTitle),
          triggerBtn: videoBtn,
          onTitleChange: function (t) {
            customTitle = t;
            titleInput.value = t;
            syncTitleReset();
          }
        };
        if (hasSubtitleField && subInput) {
          vidOpts.subtitle = customSubtitle !== null ? customSubtitle : defaultSubtitle;
          vidOpts.onSubtitleChange = function (s) {
            customSubtitle = s.trim() === defaultSubtitle.trim() ? null : s;
            subInput.value = s;
            syncSubReset();
          };
        }
        opts.onVideo(vidOpts);
      });
    }
    popForm.addEventListener("submit", function (ev) {
      ev.preventDefault();
      if (armed === "copy" || armed === "png") runExport(armed);
    });

    if (opts.insertBefore && opts.insertBefore.parentNode === toolsEl) {
      toolsEl.insertBefore(actGroup, opts.insertBefore);
    } else {
      toolsEl.insertBefore(actGroup, toolsEl.firstChild);
    }
    toolsEl.appendChild(titlePop);

    return {
      copyBtn: copyBtn,
      pngBtn: pngBtn,
      videoBtn: videoBtn,
      close: function () { closePop(false); },
      resetTitle: function () {
        lastContextKey = readContextKey();
        defaultTitle = readDefaultTitle();
        customTitle = defaultTitle;
        titleInput.value = defaultTitle;
        syncTitleReset();
      },
      setVideoVisible: function (visible) {
        if (videoBtn) videoBtn.hidden = !visible;
      },
      setStatus: setStatus
    };
  }

  global.MacroDeskPng = {
    exportPng: exportPng,
    copyPng: copyPng,
    openTitleDialog: openTitleDialog,
    choosePngTitle: choosePngTitle,
    attachExportBar: attachExportBar,
    stripAttribution: stripAttribution,
    embeddedFontCss: embeddedFontCss,
    _lastExport: null
  };
})(window);
