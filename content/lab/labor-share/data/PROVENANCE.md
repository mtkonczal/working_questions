# Provenance and method

## Sources

- **BEA NIPA annual flat files** (`nipadataA.txt`, `SeriesRegister.txt`, `TablesRegister.txt`) from https://apps.bea.gov/national/Release/TXT/.
  Current dollars, converted to billions. Tables 1.1.5, 1.3.5, 1.10, 1.13, 1.14, 7.4.5. Series list with codes: `R/series.R`.
- **BLS Public Data API v2**, annual averages: CPS class-of-worker counts (LNU02032192, LNU02032185, LNU02032187, LNU02032184, LNU02032188;
  thousands, not seasonally adjusted, 1948 on) and the official labor share indexes (PRS85006173 nonfarm business, PRS84006173 business,
  PRS88003173 nonfinancial corporate; 2017 = 100).
- **BLS Major Sector Productivity and Costs workbook**, November 5, 2026 release. The benchmark uses the published
  `Nonfarm business sector / All workers / Labor share / Percentage` row of the [official workbook](https://www.bls.gov/web/prod2/labor-productivity-major-sectors.xlsx).
  The Quarterly tab supplies 1947 Q1–2026 Q3, and the Annual tab supplies 1947–2025. Both are percentages of nonfarm business output.
  The importer records the workbook’s SHA-256 in `bls-share.json`.

## The labor share and its choices

Labor share = labor income / income. Compensation of employees is labor; corporate profits, rent, interest, business transfers and the
surplus of government enterprises are capital. Everything else is a choice:

| Choice | Options | Formula effect |
|---|---|---|
| Scope | whole economy (domestic); corporate; nonfinancial corporate (Table 1.14) | corporate scopes: CE / (GVA − T) |
| Proprietors' income (PI) | same split as the rest; employee pay imputed; 0%, 50%, 75% or 100% labor | CE/(D−PI); CE·(1+SE/WS)/D; (CE+s·PI)/D |
| Taxes on production less subsidies (T) | split proportionally; counted as capital | D = Y − T; D = Y |
| Housing | keep; remove housing GVA, CE, T, PI, CFC (Table 7.4.5) | |
| General government | keep; remove its GVA and CE; its CFC = GVA − CE | |
| Depreciation | gross; net of CFC (in the chosen scope) | |
| Intellectual property | capitalized (BEA); private IPP investment expensed (subtracted from Y) | |
| Total | GDP; GDI | |
| Start year | 1929, 1948, 1980, 2000 | raw change to the last year; linear and HP(100) trends also shown |

The 75% option follows Smith, Yagan, Zidar and Zwick (2019); 50% is a rule of thumb (added 2026-11-18). With the start year this gives
296 allowed combinations (net of depreciation with IPP expensed is blocked).

Karabarbounis's preferred measures are the defaults ("Total: Proprietors Same Share") and the corporate scope.

## Departures from Karabarbounis (2024)

1. **Employee-pay imputation for proprietors uses CPS counts and starts in 1948.** He uses BEA persons tables from 1929. BEA has
   discontinued Tables 6.7A–D (self-employed persons) and 6.5A–C (FTE employees) "due to budget constraints" (BEA API error 201,
   checked 2026-11-18). The ratio is unincorporated self-employed / wage and salary workers, agriculture plus nonagriculture; with
   government removed, government wage and salary workers come out of the denominator. Housing removal does not adjust the ratio.
   Its correlation with the BLS nonfarm business index, 1948–2022, is 0.95; he reports 0.96 for his series.
2. **No "government capital income" measure.** It needs the government net capital stock (fixed asset tables), not in the flat files.
3. **IPP expensing (not in his paper)** subtracts private IPP investment from GDP, following the logic of Koh, Santaeulàlia-Llopis and
   Zheng (2020). Government IPP stays capitalized; expensing it would remove government IPP depreciation, which the flat files lack.
   For the same reason, net of depreciation with IPP expensed is blocked.
4. **Data vintage.** Ours is the BEA vintage retrieved on the run date, after the 2023 comprehensive update; his may precede it.

## Check against his Table 3 (run-20261118T140534Z-3db1)

Raw change in percentage points to 2022:

| Measure | from 1929: his / ours | from 1946: his / ours |
|---|---|---|
| Total, same share | −1.0 / −1.5 | −9.1 / −9.6 |
| Excluding housing | −1.8 / −2.3 | −7.2 / −7.6 |
| Excluding government | −1.2 / −2.2 | **−14.6 / −11.9** |
| Corporate | −5.1 / −6.0 | −11.9 / −12.6 |

**Known gap:** excluding government from 1946. Our 2022 level (0.576) matches his Figure 1(d), but our 1946 level (0.695) is about 3 pp
below his post-war spike. The difference is in 1940s general-government value added. Unresolved; his replication files would settle it.
