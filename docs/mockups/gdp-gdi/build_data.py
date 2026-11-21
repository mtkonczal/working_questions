"""Rebuild the wall's nominal, seasonally adjusted annual-rate histories in millions."""
import argparse
import csv
import json
from pathlib import Path

parser = argparse.ArgumentParser()
parser.add_argument('--lab', action='store_true', help='Build the lab history beginning in 2000 Q1')
lab = parser.parse_args().lab
start = '2000Q1' if lab else '2019Q1'
HERE = Path(__file__).resolve().parent
RUN = HERE.parents[2] / 'collections/gdp/data/runs/run-20261111T143700Z-a0bc'
# Position in each list is the BEA table line (one-based). A dash skips a line.
lines = {
    'T10105': 'gdp c goods durable nondurable services i fixed nonres structures equipment ip residential inventories nx exports xgoods xservices imports mgoods mservices g federal defense nondefense local',
    'T11000': 'gdi pay wages payresident payforeign supplements tax subsidy surplus private interest btransfer proprietors rent profit corptax aftertax dividends retained public cfc privcfc govcfc gap',
    'T20305': '- - - motor furnishings recgoods otherdur - food clothes energy othernon - householdservices housing health transport recservices dining finservices otherservices nonprofit',
    'T20100': 'personal - - - - - benefits insurance - - - - assetincome - - transfers social socsec medicare medicaid unemp veterans othersocial - - ptax disposable outlays - pinter ptransfer - - saving',
    'T30100': 'receipts taxreceipts - - - - contributions - - govassets - - - - govtransfers - - - - currentgov govcons govpayments - - - - govinterest - - - govsaving',
    'T40100': 'worldreceipts - - - - - incin - - - - - transferin - - - worldpayments - - - - - incout - - - - - transferout - - - currentbalance',
    'T50100': 'grosssaving netsaving privatesaving businesssaving - - - - - - - - - - - - - - - - totalinvestment - - - govinvestment - - capitaltransfers - - - - - - netlending',
}
names = { (t,n):key for t,keys in lines.items() for n,key in enumerate(keys.split(),1) if key!='-' }
series={}
with (RUN/'raw/SeriesRegister.txt').open(encoding='latin1') as f:
    for row in csv.DictReader(f):
        for ref in row['TableId:LineNo'].split('|'):
            if ':' not in ref: continue
            table,num=ref.split(':')
            key=names.get((table,int(num)))
            if key:
                assert row['MetricName']=='Current Dollars' and row['DefaultScale']=='-6'
                series[key]=dict(code=row['%SeriesCode'],table=table,line=int(num),label=row['SeriesLabel'],values={})
bycode={}
for item in series.values(): bycode.setdefault(item['code'],[]).append(item)
with (RUN/'raw/nipadataQ.txt').open() as f:
    for code,q,v in list(csv.reader(f))[1:]:
        if start<=q<='2026Q2' and code in bycode and v.strip() not in ('','---'):
            for item in bycode[code]: item['values'][q]=float(v.replace(',',''))
assert set(names.values())==set(series)
for key,item in series.items():
    assert '2026Q2' in item['values'], key
def val(key,q): return series[key]['values'][q]
for q in series['gdi']['values']:
    assert abs(val('gdp',q)-sum(val(k,q) for k in ['c','i','g','nx']))<5
    assert abs(val('gdi',q)-sum(val(k,q) for k in ['pay','tax','surplus','cfc'])+val('subsidy',q))<5
    assert abs(val('gap',q)-val('gdp',q)+val('gdi',q))<4
if lab:
    quarters = set(series['gdp']['values'])
    assert len(quarters) == 106
    for key, item in series.items():
        assert set(item['values']) == quarters, key
    # Table 1.10 subtotals can differ by a few million dollars from rounded components.
    income_branches = {
        'pay': ['wages', 'supplements'], 'wages': ['payresident', 'payforeign'],
        'supplements': ['benefits', 'insurance'], 'surplus': ['private', 'public'],
        'private': ['interest', 'btransfer', 'proprietors', 'rent', 'profit'],
        'profit': ['corptax', 'aftertax'], 'aftertax': ['dividends', 'retained'],
        'cfc': ['privcfc', 'govcfc'],
    }
    for parent, children in income_branches.items():
        for q in quarters:
            residual = val(parent, q) - sum(val(child, q) for child in children)
            assert abs(residual) <= (len(children) + 1) / 2, (parent, q, residual)
    (HERE.parents[2]/'content/lab/gdp-gdi/data/accounts.json').write_text(json.dumps(series,separators=(',',':'))+'\n')
else:
    (HERE/'data.js').write_text('const series = '+json.dumps(series,separators=(',',':'))+';\n')
