# Retired charts

Registry fragments for charts Mike retired. They are NOT in `jobs/charts/`, so `refresh.R`, `build.R`, the preview and the
library never see them. The calculation code (`jobs/R/calculations/`) and its parity tests are kept so a chart can come back.

To restore one: move its `.yml` back into `jobs/charts/` (and run the tests).

| Chart | Retired | Why |
|---|---|---|
| `jobs-tub-unemployment` | 2026-11-05 | Mike: "get rid of those two tub charts". Its 3-month-average lines break across Dec 2025 and Jan 2026 (gap-safe averages cannot be computed there) |
| `jobs-tub-laborforce` | 2026-11-05 | Same |
