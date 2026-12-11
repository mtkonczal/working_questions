---
name: monthly-data-writeup
description: Prepare a monthly economic data release, turn Mike's notes or tweet thread into a Working Questions briefing with matched graphics, iterate on the draft, and publish when requested. Applies to CPI, PCE, jobs, JOLTS, and other release writeups.
metadata:
  version: "0.1"
---

# Monthly Data Writeup

This is Mike's evolving release-day and editorial workflow, usable by Claude or Codex. Read the current project instructions and release materials before running anything. The working implementation takes precedence over historical plans; flag conflicts with the current request instead of silently choosing a different method.

This skill covers data intake, graphics, writeup, revision, and publication. Ordinary website design and editor maintenance are separate tasks. Do not turn a release request into a site redesign.

## Prepare the release

For a standard release-day data update (pulling new numbers and publishing graphics/Lab/questions immediately), use [update-data](../update-data/SKILL.md) first; this skill focuses on turning Mike's notes or thread into briefing prose, adjusting charts, and publishing the writeup.

Identify the collection, **reference month**, release date, and whether this is a rehearsal or a real release. A release in November may describe October or an earlier month. Read the collection README/runbook, decisions, chart inventory, source scripts, and existing story. Discover actual commands and supported inputs; never invent a PCE or JOLTS pipeline because CPI has one.

For this repository, consult [Working Questions operations](references/working-questions.md). For a collection-specific check, read the relevant subsection of [Economic checks](references/economic-checks.md).

The default execution has two distinct steps:

1. **Refresh once:** download the required inputs into a new timestamped, immutable snapshot. Capture the successful run ID from the command output. Preserve raw responses, retrieval vintage, source/series IDs, hashes, and missing-input diagnostics. Confirm the requested month is present. A failure must preserve the prior usable snapshot.
2. **Build offline:** explicitly select that run and build the full recurring graphics inventory plus the private review. Generate the full graphics page, then the curated writeup preview from the same build. Chart selection, prose, labels, windows, and baseline revisions reuse saved inputs; they do not trigger another download.

Use explicit environment variables for credentials. Never print or persist credentials. Ask only for missing information that blocks the task, after checking the relevant configuration without exposing secrets. A contact address is run configuration, not an address to hardcode into the skill.

Report missing, stale, held, and interpolated inputs honestly. Distinguish an expected absent comparison from an erroneous value. Investigate discrepancies before using affected figures. Do not disable validation merely to obtain a current-looking page, and do not silently let automatic build selection fall back to last month. A private diagnostic preview may be useful if its limitations are visible.

## Turn the thread into a working analysis

Start with Mike's supplied text and the current draft. Remove social-platform timestamps, analytics, handles, and post counters. Preserve his argument, voice, sequence, and degree of certainty. Add short descriptive subheads and place the supporting graphic immediately after the relevant claim. There is no fixed required chart count.

Check figures, horizons, populations, units, and attributions against the selected snapshot and source material. Explicitly flag substantive corrections: for example, a six-month annualized rate is not a year-over-year rate. Do not quietly change the economic argument while polishing prose. When asked for a grammar-only pass, make only local spelling, punctuation, capitalization, and sentence repairs; report a substantive issue separately.

Match each claim to the appropriate chart: item-count breadth differs from weighted-basket breadth; a nominal-wage chart does not establish purchasing power; a contribution is not a component's own inflation rate. Do not substitute a stale or merely related figure for a missing one. Conditional mechanisms and personal judgments remain conditional rather than becoming asserted findings.

Maintain two destinations: the curated briefing and **All graphics**, containing the broader eligible inventory. Adding an option to the picker/library does not require inserting it in the story. Keep alternative variants available when requested; changing the lead graphic does not remove the alternative. Follow the user's requested section placement and avoid crowding an opening with extra charts.

## Chart text and adding graphics

Read and apply [chart-text](../chart-text/SKILL.md) whenever creating or editing a chart definition, builder, or briefing carrying chart text. Locate the installed skill by name if it is not at that sibling path. Keep its instructions canonical rather than copying a competing standard here. If unavailable, say so; use the user's supplied standard if provided.

For a port, inspect the source calculation before editing. Preserve series, sample, seasonal adjustment, deflator, weights, denominator, lag convention, and annualization. Record any user-authorized departure, such as changing the cumulative baseline. A baseline is a parameter, not a title edit. Keep chart IDs stable for parameter changes that preserve the chart's meaning; distinguish materially different measures with separate IDs.

Freeze supplementary data with provenance and hashes. Build from it offline, check its reference month and compatibility with the main snapshot, and identify it in metadata. Do not label an imported source export as a fresh download. Validate against the original on identical inputs before proposing methodological improvements. Check zero at a cumulative baseline, calendar-matched horizons, missing-month behavior, and stale-input rejection where relevant.

Use neutral default chart titles and release-specific interpretation in the edition/story. Apply chart-text's one-line subtitle/caption rules (`check_chart_text()` enforces them at build). Baseline labels and interpolation disclosures must remain understandable in the page and exported graphic.

## Iterate, review, and publish

Before every edit, read the current story: Mike may be editing it in WQ at the same time. Preserve changes outside the requested scope, including chart windows and saved PNG titles. Use revision/conflict checks where available. On a new reference month, use the established rollover/archive behavior; on a same-month rebuild, keep the in-progress prose. Never copy the previous month's interpretation into a new month and imply it was reviewed.

After a change, rebuild only what changed from the saved snapshot, validate chart data and text, and confirm the briefing and full graphics page pin the intended reference month, run, and build (from the build manifest and resolver output, not a browser). Verify charts actually resolve in the editor, not only that a registry file exists. Refresh the editor's data pin without discarding unsaved text. A stale open tab is not evidence that a new chart failed to build.

Publication is an editorial action. A request to prepare, preview, or add charts is not a request to publish. When Mike explicitly says to publish, finish the authorized edits and checks, then publish through the existing exact-draft workflow without asking for the same authorization again. Refuse unresolved errors in the selected figures and surface the reason. A reviewed known data gap may remain unavailable with disclosure; it should not be converted into fabricated data or an unexplained blanket block.

After publishing, verify the reader page, full graphics page, and publication status record from the generated files on disk, not a browser. State what was actually updated. Local WQ publication is not automatically a GitHub push or hosted deployment; report that distinction and use only a deployment path authorized by the request/session.

Close with a short report: links to the editor/preview or published page, reference month, material changes, checks actually run, and any remaining limitation. Do not claim a download, render, test, visual review, publication, or deployment that did not happen.

## Evolve this skill

Version 0.1 records the November 10, 2026 CPI workflow; it is a starting point, not a frozen specification. Add confirmed practices as PCE, JOLTS, and other releases are implemented. Replace outdated commands and assumptions rather than accumulating contradictory exceptions. Keep temporary failures and exact run IDs in collection operating records, not universal rules. When maintaining copies for both agents, synchronize the skill and references and keep links relative so the folder is portable.
