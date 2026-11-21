"""Build the lab from a saved NIPA quarterly flat file and BEA API results.

Usage: python3 build_cards.py VINTAGE_DIR   (contains raw/ and details/)
"""
import csv
import json
import sys
from pathlib import Path

vintage = Path(sys.argv[1])
dest = Path(__file__).resolve().parents[1] / "data"
accounts = json.loads((dest / "accounts.json").read_text())
annual = {}
for name in ("benefits", "T61200D", "T70900"):
    annual[name] = json.loads((vintage / "details" / (name + ".json")).read_text())["Data"]

tables = {}
labels = {}
with (vintage / "raw/SeriesRegister.txt").open(encoding="latin1") as f:
    for r in csv.DictReader(f):
        code = r["%SeriesCode"]
        labels[code] = r["SeriesLabel"]
        for loc in r["TableId:LineNo"].split("|"):
            if ":" in loc:
                t, n = loc.split(":")
                tables[t, int(n)] = code
series = {}
with (vintage / "raw/nipadataQ.txt").open() as f:
    reader = csv.reader(f)
    next(reader)
    for code, q, value in reader:
        if q >= "2000Q1":
            series.setdefault(code, {})[q] = float(value.replace(",", ""))

def save(name, obj):
    (dest / name).write_text(json.dumps(obj, separators=(",", ":"), allow_nan=False) + "\n")

def item(t, n):
    return series[tables[t, n]]

new = {
    "financial": ("T61600D", 3), "nonfinancial": ("T61600D", 4),
    "farm": ("T20100", 10), "nonfarm": ("T20100", 11),
    "corporatecfc": ("T70500", 4), "noncorporatecfc": ("T70500", 7),
    "householdcfc": ("T70500", 18)
}
for k, (t, n) in new.items():
    code = tables[t, n]
    accounts[k] = dict(code=code, table=t, line=n, label=labels[code])
# Put every stream in the center on the same vintage and common quarter.
common = sorted(set.intersection(*(set(series[x["code"]]) for x in accounts.values())))
for x in accounts.values():
    x["values"] = {q: series[x["code"]][q] for q in common}

def check(parent, children):
    for q in common:
        residual = accounts[parent]["values"][q] - sum(accounts[k]["values"][q] for k in children)
        tolerance = 5 if parent == "proprietors" and q in ("2002Q3", "2002Q4") else 3
        assert abs(residual) <= tolerance, (parent, q, residual)

for parent, kids in {"profit":["financial","nonfinancial"], "proprietors":["farm","nonfarm"],
                     "privcfc":["corporatecfc","noncorporatecfc","householdcfc"],
                     "gdp":["c","i","g","nx"], "pay":["wages","supplements"],
                     "profit_after":["corptax","aftertax"]}.items():
    check("profit" if parent == "profit_after" else parent, kids)
for q in common:
    a = {k: x["values"][q] for k, x in accounts.items()}
    assert abs(a["gdi"] - a["pay"] - a["tax"] + a["subsidy"] - a["surplus"] - a["cfc"]) <= 3
    assert abs(a["gdp"] - a["gdi"] - a["gap"]) <= 2

def prior(q):
    y, n = map(int, q.split("Q"))
    return f"{y}Q{n-1}" if n > 1 else f"{y-1}Q4"

def change(x):
    return {q:v-x[prior(q)] for q,v in x.items() if prior(q) in x}

def ratio(x, y):
    return {q:100*x[q]/y[q] for q in x.keys() & y.keys() if y[q]}

def scaled(x, scale):
    return {q:v*scale for q,v in x.items()}

def rows(table, numbers, names=None, diff=False, scale=1):
    names = names or [labels[tables[table, n]] for n in numbers]
    return {name: scaled(change(item(table,n)) if diff else item(table,n), scale)
            for n,name in zip(numbers,names,strict=True)}

cards = {}
def card(key, title, unit, source, data, history=False, note=None):
    periods = sorted(set.intersection(*(set(x) for x in data.values())))
    assert periods, key
    q = periods[-1]
    cards[key] = dict(title=title,unit=unit,source=source,period=q,
                      rows=[[k,round(v[q],5)] for k,v in data.items()])
    if history:
        cards[key]["periods"] = periods
        cards[key]["series"] = [[round(v[q],5) for q in periods] for v in data.values()]
    if note:
        cards[key]["note"] = note

B = "$B"
growth = "pp"
def changes(key,title,t,nums,names=None,note=None):
    card(key,title,B,t,rows(t,nums,names,True,.001),note=note)

pay = rows("T11000",[3],["Wages"],True,.001) | rows("T20100",[7,8],["Pensions and insurance","Government social insurance"],True,.001)
card("paychange","What drove compensation growth?",B,"1.10 · 2.1",pay)
changes("payroll","Where did payrolls grow?","T20200B",[3,5,8],["Private goods","Private services","Government"])
goods = item("T20200B",3)
mfg = item("T20200B",4)
card("goodswages","Inside goods payrolls",B,"2.2B",{"Manufacturing":scaled(change(mfg),.001),
    "Other goods":scaled(change({q:v-mfg[q] for q,v in goods.items() if q in mfg}),.001)})
changes("industryprofits","Which industries drove profits?","T61600D",[10,14,15,28,29,30,31,32],
        ["Financial","Utilities","Manufacturing","Wholesale","Retail","Transportation","Information","Other nonfinancial"],
        "Domestic profits with inventory valuation adjustment. Industry detail excludes the capital consumption adjustment.")
changes("factoryprofits","Inside manufacturing profits","T61600D",[17,18,19,20,21,22,24,25,26,27],
        ["Fabricated metals","Machinery","Computers and electronics","Electrical equipment","Motor vehicles","Other durables","Food, beverages and tobacco","Petroleum and coal","Chemicals","Other nondurables"])
changes("financeprofits","Inside financial profits","T61600D",[11,12],["Federal Reserve banks","Other financial"])
card("shares","Pay and profits as shares of value added","%","1.14",{
    "Compensation":ratio(item("T11400",20),item("T11400",17)),
    "Before-tax profits":ratio(item("T11400",27),item("T11400",17))},True,"Domestic nonfinancial corporations.")
card("profituses","Where did domestic profits go?",B,"1.10",
     rows("T11000",[16,18,19],["Corporate income taxes","Net dividends","Retained earnings"],scale=.001),
     note="Taxes, net dividends and retained earnings sum to domestic profits from current production.")
card("retention","How much profit stayed in the business?","%","1.10",{
    "Retained share":ratio(item("T11000",19),item("T11000",17))},True,"Share of domestic after-tax profits from current production.")
card("unitprice","What moved the price of corporate output?","¢","1.15",
     rows("T11500",[2,3,7],["Unit labor costs","Unit nonlabor costs","Unit profits"],True,100),
     note="Quarterly change in cents per chained 2017 dollar of nonfinancial corporate value added.")
card("realgrowth","Did spending and income grow together?","%","1.7.1",
     rows("T10701",[1,11,12],["Real GDP","Real GDI","BEA average"]),True,"Real quarterly growth, annualized.")
card("gapshare","How far apart are the two estimates?","%","1.7.5",{
    "GDP less GDI":ratio(item("T10705",15),item("T10705",1))},True,"Percent of nominal GDP.")
gdi = item("T11000",1)
inputs = rows("T11000",[2,7,8,9,21],["Pay","Production taxes","Subsidies","Operating surplus","Depreciation"],True)
card("gdichange","What drove income growth?",growth,"1.10",{
    k:{q:(-1 if k=="Subsidies" else 1)*100*v/gdi[prior(q)] for q,v in x.items() if q in gdi and prior(q) in gdi}
    for k,x in inputs.items()},note="Contributions to nominal GDI growth from the prior quarter, unannualized.")
changes("surpluschange","What moved operating surplus?","T11000",[11,12,13,14,15,20],
        ["Net interest","Net business transfers","Proprietors","Rental income","Corporate profits","Public enterprises"])
changes("incomebyindustry","Which industries gained income?","T60100D",[4,5,6,7,8,11,12,13,14,15,16,17,18,19,20],
        note="Domestic industry income includes labor income and excludes the capital consumption adjustment.")
changes("selfemployment","What changed for proprietors?","T20100",[10,11],["Farm","Nonfarm"])
card("rentaladjust","How does depreciation affect rental income?",B,"1.12",
     rows("T11200",[39,40,38],["Before adjustment","Capital consumption adjustment","Adjusted rental income"],scale=.001),
     note="Levels at annual rates. The first two rows sum to adjusted rental income.")
changes("taxchange","Which production taxes changed?","U30500",[15,4,20,38],
        ["Customs duties","Federal excises","State and local general sales","Property taxes"],"Selected taxes. Sales taxes exclude excises.")
changes("subsidies","Which subsidies changed?","U31300",[3,4,5,6,7,8],
        ["Federal agriculture","Federal housing","Federal maritime","Federal air carriers","Other federal","State and local"])
changes("surplustaxes","Taxes and subsidies","T11000",[7,8],["Taxes on production and imports","Subsidies paid"],"A rise in subsidies reduces net production taxes.")
for asset,first in [("Structures",13),("Equipment",16),("Intellectual property",19)]:
    card("asset"+str(first),asset,B,"5.2.5",rows("T50205",list(range(first,first+3)),["Gross investment","Depreciation","Net investment"],scale=.001),
         note="Private nonresidential fixed investment, levels at annual rates.")
card("netinvestment","Investment after depreciation",B,"5.2.5",rows("T50205",[15,18,21],["Structures","Equipment","Intellectual property"],scale=.001),
     note="Private nonresidential net investment, levels at annual rates.")
card("national","Income across borders",B,"1.7.5",rows("T10705",[26,2,3,28],["Domestic income","Receipts from abroad","Payments abroad","National income"],scale=.001),
     note="GNI equals GDI plus receipts less payments. Levels at annual rates.")
dpi = rows("T20100",[2,9,12,13,16,25,26],["Compensation","Proprietors","Rent","Asset income","Transfers","Social contributions","Personal taxes"],True,.001)
for k in ("Social contributions","Personal taxes"):
    dpi[k] = scaled(dpi[k],-1)
card("household","What changed disposable income?",B,"2.1",dpi)
card("realperson","Purchasing power per person","$","2.1",rows("T20100",[39],["Real disposable income"]),True,
     "Chained 2017 dollars per person, annual rate.")
card("spending","Which spending drove real GDP growth?",growth,"1.1.2",
     rows("T10102",[2,7,15,22],["Consumption","Investment","Net exports","Government"]),
     note="Percentage-point contributions to annualized real GDP growth.")
def api(name):
    return json.loads((vintage / "details" / (name+".json")).read_text())
def num(r):
    return float(r["DataValue"].replace(",",""))
for key,tab,title,lines in [
    ("annualbenefits","benefits","What benefits do employers fund?",[4,12,18,21,25]),
    ("annualrent","T70900","Where does rental income come from?",[3,6,7,9,12,13]),
    ("annualprop","T61200D","Nonfarm proprietors by industry",[2,3,4,5,6,9,10,11,12,13,16,22,25,28])]:
    data={r["LineDescription"]:{r["TimePeriod"]:num(r)/1000} for r in annual[tab] if int(r["LineNumber"]) in lines}
    card(key,title,B,"7.8" if tab=="benefits" else tab,data,note="Annual current dollars, billions.")
def regional(tab):
    return {(int(r["Code"].split("-")[1]),r["TimePeriod"]):num(r) for r in api(tab)["Data"]}
comp,wage=regional("SQINC6N"),regional("SQINC7N")
sector = {}
for r in api("SQINC6N")["Data"]:
    n = int(r["Code"].split("-")[1])
    if n not in range(100,2001,100) and n != 81: continue
    q = r["TimePeriod"]
    k = "Farm" if n == 81 else r["Description"].strip()
    sector.setdefault(k,{})[q] = 100*(1-wage[n,q]/comp[n,q])
card("industrybenefits","Benefits as a share of industry pay","%","Regional SQINC6N · SQINC7N",sector,
     note="U.S. employer supplements as a share of compensation, by place of work.")
out={}
for r in api("output_contributions")[0]["Data"]:
    if r["Industry"] in "11 21 22 23 31G 42 44RT 48TW 51 52 53 54 55 56 61 62 71 72 81 G".split():
        q = r["Year"]+"Q"+str(["I","II","III","IV"].index(r["Quarter"])+1)
        out.setdefault(r["IndustrYDescription"],{})[q]=num(r)
card("industryoutput","Which industries drove real GDP growth?",growth,"GDP by Industry 13",out,
     note="Percentage-point contributions to annualized real GDP growth.")
industry_lines=[3,6,10,11,12,34,37,38,47,52,58,61,65,66,69,70,74,77,80]
for key,tab,title in [("annualtax","T61800D","Corporate income taxes by industry"),
                      ("annualdiv","T62000D","Net dividends by industry"),
                      ("annualretain","T62100D","Retained profits by industry")]:
    entries=[r for r in api(tab)["Data"] if int(r["LineNumber"]) in industry_lines]
    assert set(int(r["LineNumber"]) for r in entries)==set(industry_lines)
    card(key,title,B,tab,{r["LineDescription"]:{r["TimePeriod"]:num(r)/1000} for r in entries},
         note="Annual current dollars, domestic industries. Figures follow the unadjusted corporate accounts.")
card("profitadjust","From reported to current-production profits",B,"1.14",
     rows("T11400",[32,35,36,11],["Before adjustments","Inventory valuation","Capital consumption","Adjusted domestic profits"],scale=.001),
     note="Domestic before-tax profit levels at annual rates.")
card("saving","What makes up net private saving?",B,"5.1",
     rows("T50100",[4,8],["Domestic business","Households and institutions"],scale=.001),
     note="Levels at annual rates.")
for key,title,nums,names in [
    ("goodsdemand","Which goods drove growth?",[5,6,7,8,10,11,12,13],None),
    ("servicesdemand","Which services drove growth?",[16,17,18,19,20,21,22,23],None),
    ("assetgrowth","Which investments drove growth?",[29,30,37,41,42],
     ["Structures","Equipment","Intellectual property","Residential","Inventories"]),
    ("ipgrowth","What drove intellectual property investment?",[38,39,40],["Software","Research and development","Artistic originals"]),
    ("tradegrowth","How did trade affect growth?",[47,48,50,51],["Goods exports","Services exports","Goods imports","Services imports"])]:
    card(key,title,growth,"1.5.2",rows("T10502",nums,names),note="Percentage-point contributions to annualized real GDP growth.")
changes("foreignprofits","How did overseas profits change?","T61600D",[6,7,5],
        ["Receipts from abroad","Payments abroad","Net rest-of-world profits"],"Net receipts bridge domestic and national profits.")

save("accounts.json", accounts)
save("cards.json", cards)
print(len(accounts), "accounts through",common[-1], "and",len(cards),"card datasets")
