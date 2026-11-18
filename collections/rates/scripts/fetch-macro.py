"""Save source responses for the 2026-12 to 2027-04 FOMC contract strip."""
import argparse
import json
from datetime import datetime, timezone
from pathlib import Path
from tempfile import TemporaryDirectory
from urllib.parse import urlencode
from subprocess import check_output
from zipfile import ZipFile, ZIP_DEFLATED

def fetch(url):
    agent = ["-A", "Mozilla/5.0"] if "yahoo.com" in url else []
    return check_output(["curl", "--globoff", "-fsSL", "--max-time", "40", "--retry", "2", *agent, url])

if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("directory", type=Path)
    args = parser.parse_args()
    now = datetime.now(timezone.utc)
    today = now.date().isoformat()
    target = args.directory / f"macro-{now:%Y%m%dT%H%M%SZ}.zip"
    with TemporaryDirectory(dir=args.directory) as tmp:
        stage = Path(tmp) / target.name
        with ZipFile(stage, "w", ZIP_DEFLATED) as output:
            params = urlencode(dict(id="DGS10,BAMLC0A0CM,SP500,DTWEXBGS,GDP", cosd="2019-01-01", coed=today), safe=",")
            output.writestr("fred.zip", fetch("https://fred.stlouisfed.org/graph/fredgraph.csv?" + params))
            params = urlencode({"filter": f"security_desc:eq:Total Marketable,record_date:gte:2020-01-01,record_date:lte:{today}", "page[size]":1000, "format":"json"}, safe=":,[]")
            output.writestr("treasury.json", fetch("https://api.fiscaldata.treasury.gov/services/api/fiscal_service/v2/accounting/od/avg_interest_rates?" + params.replace("+", "%20")))
            for contract in ["X26","Z26","G27","H27","K27"]:
                symbol = f"ZQ{contract}.CBT"
                data = fetch(f"https://query1.finance.yahoo.com/v8/finance/chart/{symbol}?range=3mo&interval=1d")
                assert json.loads(data)["chart"]["result"][0]["meta"]["symbol"] == symbol
                output.writestr(symbol + ".json", data)
        stage.rename(target)
    print(target)
