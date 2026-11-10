// Block scanner for the story source. Mirrors editor/story.py (same directive grammar, fences and own-line rule) but returns
// character offsets so the editor can decorate, move and remove blocks as ordinary text transactions.
export const DIRECTIVE = /^\{\{chart\s+([a-z0-9][a-z0-9_-]*)\/([A-Za-z0-9][A-Za-z0-9_.-]*)(?:\s+window=([A-Za-z0-9_-]+))?(\s+show-title)?\s*\}\}\s*$/;
const FENCE = /^ {0,3}(`{3,}|~{3,})/;

export function directiveText(collection, id, window, showTitle = false) {
  return "{{chart " + collection + "/" + id + (window ? " window=" + window : "") + (showTitle ? " show-title" : "") + "}}";
}

// -> [{kind:"chart"|"prose", from, to, collection?, id?, window?}]  `to` is the end of the block's last line (no newline).
export function scanBlocks(text) {
  const lines = text.split("\n"), starts = []; let pos = 0;
  for (const l of lines) { starts.push(pos); pos += l.length + 1; }
  const blocks = []; let cur = null, fence = null;
  const close = () => { if (cur) { blocks.push(cur); cur = null; } };
  lines.forEach((raw, i) => {
    const from = starts[i], to = from + raw.length;
    if (fence) {
      const m = raw.trim();
      if (m.length >= fence.len && m === fence.ch.repeat(m.length)) fence = null;
      cur.to = to; return;
    }
    const f = FENCE.exec(raw);
    if (f) { if (!cur) cur = { kind: "prose", from, to }; cur.to = to; fence = { ch: f[1][0], len: f[1].length }; return; }
    if (!raw.trim()) { close(); return; }
    const indented = raw.startsWith("    ") || raw.startsWith("\t");
    if (!indented && raw.trimStart().startsWith("{{chart")) {
      const d = DIRECTIVE.exec(raw), prevBlank = i === 0 || !lines[i - 1].trim(), nextBlank = i === lines.length - 1 || !lines[i + 1].trim();
      if (d && prevBlank && nextBlank) { close(); blocks.push({ kind: "chart", from, to, collection: d[1], id: d[2], window: d[3] || null, showTitle: Boolean(d[4]) }); return; }
    }
    if (!cur) cur = { kind: "prose", from, to };
    cur.to = to;
  });
  close();
  return blocks;
}

// Edit builders. Each returns a CodeMirror changes spec (plus optional selection) so it is ONE undoable transaction.
export function insertChart(doc, pos, collection, id) {
  const text = doc.toString(), before = text.slice(0, pos), after = text.slice(pos);
  const pre = before === "" || before.endsWith("\n\n") ? "" : before.endsWith("\n") ? "\n" : "\n\n";
  const dir = directiveText(collection, id);
  const suf = after === "" ? "\n\n" : after.startsWith("\n\n") ? "" : after.startsWith("\n") ? "\n" : "\n\n";
  const ins = pre + dir + suf;
  // caret lands on the line below the chart: after the blank line that follows the directive (or on the existing blank/next text)
  const caret = pos + pre.length + dir.length + (suf === "" ? 2 : suf.length);
  return { changes: { from: pos, insert: ins }, selection: { anchor: Math.min(caret, text.length + ins.length) } };
}

export function removeBlock(text, blocks, idx) {
  const b = blocks[idx], next = blocks[idx + 1], prev = blocks[idx - 1];
  if (next) return { from: b.from, to: next.from };
  if (prev) return { from: prev.to, to: b.to };
  return { from: 0, to: text.length };
}

export function moveBlock(text, blocks, idx, dir) {
  const j = idx + dir; if (j < 0 || j >= blocks.length) return null;
  const a = blocks[Math.min(idx, j)], b = blocks[Math.max(idx, j)];
  const sep = text.slice(a.to, b.from), A = text.slice(a.from, a.to), B = text.slice(b.from, b.to);
  return { from: a.from, to: b.to, insert: B + sep + A, caretAt: dir < 0 ? a.from : a.from + B.length + sep.length };
}
