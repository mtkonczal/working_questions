"""Checks a release writeup against the new data, and decides when a release must stop and ask Mike. Used by scripts/release_stages.py.

Numbers. Every number in the prose that makes a claim (a percent, a dollar figure, a decimal, thousands with a comma) must be one of:
  latest   the newest value in a chart of its section (or in the summary the build records for it). A number confirmed that way in one section may be
           repeated in another, and a number with three or more digits may come from any chart; a short one like 1.2 matches too much by accident
  dated    an older value whose month, quarter or year the sentence names
  source   listed in content/releases/<page>/number-sources.yml, either as a calculation this script redoes from chart data, or as a note
Anything else blocks the text: STALE (last period's value, or a sentence about last period that nobody touched) or UNKNOWN (no chart has it).

Stops. headline_moves() flags a headline whose change is larger than 95% of its changes over the past ten years (fifteen if quarterly), leaving
out March 2020 to December 2021. text_stops() flags a changed heading and a new sentence that gives a cause. The judgment that a main claim is no longer
true belongs to the writer, who holds the release by hand.
"""
from __future__ import annotations

import csv
import datetime as dt
import json
import re
from pathlib import Path

import yaml

MONTHS = "January February March April May June July August September October November December".split()
QUARTERS = ["first quarter", "second quarter", "third quarter", "fourth quarter"]
NUMBER = re.compile(r"(?<![\w.,/-])(?P<sign>[-−–+])?(?P<cur>\$)?(?P<int>\d{1,3}(?:,\d{3})+|\d+)(?P<dec>\.\d+)?"
                    r"(?P<unit>\s?%|\s(?:percentage[- ]points?|percent|points?|basis points|thousand|million|billion|trillion)\b)?(?![\w])")
SCALE = {"thousand": 1e3, "million": 1e6, "billion": 1e9, "trillion": 1e12}
CAUSE = re.compile(r"\b(because|due to|driven by|caused by|thanks to|as a result|owing to|in response to|attribut\w+|led by|stems? from|reflect(?:s|ing|ed)?|explain(?:s|ed)?)\b", re.I)
COVID = ("2020-03", "2021-12")


# ---- chart data ------------------------------------------------------------------------------------------------------------------
def num(x):
    try:
        v = float(x)
    except (TypeError, ValueError):
        return None
    return v if v == v and abs(v) != float("inf") else None


def flat(d: dict, prefix: str = ""):
    for k, v in d.items():
        if isinstance(v, dict): yield from flat(v, f"{prefix}{k} ")
        elif not isinstance(v, bool) and num(v) is not None and not isinstance(v, str): yield prefix + k, float(v)


class Chart:
    """One built chart's data: rows oldest first, `dates` the distinct dates ('' when the chart has none)."""
    def __init__(self, folder: Path):
        self.id = folder.name
        with (folder / "data.csv").open(encoding="utf-8") as f:
            self.rows = list(csv.DictReader(f))
        read = lambda n: json.loads((folder / n).read_text()) if (folder / n).is_file() else {}
        meta, spec = read("metadata.json"), read("spec.json")
        self.units = f"{meta.get('units') or ''} {spec.get('subtitle') or ''} {spec.get('title') or ''}".lower()
        self.summary = dict(flat(meta.get("summary") or {}))
        self.dated = bool(self.rows) and "date" in self.rows[0]
        self.dates = sorted({r["date"] for r in self.rows}) if self.dated else []
        self.columns = [c for c in (self.rows[0] if self.rows else {}) if c != "date" and any(num(r[c]) is not None for r in self.rows)]

    def values(self):
        """(value, date, is_latest, column), with the change from the period before. A column's latest value is its newest one that is not blank."""
        extra = [(v, "", True, "summary " + k) for k, v in self.summary.items()]
        if not self.dated:
            return extra + [(num(r[c]), "", True, c) for r in self.rows for c in self.columns if num(r[c]) is not None]
        last = {c: max((r["date"] for r in self.rows if num(r[c]) is not None), default="") for c in self.columns}
        if len(self.rows) == len(self.dates):          # one row per date: the change since the period before is a plain subtraction
            for c in self.columns:
                s = [num(r[c]) for r in sorted(self.rows, key=lambda r: r["date"]) if num(r[c]) is not None]
                if len(s) > 1: extra.append((s[-1] - s[-2], "", True, f"{c} change"))
        return extra + [(num(r[c]), r["date"], r["date"] == last[c], c) for r in self.rows for c in self.columns if num(r[c]) is not None]

    def scales(self, column: str, claim: dict) -> list[float]:
        """What one unit of this column can mean in prose: 57 thousand jobs, 0.92 as 92%, an index of 268 as "up 168%" (handled in same())."""
        c = column.lower()
        if "%" in claim["unit"] or claim["unit"].startswith("percent") or claim["unit"].startswith("point"):
            return [1, 100] if "share" in c or "growth" in c else [1]
        for word, tail, scale in (("thousand", "_k", 1e3), ("million", "_m", 1e6), ("billion", "_b", 1e9)):
            if word in c or c.endswith(tail): return [scale]
        if any(w in c for w in ("pct", "rate", "index", "weeks", "_pp")): return [1]
        return [1, *[s for w, s in (("thousand", 1e3), ("million", 1e6), ("billion", 1e9)) if w in self.units]]

    def series(self, column: str, where: dict | None = None):
        rows = [r for r in self.rows if all(r.get(k) == str(v) for k, v in (where or {}).items())]
        if not rows or column not in rows[0]:
            raise ValueError(f"{self.id} has no column {column!r}" + (f" for {where}" if where else ""))
        return [(r.get("date", ""), num(r[column])) for r in sorted(rows, key=lambda r: r.get("date", "")) if num(r[column]) is not None]


def load_charts(build_dir: Path) -> dict:
    return {d.name: Chart(d) for d in sorted((build_dir / "charts").iterdir()) if (d / "data.csv").is_file()}


# ---- text ------------------------------------------------------------------------------------------------------------------------
def sections(text: str):
    """[(heading, prose, [chart ids])] in order. A story's front matter is not prose."""
    text = re.sub(r"\A---\n.*?\n---\n", "", text, flags=re.S)
    out = [["", [], []]]
    for line in text.split("\n"):
        m = re.match(r"^\{\{chart\s+\S+/(\S+?)[\s}]", line)
        if line.startswith("#"):
            out.append([line.lstrip("# ").strip(), [], []])
        elif m:
            out[-1][2].append(m.group(1))
        elif not line.startswith("{{"):
            out[-1][1].append(line)
    return [(h, re.sub(r"\[([^\]]*)\]\([^)]*\)", r"\1", "\n".join(p)).strip(), c) for h, p, c in out if h or "".join(p).strip() or c]


def sentences(prose: str):
    return [s.strip() for s in re.split(r"(?<=[.!?])[\"”’)]*\s+(?=[\"“(]?[A-Z$*\d])|\n\s*\n", prose) if s.strip()]


def claims(sentence: str):
    for m in NUMBER.finditer(sentence):
        unit = (m["unit"] or "").strip()
        if m["dec"] or m["cur"] or "," in m["int"] or unit:
            v = float(m["int"].replace(",", "") + (m["dec"] or ""))
            yield {"shown": m.group(0).strip(), "value": v * SCALE.get(unit, 1), "step": 10 ** -len((m["dec"] or ".")[1:]) * SCALE.get(unit, 1), "unit": unit}


def trailing_step(c: dict) -> float:
    """5,000 means "to the nearest thousand" only when a chart in thousands says so; otherwise a number is read at the precision shown."""
    return 1000.0 if c["unit"] == "" and c["value"] >= 1000 and c["value"] % 1000 == 0 else c["step"]


def same(c: dict, v: float, chart: Chart, column: str) -> bool:
    """Does chart value v print as this number? Signs are the sentence's business ("fell 0.1")."""
    step, vs = trailing_step(c), [v * s for s in chart.scales(column, c)]
    if "%" in c["unit"] and "= 100" in chart.units: vs.append(v - 100)
    return any(abs(abs(x) - c["value"]) <= step / 2 + 1e-9 * max(1, c["value"]) for x in vs)


def digits(shown: str) -> int:
    return len(re.sub(r"\D", "", NUMBER.match(shown)["int"] + (NUMBER.match(shown)["dec"] or "")).strip("0"))


def names_date(sentence: str, date: str, latest: str) -> bool:
    y, m = int(date[:4]), int(date[5:7]); s = sentence.lower()
    months_back = (int(latest[:4]) - y) * 12 + int(latest[5:7]) - m
    month, quarter = MONTHS[m - 1].lower(), QUARTERS[(m - 1) // 3]
    return (f"{month} {y}" in s or f"{quarter} of {y}" in s or f"{y} q{(m - 1) // 3 + 1}" in s
            or (months_back < 12 and (re.search(rf"\b{month}\b(?! \d{{4}})", s) is not None or quarter in s)))


def covers(entry: dict, sentence: str, shown: str) -> bool:
    """A source entry names its number in one of two ways: {n} inside the quote, which keeps working as the number changes, or a fixed `number`."""
    quote = entry.get("quote") or "\0"
    if "{n}" not in quote: return quote in sentence and str(entry.get("number")) == shown
    m = re.search(re.escape(quote).replace(re.escape("{n}"), r"(\S+(?: (?:thousand|million|billion|percent\w*(?: points?)?|points?))?)"), sentence)
    return bool(m and m.group(1).startswith(shown.split()[0]))


def redo(entry: dict, charts: dict) -> float:
    """Recompute a number-sources.yml calculation: {chart, column, where, op, last}. op: value | mean | sum | change (over `last` observations).
    `minus` names a second column to subtract. A list of columns adds up the result for each, every column ending at its own newest value (payroll revisions to the prior two months)."""
    if isinstance(entry["column"], list):
        return sum(redo({**entry, "column": c}, charts) for c in entry["column"])
    if entry.get("minus"):
        return redo({**entry, "minus": None}, charts) - redo({**entry, "minus": None, "column": entry["minus"]}, charts)
    s = [v for _, v in charts[entry["chart"]].series(entry["column"], entry.get("where"))]
    op, n = entry.get("op", "value"), int(entry.get("last", 1))
    if op == "value": return s[-n]
    if op == "mean": return sum(s[-n:]) / len(s[-n:])
    if op == "sum": return sum(s[-n:])
    if op == "change": return s[-1] - s[-1 - n]
    raise ValueError(f"unknown op {op!r}")


def last_period(sentence: str, newest: str, quarterly: bool) -> str | None:
    """The name of either of the two previous periods if this sentence speaks about it ("in October"), else None."""
    for back in (3, 6) if quarterly else (1, 2):
        y, m = divmod(int(newest[:4]) * 12 + int(newest[5:7]) - 1 - back, 12)
        names = [QUARTERS[m // 3], f"Q{m // 3 + 1}"] if quarterly else [MONTHS[m]]
        for n in names:
            if re.search(rf"\b{n}\b(?!( of)? (?!{y})\d{{4}})", sentence, re.I): return n
    return None


def check_numbers(text: str, charts: dict, sources: list | None = None, before: str = "", quarterly: bool = False) -> list[dict]:
    """One record per claimed number: {number, sentence, status, why}. status latest | dated | source are fine; STALE and UNKNOWN are not.
    `before` is the writeup as it stood before this release. A sentence carried over word for word that speaks of last period is STALE even when true."""
    out, sources = [], sources or []
    untouched = {s for _, p, _ in sections(before) for s in sentences(p)}
    cached = {k: c.values() for k, c in charts.items()}
    newest = max((c.dates[-1] for c in charts.values() if c.dates), default="")
    for _, prose, ids in sections(text):
        for sent in sentences(prose):
            old_news = last_period(sent, newest, quarterly) if newest and sent in untouched else None
            if old_news and not any(covers(e, sent, old_news) for e in sources):
                out.append({"number": old_news, "sentence": sent, "status": "STALE", "why": "carried over unchanged, and it speaks about last period"}); continue
            for c in claims(sent):
                rec = {"number": c["shown"], "sentence": sent}
                entry = next((e for e in sources if covers(e, sent, c["shown"])), None)
                if entry and entry.get("chart"):
                    try:
                        got = redo(entry, charts); col = entry["column"]
                        ok = same(c, got, charts[entry["chart"]], col if isinstance(col, str) else ""); why = f"{entry.get('op', 'value')} of {entry['chart']} {entry['column']} = {got:.4g}"
                    except (KeyError, IndexError, ValueError) as e:
                        ok, why = False, f"number-sources.yml entry cannot be computed: {e}"
                    out.append({**rec, "status": "source" if ok else "STALE", "why": why}); continue
                if entry:
                    out.append({**rec, "status": "source", "why": "note, not recomputed: " + str(entry.get("note", "")).strip()}); continue
                hits = [(k, d, latest, col) for k in [*[i for i in ids if i in charts], *[k for k in charts if k not in ids]]
                        for v, d, latest, col in cached[k] if (latest or k in ids) and same(c, v, charts[k], col)]
                here = [h for h in hits if h[0] in ids]
                new = next((h for h in here if h[2]), None)
                dated = next((h for h in here if h[1] and names_date(sent, h[1], newest)), None)
                old = next((h for h in reversed(here) if not h[2]), None)
                far = next((h for h in hits if h[0] not in ids and h[2]), None)
                if far and digits(c["shown"]) < 3: far = None
                hit, status = (new, "latest") if new else (dated, "dated") if dated else (old, "STALE") if old and old[1] >= f"{int(newest[:4]) - 1}{newest[4:]}" \
                    else (far, "latest") if far else (None, "UNKNOWN")
                out.append({**rec, "status": status, "why": f"{hit[0]} {hit[3]} {hit[1][:7]}".strip() if hit else "no chart shows it"})
    confirmed = {r["number"].lstrip("+-−–"): r["why"] for r in out if r["status"] == "latest"}
    for r in out:
        if r["status"] == "UNKNOWN" and r["number"].lstrip("+-−–") in confirmed: r.update(status="latest", why="as above: " + confirmed[r["number"].lstrip("+-−–")])
    return out


# ---- stop rules ------------------------------------------------------------------------------------------------------------------
def shape(sentence: str) -> str:
    """A sentence with its numbers and dates removed, so "4.1% in October" and "4.0% in November" are the same sentence."""
    s = NUMBER.sub("#", sentence)
    s = re.sub(r"\b(?:" + "|".join(MONTHS) + r")\b|\b\d{4}\b|\b(?:first|second|third|fourth) quarter\b", "#", s)
    return re.sub(r"\W+", " ", s.replace("#", "")).strip().lower()


def text_stops(text: str, before: str) -> list[str]:
    old_heads, heads = [[h for h, _, _ in sections(t) if h] for t in (before, text)]
    out = [f"New or changed heading: “{h}”" for h in heads if shape(h) not in {shape(o) for o in old_heads}]
    out += [f"Dropped heading: “{o}”" for o in old_heads if shape(o) not in {shape(h) for h in heads}] if len(heads) < len(old_heads) else []
    known = {shape(s) for _, p, _ in sections(before) for s in sentences(p)}
    out += [f"New explanation: “{s}”" for _, p, _ in sections(text) for s in sentences(p) if CAUSE.search(s) and shape(s) not in known]
    return out


def headline_moves(headlines: list, charts: dict, quarterly: bool = False) -> list[dict]:
    """Each headline's latest change against the 95th percentile of its absolute changes over the window."""
    out = []
    for h in headlines or []:
        s = charts[h["chart"]].series(h["column"], h.get("where")) if h["chart"] in charts else []
        if len(s) < 25:
            out.append({"label": h["label"], "error": f"{h['chart']} is missing or too short to judge"}); continue
        moves = [(d, b - a) for (_, a), (d, b) in zip(s, s[1:])]
        start = f"{int(s[-1][0][:4]) - (15 if quarterly else 10)}{s[-1][0][4:]}"
        past = sorted(abs(m) for d, m in moves[:-1] if d >= start and not COVID[0] <= d[:7] <= COVID[1])
        limit = past[min(len(past) - 1, int(0.95 * len(past)))]
        out.append({"label": h["label"], "latest": s[-1][1], "previous": s[-2][1], "move": moves[-1][1], "limit": limit, "n": len(past), "large": abs(moves[-1][1]) > limit})
    return out


def read_sources(path: Path) -> list:
    return (yaml.safe_load(path.read_text()) or []) if path.is_file() else []
