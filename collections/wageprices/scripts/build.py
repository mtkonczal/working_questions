"""Build the quarterly comparison offline from immutable ECI, PCE and CPI vintages."""
import csv
import fcntl
import gzip
import hashlib
import json
import math
import secrets
import subprocess
import sys
from datetime import datetime, timezone
from pathlib import Path
from tempfile import TemporaryDirectory

ROOT = Path(__file__).resolve().parents[3]
BASE = ROOT / "collections/wageprices"
SLUG = "wage-price-timing"
PRICES = {"DPCERG": "Headline PCE", "DPCCRG": "Core PCE",
          "IA001260": "PCE services excluding energy and housing",
          "CUSR0000SA0": "Headline CPI", "CUSR0000SA0L1E": "Core CPI"}


def read_json(path):
    return json.loads(path.read_text())


def write_json(path, obj):
    path.write_text(json.dumps(obj, indent=2, allow_nan=False) + "\n")


def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def source(name, filename):
    candidates = []
    for path in (ROOT / "collections" / name / "data/runs").glob("run-*/manifest.json"):
        manifest = read_json(path)
        if manifest["status"] == "complete" and not manifest.get("rehearsal"):
            candidates.append((manifest["reference_month"], manifest["retrieved_utc"], path.parent))
    if not candidates:
        raise ValueError(f"No complete {name} vintage")
    ref, retrieved, folder = max(candidates)
    expected = dict(line.split(maxsplit=1)[::-1] for line in (folder / "SHA256SUMS").read_text().splitlines())
    path = folder / filename
    if digest(path) != expected[filename]:
        raise ValueError(f"Input checksum mismatch: {path}")
    return path, dict(run_id=folder.name, reference_month=ref, retrieved_utc=retrieved,
                      file=filename, sha256=expected[filename])


def quarter(date):
    year, month = int(date[:4]), int(date[5:7])
    if month not in (3, 6, 9, 12):
        return None
    return year * 4 + month // 3 - 1


def save(series, date, value):
    key = quarter(date)
    if key is None:
        return
    number = float(value.replace(",", ""))
    if key in series or not math.isfinite(number):
        raise ValueError(f"Invalid or duplicate observation at {date}")
    series[key] = number


def build():
    inputs = {}
    wages = {}
    prices = {code: {} for code in PRICES}
    path, inputs["eci"] = source("eci", "series_long.csv")
    with path.open() as stream:
        for row in csv.DictReader(stream):
            if row["series_id"] == "CIS2020000000000Q":
                save(wages, row["date"], row["value"])
    path, inputs["pce"] = source("pce", "raw/nipadataM.txt")
    with path.open() as stream:
        for row in csv.DictReader(stream):
            code = row["%SeriesCode"]
            if code in prices:
                save(prices[code], row["Period"], row["Value"])
    path, inputs["cpi"] = source("cpi", "cpi_weighted.csv.gz")
    with gzip.open(path, "rt") as stream:
        for row in csv.DictReader(stream):
            code = row["series_id"]
            if code in prices and row["period"] in ("M03", "M06", "M09", "M12"):
                save(prices[code], row["date"], row["value"])

    # Use actual quarter-end index levels. ECI already reports quarterly percent growth.
    end = quarter(inputs["eci"]["reference_month"])
    if end is None or end not in wages:
        raise ValueError("ECI reference quarter missing from the saved wage observations")
    for name in ("cpi", "pce"):
        if inputs[name]["reference_month"] < inputs["eci"]["reference_month"]:
            print(f"Waiting for {name.upper()} through {inputs['eci']['reference_month']}.")
            return False
    rows = []
    for key in range(2001 * 4, end + 1):
        year, q = divmod(key, 4)
        row = dict(date=f"{year}-{3*(q+1):02d}-01", quarter=f"{year} Q{q+1}", wage=wages[key])
        for code, levels in prices.items():
            row[code] = 100 * (levels[key] / levels[key-1] - 1)
        rows.append(row)

    spec = dict(schema=1, id=SLUG, type="wage_price_timing", title="When do wages and prices move together?",
                subtitle="Correlation between quarterly private-industry ECI wage growth and quarterly inflation.",
                caption="BLS and BEA, seasonally adjusted. Prices measured quarter-end month to quarter-end month. Mike Konczal.",
                measures=PRICES, data=rows)
    builds = BASE / "work/builds"
    builds.mkdir(parents=True, exist_ok=True)
    previous = sorted(builds.glob("build-*/charts/" + SLUG + "/spec.json"))
    if previous and read_json(previous[-1]) == spec:
        print("Quarterly observations unchanged.")
        return True
    stamp = datetime.now(timezone.utc)
    suffix = stamp.strftime("%Y%m%dT%H%M%SZ-") + secrets.token_hex(2)
    run_id, build_id = "run-" + suffix, "build-" + suffix
    run_dir = BASE / "data/runs" / run_id
    run_dir.mkdir(parents=True)
    meta = dict(run_id=run_id, reference_month=inputs["eci"]["reference_month"],
                retrieved_utc=max(v["retrieved_utc"] for v in inputs.values()), inputs=inputs)
    write_json(run_dir / "manifest.json", dict(meta, status="complete"))
    with TemporaryDirectory(dir=builds) as tmp:
        stage = Path(tmp) / build_id
        chart = stage / "charts" / SLUG
        chart.mkdir(parents=True)
        write_json(chart / "spec.json", spec)
        write_json(chart / "metadata.json", dict(meta, id=SLUG, wage_series="CIS2020000000000Q", price_series=PRICES))
        with (chart / "data.csv").open("w", newline="") as stream:
            writer = csv.DictWriter(stream, fieldnames=rows[0])
            writer.writeheader()
            writer.writerows(rows)
        write_json(stage / "manifest.json", dict(meta, build_id=build_id, run_status="complete",
                   built_at=stamp.strftime("%Y-%m-%dT%H:%M:%SZ"), results={SLUG: {"status":"built"}}))
        files = sorted(p for p in stage.rglob("*") if p.is_file())
        (stage / "SHA256SUMS").write_text("".join(f"{digest(p)} {p.relative_to(stage)}\n" for p in files))
        stage.rename(builds / build_id)
    print(f"{build_id}: {len(rows)} quarters through {rows[-1]['quarter']}")
    return True


if __name__ == "__main__":
    (BASE / "work").mkdir(exist_ok=True)
    with (BASE / "work/build.lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        if build() and "--refresh" in sys.argv:
            subprocess.run([sys.executable, "-m", "editor", "questions", "refresh", SLUG], cwd=ROOT, check=True)
