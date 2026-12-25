#!/usr/bin/env python3
"""Build data/flows.json for the labor-market Lab piece from a saved jobs run. No network. update.R calls it at every jobs release.

    python3 content/lab/labor-market/scripts/build_flows.py RUN_ID --out content/lab/labor-market/data/flows.json

Definitions (match collections/jobs/R/calculations/flows.R):
  - Gross flows LNS17xxxxxx are CPS matched-sample flows, SA, thousands of people,
    from month t-1 status to month t status.
  - Transition rate (hazard) = flow_t / origin stock_{t-1}  (e.g. UE_t / U_{t-1}).
  - Contribution of each flow to the change in the unemployment rate (pp) uses the exact
    decomposition in flows.R (EU/LF, -UE/LF, (1-u_lag) NU/LF, -(1-u_lag) UN/LF,
    u_lag EN/LF, -u_lag NE/LF; remainder is the population / sample margin).
  - Known gaps: no October 2025 household survey, so stocks are missing 2025-10 and
    gross flows are missing 2025-10 and 2025-11. These stay null, never interpolated.
"""
import csv, json, sys, os, datetime, statistics

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", "..", ".."))
RUNS = os.path.join(ROOT, "collections", "jobs", "data", "runs")
BUILDS = os.path.join(ROOT, "collections", "jobs", "work", "builds")

def load_manifest(d):
    p = os.path.join(d, "manifest.json")
    return json.load(open(p)) if os.path.isfile(p) else {}

def is_rehearsal(*manifests):
    """The editor's rule (editor/adapters/base.py): the first manifest with a rehearsal field decides, else the run note."""
    for m in manifests:
        if "rehearsal" in m: return bool(m["rehearsal"])
    return any("REHEARSAL" in (m.get("run_note") or "") for m in manifests)

def newest_run():
    """Newest complete jobs run that is not a practice pull. Name a run to use any other."""
    for r in sorted((x for x in os.listdir(RUNS) if x.startswith("run-")), reverse=True):
        m = load_manifest(os.path.join(RUNS, r))
        if m.get("status") == "complete" and not is_rehearsal(m): return r
    sys.exit("No complete, non-rehearsal jobs run found")

args = sys.argv[1:]
out_path = None                     # --out FILE.json writes the bare JSON payload (the labor-market Lab piece's data/flows.json) instead of data.js
if "--out" in args:
    i = args.index("--out"); out_path = args[i + 1]; del args[i:i + 2]
run_id = args[0] if args else newest_run()
run_dir = os.path.join(RUNS, run_id)
manifest = json.load(open(os.path.join(run_dir, "manifest.json")))

raw = {}
for r in csv.DictReader(open(os.path.join(run_dir, "series_long.csv"))):
    v = r["value"]
    raw.setdefault(r["series_id"], {})[r["date"][:7]] = None if v in ("", "NA") else float(v)

def month_range(a, b):
    y, m = map(int, a.split("-")); out = []
    while f"{y:04d}-{m:02d}" <= b:
        out.append(f"{y:04d}-{m:02d}"); m += 1
        if m == 13: y, m = y + 1, 1
    return out

latest = manifest["reference_month"]
months = month_range("1990-01", latest)

def s(sid):
    d = raw.get(sid, {})
    return [d.get(m) for m in months]

FLOW = dict(EE="LNS17000000", UE="LNS17100000", NE="LNS17200000", EU="LNS17400000", UU="LNS17500000",
            NU="LNS17600000", EN="LNS17800000", UN="LNS17900000", NN="LNS18000000")
STOCK = dict(E="LNS12000000", U="LNS13000000", N="LNS15000000", LF="LNS11000000")

series = {}
for k, sid in {**FLOW, **STOCK}.items():
    series[k] = s(sid)

# Headline and context series, with labels and units.
CONTEXT = {
    "UR": ("LNS14000000", "Unemployment rate", "%"),
    "PRIME_EPOP": ("LNS12300060", "Prime-age (25–54) employment-population ratio", "%"),
    "PRIME_LFPR": ("LNS11300060", "Prime-age (25–54) labor force participation rate", "%"),
    "PAYROLLS": ("CES0000000001", "Total nonfarm payrolls", "thousands"),
    "AHE": ("CES0500000003", "Average hourly earnings, total private (nominal)", "$"),
    "DIFFUSION": ("CES0500000021", "Diffusion index, total private, 1-month span", "index"),
    "WOMEN_PAY": ("CES0000000010", "Women employees, total nonfarm", "thousands"),
    "DUR_MEAN": ("LNS13008275", "Average weeks unemployed", "weeks"),
    "DUR_MEDIAN": ("LNS13008276", "Median weeks unemployed", "weeks"),
    "R_TEMP": ("LNS13023653", "Job losers on temporary layoff", "thousands"),
    "R_PERM": ("LNS13025699", "Job losers not on temporary layoff", "thousands"),
    "R_LEAVE": ("LNS13023705", "Job leavers", "thousands"),
    "R_REENT": ("LNS13023557", "Reentrants", "thousands"),
    "R_NEW": ("LNS13023569", "New entrants", "thousands"),
}
context_meta = {}
for k, (sid, label, unit) in CONTEXT.items():
    series[k] = s(sid)
    context_meta[k] = dict(series_id=sid, label=label, unit=unit)

INDUSTRY = {
    "CES1000000001": "Mining and logging", "CES2000000001": "Construction",
    "CES3000000001": "Manufacturing", "CES4300000001": "Transportation and warehousing",
    "CES4422000001": "Utilities", "CES6562000001": "Health care and social assistance",
}
industries = [dict(series_id=sid, label=lab, level=s(sid)) for sid, lab in INDUSTRY.items()]

GROUPS = [
    ("LNS14000001", "Gender", "Men"), ("LNS14000002", "Gender", "Women"),
    ("LNS14000003", "Race/ethnicity", "White"), ("LNS14000006", "Race/ethnicity", "Black"),
    ("LNS14000009", "Race/ethnicity", "Hispanic or Latino"), ("LNS14032183", "Race/ethnicity", "Asian"),
    ("LNS14000012", "Age", "16–19"), ("LNS14000036", "Age", "20–24"), ("LNS14000089", "Age", "25–34"),
    ("LNS14000091", "Age", "35–44"), ("LNS14000093", "Age", "45–54"), ("LNS14024230", "Age", "55+"),
    ("LNS14027659", "Education (25+)", "Less than high school"), ("LNS14027660", "Education (25+)", "High school, no college"),
    ("LNS14027689", "Education (25+)", "Some college or associate"), ("LNS14027662", "Education (25+)", "Bachelor's or more"),
]
groups = [dict(series_id=sid, group=g, label=lab, rate=s(sid)) for sid, g, lab in GROUPS]

# Derived: hazards, contributions.
n = len(months)
def lag(a, i): return a[i - 1] if i > 0 else None
hz = {k: [None] * n for k in ("UE", "UN", "EU", "EN", "NE", "NU", "EE", "UU", "NN")}
origin = dict(UE="U", UN="U", UU="U", EU="E", EN="E", EE="E", NE="N", NU="N", NN="N")
for k in hz:
    for i in range(n):
        f, o = series[k][i], lag(series[origin[k]], i)
        hz[k][i] = None if (f is None or o in (None, 0)) else f / o
contrib = {k: [None] * n for k in ("EU", "UE", "NU", "UN", "EN", "NE", "margin", "du")}
for i in range(1, n):
    E, U, N = (series[x][i] for x in "EUN")
    El, Ul = series["E"][i - 1], series["U"][i - 1]
    fl = {k: series[k][i] for k in ("EU", "UE", "NU", "UN", "EN", "NE")}
    if None in (E, U, El, Ul) or None in fl.values():
        continue
    LF = E + U; ulag = Ul / (El + Ul)
    contrib["EU"][i] = 100 * fl["EU"] / LF
    contrib["UE"][i] = -100 * fl["UE"] / LF
    contrib["NU"][i] = 100 * (1 - ulag) * fl["NU"] / LF
    contrib["UN"][i] = -100 * (1 - ulag) * fl["UN"] / LF
    contrib["EN"][i] = 100 * ulag * fl["EN"] / LF
    contrib["NE"][i] = -100 * ulag * fl["NE"] / LF
    du = 100 * (U / LF - ulag)
    contrib["du"][i] = du
    contrib["margin"][i] = du - sum(contrib[k][i] for k in ("EU", "UE", "NU", "UN", "EN", "NE"))

# Payroll revisions from the newest non-rehearsal build that has them (sa_1st/2nd/3rd prints).
revisions = None
for b in sorted(os.listdir(BUILDS), reverse=True):
    p = os.path.join(BUILDS, b, "charts", "jobs-payroll-revisions", "data.csv")
    if os.path.exists(p):
        bm = load_manifest(os.path.join(BUILDS, b))
        if is_rehearsal(bm, load_manifest(os.path.join(RUNS, bm.get("run_id") or "-"))): continue
        rows = list(csv.DictReader(open(p)))[-24:]
        revisions = dict(build_id=b, rows=[{k: (r[k] if k == "date" else (None if r[k] in ("", "NA") else float(r[k])))
                                            for k in r} for r in rows])
        break

out = dict(
    meta=dict(run_id=run_id, reference_month=latest, release_date=manifest.get("release_date"),
              fetched_at=manifest.get("finished_at"), source="BLS Public Data API v2 (CPS, CES)",
              built_at=datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
              flow_gaps=["2025-10", "2025-11"], stock_gaps=["2025-10"],
              notes=["Flows are CPS matched-sample gross flows, seasonally adjusted, thousands of people.",
                     "Transition rate = flow in month t divided by the origin stock in month t-1.",
                     "No October 2025 household survey: stocks missing 2025-10; flows missing 2025-10 and 2025-11."]),
    months=months, series=series, hazard=hz, contrib=contrib, context_meta=context_meta,
    industries=industries, groups=groups, revisions=revisions,
)

# Sanity checks: fail loudly.
i = months.index(latest)
for k in ("E", "U", "N", "UE", "EU", "UN", "NU", "EN", "NE"):
    assert series[k][i] is not None, f"missing {k} in {latest}"
pop = series["E"][i] + series["U"][i] + series["N"][i]
print(f"run {run_id}  ref {latest}  E={series['E'][i]:.0f}k U={series['U'][i]:.0f}k N={series['N'][i]:.0f}k pop={pop:.0f}k")
print("flows (k):", {k: series[k][i] for k in ("EU", "UE", "UN", "NU", "EN", "NE")})
print("hazards (%):", {k: round(100 * hz[k][i], 2) for k in ("UE", "UN", "EU", "EN", "NE", "NU")})
print("du decomposition (pp):", {k: round(contrib[k][i], 3) for k in contrib})
if out_path:
    tmp = out_path + ".tmp"
    with open(tmp, "w") as f:
        json.dump(out, f, separators=(",", ":"), ensure_ascii=False)
    os.replace(tmp, out_path)
    print("wrote", out_path, os.path.getsize(out_path) // 1024, "KB")
    sys.exit(0)
with open(os.path.join(HERE, "data.js"), "w") as f:
    f.write("// Generated by build_data.py from " + run_id + ". Do not edit.\nwindow.LM = ")
    json.dump(out, f, separators=(",", ":"))
    f.write(";\n")
print("wrote", os.path.join(HERE, "data.js"), os.path.getsize(os.path.join(HERE, "data.js")) // 1024, "KB")
