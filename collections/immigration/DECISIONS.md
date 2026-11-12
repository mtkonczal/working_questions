# Decisions carried over from the two blog posts

Source: `blogs_2026_04_noncitizens_by_industry` (April post) and `blogs_2026_05_tracking_noncitizen_jobs` (May post), both read 2026-11-11.
Each item changes what a chart means. Change none without flagging it to Mike.

1. **Non-citizen share, not foreign-born** (confirmed 2026-11-11). Chart text says "non-citizen share". The foreign-born column is not loaded.
2. **Quintiles are unweighted** cuts across the 249 industries: `quantile(share, c(.2,.4,.6,.8))`, type 7, a share equal to a break goes to the lower group.
   Result: 50 / 51 / 48 / 50 / 50 industries. Employment is not used to cut.
3. **Latest full month** = newest month with at least 240 of the 249 industries reporting. Detailed industries lag the headline, so this can be older than the
   newest jobs-report month (today: newest CES month 2026-06 in the May cache, latest full month 2026-05). Charts say "through <latest full month>".
4. **Industry universe** = the 249 CES diffusion industries that matched an ACS code. Joins use industry code AND name, as in the posts.
5. **Periods (May post):** Dec 2024 to Sep 2025 against Oct 2025 to the latest full month. Government and total private use the aggregates, which run to the newest month.
6. **Wage charts** use production and nonsupervisory hourly earnings (data type 08), employment-weighted within each quintile, capped at the newest month with at
   least 150 industries reporting; all-employee wages cap at 190. Employment weights are CES employment of the same month.
7. **Scatter fit** is unweighted OLS over all 249 rows, as ggplot's `geom_smooth(method = "lm")` in both posts.
8. **The shares file's `value` column is never used** (stale CES employment). See `support/PROVENANCE.md`.

## Prose claims in the posts that do not reproduce on the May-vintage data (fact-check before reusing them in a Phase 3 story)

Computed from the May repo's cache (latest full month 2026-05), `tests/run_tests.R` exercises the arithmetic:
- April: "Q5 jobs have surged since October while jobs in Q1 are actually falling." Average monthly gain since Oct 2025 (7 months): Q1 +25.3K, Q5 +30.9K. Q1 is not falling here.
- May: "Q5 is the only quintile that clearly improved between periods." Q4 improved too (-5.0K to +10.9K, +15.8K) against Q5's +33.8K (-11.5K to +22.3K).
- May: professional and business services "-14K to +13K" and construction "roughly flat to +11K" are within 1 to 2K of this vintage (-13.9K to +14.0K; -1.3K to +8.5K).
- April: "Q5 pay about $32 an hour versus $43 in Q1" is not verified (wage caches are a newer vintage).
