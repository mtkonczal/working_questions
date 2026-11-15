# GDP legacy snapshot

The GDP source folder, `/Users/mtkonczal/Documents/R Projects/GDP`, is NOT a git repository: the working tree is the only copy, so
there is no HEAD to cite. Verbatim copies made 2026-11-11; sha256 in `SHA256SUMS`; last-modified dates of the originals below.

| File | Original modified | Role |
|---|---|---|
| `00_summary.R` | 2026-02-27 12:17 | entry point: `getNIPAFiles() %>% clean_names()`, sources the numbered scripts; sets the stale titles |
| `01_real_gdp.R` | 2026-02-27 12:17 | growth overview (three variants) and four-quarter growth |
| `02_contribute_rgdp.R` | 2026-02-19 23:53 | contributions (migrated) and growth by component (held, wrong label map) |
| `03_contribute_investment.R` | 2025-07-30 08:29 | investment components |
| `06_supply_demand_goods.R` | 2025-12-23 10:00 | durable goods price and quantity (held) |
| `8_gdp_release.r` | 2026-10-29 17:43 | fact sheet from the BEA-PCE-Inflation-Analysis repo (untracked there); its vintage guard is the model for refresh. Not a chart source. |

`CLAUDE.md` of the source folder is copied for reference. The tests evaluate the assignments of `01`, `02` and `03` (never the plotting
code) on the saved run and compare them with this collection's calculations. Do not source these files: they call `ggsave()` and
`govMacroTools`, the old name of `tidyusmacro`.
