# ECI legacy snapshot

Source repo: sibling `BLS_ECI_Monthly_Numbers`, HEAD `8a4963f`. Verbatim copies made 2026-11-11; sha256 in `SHA256SUMS`.
`scripts/03_healthcare.R` has uncommitted edits in the source working tree (see `ORIGINAL_GIT_STATUS_at_copy.txt`).

| File | Role |
|---|---|
| `02_ECI_analysis.R` | all chart functions: `draw_toplines_graphic_quick`, `draw_long_eci_graphic`, `seasonal_adjustment`, `draw_eci_SA_series`, `eci_versus_inflation_graph`, `compare_cpi_eci`, `draw_union`, `draw_real_wage_ribbon` |
| `bls_api.R` | the source's CPI and unemployment loader (`prep_BLS_data`); the tests stub it with the run's CPI-U |
| `theme_esp.R` | the source's plot theme |

NOT copied, because each hard-codes a personal contact address in its `getBLSFiles()` call and that address is kept out of this repository:

| File | sha256 at HEAD / working tree (copy time) |
|---|---|
| `0_ECI_monthly_analysis.R` (the entry point: `getBLSFiles("eci", ...)`, then one call per chart) | `9e9f42caace1b9ffb3bccd2eb2aa5416622979f50b22e8974ebab1c7012099a8` |
| `scripts/03_healthcare.R` (health insurance against wages, and the held ECEC charts) | `52de8ff5f5bfe8d3a1b535730401fd147fd1342bf843fc93659b2fdcc7fee560` |

The statements the port depends on are quoted in `../../INVENTORY.md`. The health chart is checked against the source's own saved values
(`datawrapper/fig1_health_vs_wages_2002.csv` in the source repo) instead of its code.

The frozen history files `../eci_long.csv` and `../sic_eci_yoy_long.csv` are byte copies of the source repo's `data/` files (hashes in
`../SHA256SUMS`). Do not source the scripts: they call `ggsave()` and the network.
