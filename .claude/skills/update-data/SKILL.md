---
name: update-data
description: Release-day data update for Working Questions. Mike names a scheduled release ("jobs", "CPI", "JOLTS", "PCE", "GDP", "ECI", "productivity", "IPUMS", or the "month-end" sweep of third-party inputs) and the agent runs scripts/release.sh, which pulls the new numbers, builds every graphic and its downstream collections, publishes immediately with no draft step (briefing, All graphics, homepage date, Lab pieces, stale questions), commits and pushes, and writes a handoff for the text pass. The agent then checks the headline figures and reports. Use for "update jobs", "update the CPI numbers", "update IPUMS", "new numbers are out", "run the jobs numbers", or a bare release name on release day. Briefing prose is a separate later step (monthly-data-writeup), except GDP, whose standing writeup is updated as part of the release.
metadata:
  version: "0.4"
---

# Update data

Mike names the release, often right around release time. Do not ask what to run: this file says. Identical copies live in `.agents/skills/update-data/` and `.claude/skills/update-data/`; edit both together.

The goal is one connected flow: pull the new data, publish every graphic/Lab/question update immediately with **no draft step**, and **commit and push right away** (git rollback is the safety net). `scripts/release.sh` does all of that in one command; `collections/dependencies.yml` says what each release feeds. Writing the briefing prose is separate (`monthly-data-writeup`), except for GDP: its standing writeup is updated in the same session (section 5).

Run everything from `/Users/mtkonczal/Documents/GitHub/working_questions`. Credentials live in `~/.Renviron`; the CLI loads them automatically. Never print them.

## 1. Pin the release

Run `python3 -m editor status` and `TZ=America/New_York date` to see what is currently published and confirm today's date.

| Say | Collection | Period | Extra flags | Posts (ET) | Lab piece (auto) | Downstream rebuilt (auto) |
|---|---|---|---|---|---|---|
| jobs | `jobs` | previous month, `YYYY-MM` | `--release-date YYYY-MM-DD` | 8:30 | `labor-market` | labormarket, aieffects |
| cpi | `cpi` | previous month, `YYYY-MM` | — | 8:30 | `inflation-distribution` | inflation, affordability, wageprices, labormarket |
| pce | `pce` | previous month, `YYYY-MM` | — | 8:30 | `inflation-distribution` | inflation, affordability, wageprices |
| jolts | `jolts` | two months back, `YYYY-MM` | — | 10:00 | none | none |
| eci | `eci` | quarter, `YYYY-Qn` | — | 8:30 | none | inflation, wageprices, labormarket |
| gdp | `gdp` | quarter, `YYYY-Qn` | `--estimate advance\|second\|third` | 8:30 | none | none |
| productivity | `productivity` | quarter, `YYYY-Qn` | `--estimate preliminary\|revised` | 8:30 | none | none |
| ipums | `ipums` | previous month, `YYYY-MM` | — | a few days after jobs (when IPUMS posts CPS) | `ai-occupations` | aieffects, deportations |
| month-end | `month-end` | current month, `YYYY-MM` | — | PCE afternoon or a few days after | none | affordability |

- Confirm the reference month against `calendar/` if anything looks ambiguous. Never pull a reference month older than the currently published month.
- `month-end` is the sweep of third-party monthly inputs: FRED (Fed funds, unemployment, NROU, productivity, Dallas trimmed mean), Cleveland, Atlanta, SF Fed and NY Fed measures, the BLS electricity price and median house price, and the Michigan survey. It rebuilds inflation (primary) and affordability, refreshes stale questions, and commits the new input files with the pages. Run it on PCE afternoon or a few days after; it is safe to re-run, since an unchanged source saves nothing. Its handoff also lists hand-updated annual inputs and marks any not touched in 330 days as DUE: tell Mike which are due.
- Never pass `--rehearsal` on a real release day. (A rehearsal must target the already-published period; `release.sh` refuses a newer one.)

## 2. Pull, build, publish, commit and push (one command)

Run it with `run_in_background` and wait for the exit notification (do not poll): the agency wait alone can use the full `--wait-timeout`, so a run can pass the 10-minute foreground limit. Keep the Mac awake and the lid open; a sleeping Mac pauses the release.

```bash
scripts/release.sh <collection> <period> --wait-timeout 600
```

Add `--release-date <YYYY-MM-DD>` for `jobs`, `--estimate advance|second|third` for `gdp`, or `--estimate preliminary|revised` for `productivity`. Examples: `scripts/release.sh cpi 2026-11 --wait-timeout 600`, `scripts/release.sh gdp 2026-Q3 --estimate second --wait-timeout 600`. GDP goes out as charts only at first, at every estimate, because the old text quotes superseded numbers; the text is archived and kept in the working `story.md`. **A GDP release is not finished until section 5 is done.** (`--charts-only` does the same for a same-month re-release of any other page.)

In order, every step timed in the log:
1. **Refresh.** The refresh script polls the agency (capped backoff, up to `--wait-timeout` seconds, default 300) until the month is posted, including the 8:30–8:32 BLS stagger. A GDP second or third estimate also waits for a BEA file modified after 08:25 today, and stops if the download is identical to the earlier estimate's. A productivity revised estimate waits until a headline value for the quarter differs from the saved preliminary run.
2. **Build** the charts offline and write `collections/<collection>/work/latest.txt`.
3. **Publish the briefing first** (rollover, then `publish-graphics`), so no downstream failure can hold it back. On a same-month re-run (GDP second or third estimate), it republishes that edition's existing text with the new build (GDP: charts only until section 5).
4. **Lab pieces** fed by the release are updated and published.
5. **Downstream builds** from `collections/dependencies.yml` (inflation, affordability, wageprices, labormarket, aieffects, deportations). A failure is a warning, not a stop: questions keep that collection's last-good build. Then `questions refresh --all-stale`.
6. **Verify**: every new build passes `collections/_shared/scripts/resolve.R`, and published HTML references only assets on disk.
7. **Handoff**: `work/release_handoff/<collection>-<period>[-<estimate>].md` lists the IDs, every chart's latest observation, the stories to review, step timings and warnings.
8. **Commit and push** only the release paths (`public/`, `content/questions/`, `content/releases/<collection>/`, the Lab data), as `Release: <collection> <period> (graphics)`.

Exit codes: `0` done. `1` a step failed or warned (read the handoff). `2` bad arguments, missing key, or a refusal. `3` another release holds `work/release.lock`. `4` the branch is behind origin: tell Mike, do not pull or rebase on your own. `75` the agency had not posted before the timeout: re-run the same command.

If release paths were already dirty before the run, `release.sh` publishes but does not commit (exit 1, named in the handoff). Report which paths were dirty and ask Mike how to commit; do not stage his unrelated work.

If a chart in the story is `PENDING`, `HELD`, or unavailable, `publish-graphics` refuses to publish and says why. Fix the cause; do not delete the chart to force a publish.

If `scripts/release.sh` itself is broken (a code error, not a data problem), the older `python3 -m editor release <collection> <YYYY-MM> --wait --skip-preview` still works. It skips the inflation and affordability builds and writes no handoff; commit by hand as in section 4.

### Jobs Pass 2 (background flat files)

Right after `jobs` Pass 1 finishes, start Pass 2 in the background (3–10 min for CES flat files):

```bash
collections/jobs/scripts/release_flatfiles.sh <YYYY-MM>
```

Pass 1 (`release.sh`) has already committed and pushed; do **not** wait for Pass 2. When Pass 2 completes, it builds `immigration` (verifying `CROSS-CHECK PASSED`), rebuilds `content/lab/ces-industry-explorer/data/ces_explorer.json` (reusing the Pass 2 CES flat-file RDS or falling back to `--refresh`) and republishes `ces-industry-explorer` when `status: published`, and automatically runs `python3 -m editor questions refresh --all-stale`. Commit and push those updated question and Lab files as a second commit once notified (do not poll).

### IPUMS specifics

- **Credentials & runtime:** Requires `IPUMS_API_KEY` and `BLS_KEY` in `~/.Renviron`. `collections/ipums/scripts/refresh.R` submits and downloads two IPUMS CPS extracts (Extract A 1989+, Extract B 2011+) plus 7 auxiliary BLS series and collapses them in chunks. Expect 5–15 minutes depending on the IPUMS queue; always run `scripts/release.sh ipums YYYY-MM --wait-timeout 600` in the background. If IPUMS has not posted `cpsYYYY_MMb` yet, `refresh.R` cleans its staging dir and exits `75` before submitting any extract.
- **Raw microdata retention (keep latest only):** Extract numbers and downloads stage in `collections/ipums/work/extract_cache/<YYYY-MM>/` so interrupted pulls resume without re-submitting, then clone into the immutable run under `collections/ipums/data/runs/`. Once verification passes on a clean non-rehearsal run, `release.sh` automatically runs `Rscript collections/ipums/scripts/prune_raw.R` (step 6b) to delete `work/extract_cache/*` and strip raw `raw/extract_*/*.dat.gz` files (~1.5 GB/month) from all older runs while preserving their collapsed CSV tables, DDI XML codebooks, and valid `SHA256SUMS` (and keeping the latest run's raw extracts intact for `ai-occupations`). If a run warned and skipped automatic cleanup, run `Rscript collections/ipums/scripts/prune_raw.R` after fixing the warning so only the latest raw IPUMS extract remains on disk. Never delete the collapsed run folders in `collections/ipums/data/runs/`.
- **What updates automatically:** All 25 IPUMS charts (`ipums-telework-by-age` stays frozen annual; `ipums-job-finding-by-nativity` and `dep-job-finding` lag 1 month because they track month-to-month flows; `ipums-linked-wage-growth` has a legitimate gap at `2026-10` from the missing October 2025 CPS), `content/lab/ai-occupations` (rerunning all five AI exposure regression ladders—Consensus PCA, Anthropic AEI, Eloundou, Copilot, Felten—and OpenAI transition tiers from Extract B), downstream `aieffects` and `deportations`, and stale questions (`ai-effects`, `immigration-jobs`, `deportations-native-workers`).
- **Prose sync after IPUMS:** Because `ai-effects`, `immigration-jobs`, and `deportations-native-workers` cite specific IPUMS numbers, regression slopes, and months in their text—and `releases/ipums` rolls over to charts-only—flag any prose mismatches from the handoff's "Prose to review" list in your report. If Mike asks for the surgical prose pass (`monthly-data-writeup`), edit the `story.md` files and publish them via `editor.service.publish()` (not `questions refresh`, which carries the prior frozen snapshot's text forward unchanged). Run `Rscript collections/ipums/tests/run_tests.R` if any IPUMS code changed.

## 3. Check the data (no browser check needed)

Verify data presence and freshness from the handoff and the build report. Do **not** open browser pages to inspect visual layout:
- Confirm all expected charts built (zero unexpected `PENDING`/`HELD` charts), Lab updated (if applicable), downstream builds succeeded, no questions were `REFUSED`, and no asset links are missing. The handoff has all of this.
- Read the headline figures from `collections/<collection>/work/builds/<build>/report.md` and the build log. For `jobs`, pull payroll change, prior-two-month revision, unrounded unemployment rate, prime-age EPOP and LFPR, AHE growth (1-, 3-, and 6-month annualized), diffusion index, and Sahm. For `ipums`, pull the young-graduate relative ratio and pooled unemployment rates, age-22 residual, mothers' participation, foreign-born share in construction, native-born real/nominal wage percentiles, job-finding rate (1-month lag), `deportations` education unemployment and state OLS slopes, and `ai-occupations` PCA and AEI fixed-effects slopes (plus Office & Administrative Support Major 43 sensitivity and OpenAI transition tiers).
- State clearly that numbers were not verified against the agency release unless you actually checked them.

## 4. Commit and push

Naming the release is authorization to commit and push. `release.sh` does it (section 2, step 8). Commit by hand only for Jobs Pass 2 or the fallback command:

1. Run `git status` first so unrelated dirty work is not swept in.
2. Stage the release-touched files under `content/` and `public/`:
   - `content/releases/<collection>/`
   - `public/releases/`, `public/assets/`, `public/index.html`
   - `content/lab/<slug>/data/`, `public/lab/` (if a Lab piece updated)
   - `content/questions/`, `public/questions/` (if questions refreshed)
   - Never force-add gitignored `collections/*/data/runs/` or `collections/*/work/`.
3. Commit with `Jobs <Month YYYY> Pass 2 (flat files)` for the follow-up (or `<Name> <Month YYYY> data update` for the fallback) and push to `origin main`.

## 5. Update the standing writeup (GDP)

Pages marked `evolving: true` in `editor/pages.yml` (GDP) keep one writeup that evolves with each estimate and quarter. Mike's standing instruction: update the numbers, touch up the analysis, never lose the text. The handoff says **WRITEUP PENDING** until it is done. Do it right after the release, without asking:

1. Read `content/releases/gdp/story.md` as it is now (Mike may have edited it). Do not start over, and never publish an older copy over his edits.
2. Check every sentence with a number or a claim against the new build: `content/releases/gdp/<YYYY-MM>/build/charts/<id>/{data.csv,metadata.json}`. Numbers not in a chart (final sales by estimate, software spending and prices) come from the runs in `collections/gdp/data/runs/` (`gdp_tables.csv.gz`, `raw/nipadataQ.txt`). Compare with the previous estimate's run.
3. Change the numbers, then the sentences the data no longer support: signs, "led by", "all of", what drove the revision. A second or third estimate compares with the estimate before it. A new quarter's advance estimate has no revisions, so rewrite the revision paragraphs around the quarter's growth and check that the revision charts still build. Keep the structure, definitions, method notes, caveats and Mike's voice. Leave sentences that still hold alone. Follow `anti-slop` and `~/.claude/guides/voice.md`.
4. `python3 -m editor publish-text --page gdp`. It refuses text unchanged from an earlier release; use `--reviewed-unchanged` only after step 2 found nothing to change.
5. Commit `content/releases/gdp` and `public/` as `GDP: update writeup to the <estimate> estimate` and push.
6. In the report, list the sentences whose meaning changed, not just their numbers, so Mike can check them.

Every replaced version is kept in `content/releases/gdp/archive/`. Never delete from it.

## 6. Report (short)

1. **Run & build:** IDs, status, chart count (built vs pending/held), downstream builds, how long the wait took, and the handoff path.
2. **Headline numbers:** compact list from `report.md` (marked unverified against the agency release unless checked).
3. **Live & pushed:** commit hash and what updated (briefing, All graphics, homepage, Lab, questions).
4. **Warnings:** every warning in the handoff (NSA revisions, pending/held charts, Lab or downstream failure, refused questions, uncommitted dirty paths), and Jobs Pass 2 running in background.
5. **Next:** briefing prose for other pages (`monthly-data-writeup` / `python3 -m editor --open <collection>`), working from the handoff's "Prose to review" list.

Never claim a check, build, or push that did not happen. If a step failed, report which one and its exact retry command.
