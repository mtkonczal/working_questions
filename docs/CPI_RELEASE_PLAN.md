> Paths in this document predate the November 2026 restructure (`collections/`, `public/`, `content/releases/`); see the root `README.md` for the current layout.

# CPI release plan

November 9, 2026. Implementation plan for an editable CPI briefing, a private release review, and a separate full graphics page in Working Questions.

## Release sequence

1. **September rehearsal, November 9.** Request the September 2026 reference month explicitly. Save the retrieval time as November 9 and identify the run as a rehearsal. Build the review, write-up preview, and full graphics preview from the same local data. Publication is a separate editorial decision.
2. **October release, November 10.** Start the refresh manually when Mike runs the command or asks for it. Check that each required input contains October. Record a new vintage and preserve September. There is no scheduled job.
3. **Editorial rollover.** Carry forward the previous edition’s section order and selected figure IDs. Populate the review with the new month’s results. Start the assessment and editorial captions blank. Preserve in-progress prose on subsequent builds of that edition. Publication uses the reviewed build for both pages.

## Implementation order

### 1. Inventory and reproduce the recurring charts

Use the sibling BLS-CPI-Inflation-Analysis repository as the empirical baseline. Start with `0_run_analysis.R`, follow its sourced scripts, and include standalone figures routinely consulted on release day. Record the original script, series IDs, basket and denominator, seasonal adjustment, horizon, units, and applicable weight or effect column per figure. Reproduce the existing values on identical inputs before changing a specification. Bring any proposed methodological change to Mike.

Include both the three-part core onion and the five-part headline onion, core momentum over three and six months, weighted breadth, and the recurring category breakdowns. Label each onion’s denominator. Inventory occasional and seasonal work separately so, for example, a January diagnostic does not become a September requirement. Replace stale month-specific editorial titles with neutral defaults that work every month.

### 2. Save one complete local snapshot per refresh

Mirror the jobs split between refresh, build, and preview under a proposed `cpi/` directory. Keep `cpi/data/runs/` gitignored and included in local backups. Each immutable run should contain the raw BLS files used, including indexes, series and item metadata, and `cu.aspect`; the release tables used for checks; the joined weighted CPI table; and a manifest with reference month, retrieval time, source filenames and URLs, hashes, and package version. Keep a small manifest or manifest reference with the edition in Git so a published page can be traced to its snapshot.

Use the existing `tidyusmacro::getBLSFiles("cpi", email)` weighting logic. It already returns `weight`, `weight_12mo`, `effect_1m`, and `effect_12m`. Resolve raw-file retention when implementing refresh: the existing downloader reads temporary files, so save their bytes during the same fetch. Verify the saved weighted table reloads independently of the package’s temporary paths. Re-running charts, reviewing figures, and editing prose all use a specified snapshot offline. Only an explicit refresh contacts BLS. An incomplete download must not replace a usable snapshot.

### 3. Build the private release review

Show headline and core monthly changes (SA), 12-month changes (NSA) where available, three- and six-month annualized momentum, component effects in percentage points, and weighted breadth with its basket denominator. Show the reference month, snapshot ID, changes from the previous release, and missing or stale inputs alongside the affected results.

Reuse the original repo’s `scripts/01c_replicate_bls_tables.R` checks against BLS Tables 6 and 7. Check that all-items relative importance is 100 and report component coverage. Apply the observation-month weight directly to analyses that require it. Use published effects for published contributions. Preserve the original rules for custom baskets. Match horizons by calendar month. Specifically test affected October 2026 year-over-year comparisons with an absent October 2025 denominator. Report those as unavailable. If a weighted input is stale, identify affected figures and prevent them from appearing current. Partial-build behavior can be settled during rehearsal if encountered.

### 4. Connect the briefing and full graphics page

Register the CPI collection and briefing in `editor/pages.yml`, using the jobs adapter, edition model, and preview/publish workflow as references. The briefing contains Mike’s assessment, chosen figures, and captions. Link it to **All CPI graphics**, a separate page containing the full recurring chart inventory, including figures omitted from the write-up. Both pages use the same build ID. The private review provides reconciliation results and chart availability before publication.

### 5. Accept the September rehearsal

- Compare headline and core and the component effects to the September release at the published precision. Explain discrepancies before using the affected figures.
- Account for every recurring figure in the inventory. Check units, dates, titles, basket coverage, and source-script parity.
- Rebuild offline from the saved September run. Confirm identical chart data and weights, with no retrieval attempted.
- Select figures, edit sample prose and captions, and preview both pages. Confirm that rebuilding preserves the editorial edits and that figures match across pages.
- Time refresh and offline build separately. Record the tested manual October command and the September run ID in the release runbook.

The proposed September acceptance point is a reviewed local preview. Mike decides whether to publish it. October begins only on his instruction.
