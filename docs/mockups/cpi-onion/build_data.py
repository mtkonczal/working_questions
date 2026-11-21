"""Freeze the five-part release chart and its selected, nonoverlapping detail series."""
import csv
import gzip
import json
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
chart = ROOT / "content/releases/cpi/2026-10/build/charts/cpi-onion-headline"
meta = json.loads((chart / "metadata.json").read_text())
spec = json.loads((chart / "spec.json").read_text())
groups = [
    ["SAF11", "SEFV"],
    ["SETB", "SEHE", "SEHF01", "SEHF02"],
    ["SETA01", "SETA02", "SAA", "SAM1", "SARC"],
    ["SEHA", "SEHC", "SEHB"],
    ["SAS4", "SAM2", "SARS", "SAES"],
]
rows = list(csv.DictReader((chart / "data.csv").open()))
dates = [row["date"] for row in rows]
codes = {code for group in groups for code in group}
children = {}
headline_levels = {}
run = ROOT / "collections/cpi/data/runs" / meta["run_id"]
with gzip.open(run / "cpi_weighted.csv.gz", "rt") as stream:
    for row in csv.DictReader(stream):
        if row["series_id"] == "CUSR0000SA0" and row["value"]:
            headline_levels[row["date"]] = float(row["value"])
        code = row["item_code"]
        if row["series_id"] != "CUSR0000" + code or code not in codes:
            continue
        item = children.setdefault(code, {"name": row["item_name"], "values": {}})
        if row["effect_1m"] and row["date"] in dates:
            item["values"][row["date"]] = round(float(row["effect_1m"]) * 12, 3)
parts = []
for series, group, facet in zip(spec["series"], groups, spec["facets"], strict=True):
    key = series["key"]
    values = [float(r[key]) if r[key] not in ("", "NA") else None for r in rows]
    parts.append(dict(name=key, color=series["color"], values=values,
                      baseline=facet["ref_lines"][0]["value"], children=[
        dict(name=children[c]["name"], code=c, values=[children[c]["values"].get(d) for d in dates]) for c in group]))
assert all(p["values"][-1] is not None and all(c["values"][-1] is not None for c in p["children"]) for p in parts)
assert abs(sum(p["values"][-1] for p in parts) - meta["summary"]["parts_sum_pp"]) < 1e-7
def monthly_change(date):
    year, month = map(int, date[:7].split("-"))
    prior = f"{year - (month == 1):04}-{(month - 2) % 12 + 1:02}-01"
    if date in headline_levels and prior in headline_levels:
        return 100 * (headline_levels[date] / headline_levels[prior] - 1)

headline = [monthly_change(date) for date in dates]
assert abs(sum(p["values"][-1] for p in parts) / 12 - headline[-1] - meta["summary"]["latest_monthly_residual_pp"]) < 1e-8
(HERE / "data.js").write_text("const CPI = " + json.dumps(dict(dates=dates, headline=headline, parts=parts, run=meta["run_id"]), separators=(",", ":")) + ";\n")
