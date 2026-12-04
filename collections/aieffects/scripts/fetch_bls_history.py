"""One-time fetch of frozen 1994-2019 BLS SA unemployment rates for Figure 2 training."""
import csv
import hashlib
import json
import os
import urllib.request
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
SUPPORT = ROOT / "collections/aieffects/support"
SUPPORT.mkdir(parents=True, exist_ok=True)

SERIES = [
    "LNS14000000",  # Total
    "LNS14000001",  # Men
    "LNS14000002",  # Women
    "LNS14000003",  # White
    "LNS14000006",  # Black
    "LNS14000009",  # Hispanic
    "LNS14000012",  # Age 16-19
    "LNS14000036",  # Age 20-24
    "LNS14000089",  # Age 25-34
    "LNS14000091",  # Age 35-44
    "LNS14000093",  # Age 45-54
    "LNS14024230",  # Age 55+
    "LNS14027659",  # < HS (25+)
    "LNS14027660",  # HS only (25+)
    "LNS14027689",  # Some college (25+)
    "LNS14027662",  # BA+ (25+)
]


def load_bls_key():
    key = os.environ.get("BLS_KEY")
    if key:
        return key.strip()
    renv = Path.home() / ".Renviron"
    if renv.is_file():
        for line in renv.read_text().splitlines():
            line = line.strip()
            if line.startswith("BLS_KEY="):
                return line.split("=", 1)[1].strip().strip('"').strip("'")
    raise RuntimeError("BLS_KEY not found in environment or ~/.Renviron")


def fetch_span(series_ids, start_year, end_year, key):
    payload = json.dumps({
        "seriesid": series_ids,
        "startyear": str(start_year),
        "endyear": str(end_year),
        "registrationkey": key,
    }).encode("utf-8")
    req = urllib.request.Request(
        "https://api.bls.gov/publicAPI/v2/timeseries/data/",
        data=payload,
        headers={"Content-Type": "application/json"},
    )
    with urllib.request.urlopen(req, timeout=60) as resp:
        data = json.loads(resp.read().decode("utf-8"))
    if data.get("status") != "REQUEST_SUCCEEDED":
        raise RuntimeError(f"BLS API error: {data.get('status')} {data.get('message')}")
    rows = []
    for s in data["Results"]["series"]:
        sid = s["seriesID"]
        for item in s["data"]:
            p = item["period"]
            if not p.startswith("M") or p == "M13":
                continue
            dt = f"{int(item['year']):04d}-{int(p[1:]):02d}-01"
            val = float(item["value"])
            rows.append((sid, dt, val))
    return rows


def main():
    key = load_bls_key()
    rows = []
    rows.extend(fetch_span(SERIES, 1994, 2013, key))
    rows.extend(fetch_span(SERIES, 2014, 2019, key))
    rows.sort(key=lambda r: (r[0], r[1]))
    seen = set()
    dedup = []
    for sid, dt, val in rows:
        if (sid, dt) not in seen:
            seen.add((sid, dt))
            dedup.append((sid, dt, val))

    csv_path = SUPPORT / "bls_unrate_1994_2019.csv"
    with csv_path.open("w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["series_id", "date", "value"])
        w.writerows(dedup)

    sha = hashlib.sha256(csv_path.read_bytes()).hexdigest()
    meta = {
        "source": "BLS Public Data API v2",
        "series": SERIES,
        "start_year": 1994,
        "end_year": 2019,
        "rows": len(dedup),
        "retrieved_utc": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "sha256": sha,
    }
    (SUPPORT / "bls_unrate_1994_2019.json").write_text(json.dumps(meta, indent=2) + "\n")
    print(f"Wrote {len(dedup)} rows across {len(SERIES)} series (sha256 {sha[:12]}...)")


if __name__ == "__main__":
    main()
