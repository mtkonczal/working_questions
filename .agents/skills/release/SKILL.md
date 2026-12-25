---
name: release
description: Run a data release for Working Questions from new numbers to the museum. Use when Mike names a release ("jobs", "CPI", "JOLTS", "PCE", "GDP", "ECI", "productivity", "IPUMS", "month-end"), says "new numbers are out" or "update jobs", asks to update, rewrite or publish a release writeup, or hands over notes or a thread to turn into one. Charts go up on this Mac first, the standing writeup is updated to the new data, the site is pushed, then the museum is updated.
metadata:
  version: "1.0"
---

# Release

Three stages: **charts on this Mac**, **text and push**, **museum**. Mike reads the charts locally while you update the text. Naming the release authorizes stages 1 and 2 to push, and stage 3 for rooms he has approved. Do not ask what to run.

The writeup is a standing text. Every release starts from the last one and changes it to fit the new data. It is never wiped and never started over.

Run everything from the repository root. Credentials are in `~/.Renviron` and load by themselves; never print them. This skill has identical copies in `.claude/skills/release/` and `.agents/skills/release/`; edit both.

## Which release

| Say | Period | Extra flags | Posts (ET) |
|---|---|---|---|
| jobs | last month, `YYYY-MM` | `--release-date YYYY-MM-DD` | 8:30 |
| cpi, pce | last month | | 8:30 |
| jolts | two months back | | 10:00 |
| eci | quarter, `YYYY-Qn` | | 8:30 |
| gdp | quarter | `--estimate advance\|second\|third` | 8:30 |
| productivity | quarter | `--estimate preliminary\|revised` | 8:30 |
| ipums | last month | | a few days after jobs |
| month-end | this month | | PCE afternoon or later |

Check the date with `TZ=America/New_York date` and what is published with `python3 -m editor status`. If the period is unclear, look in `public/calendar/`. What each release feeds is in `collections/dependencies.yml`.

Before starting, run `git status --short`. Uncommitted changes under `public/`, `content/releases/<collection>/` or `content/lab/` will block the push later, so tell Mike now. Do not commit or discard his work.

## Stage 1: charts on this Mac

Run in the background and wait for the exit notice. The Mac must stay awake with the lid open.

```bash
scripts/release.sh <collection> <period> --wait-timeout 600
```

It waits for the agency, builds, writes a charts-only page to `public/`, opens it, then updates Lab pieces, downstream builds and question charts. Nothing is pushed. As soon as it exits, do two things:

1. Start `scripts/release.sh fallback` in the background. If the text is not out 20 minutes after the charts were ready, it pushes the charts alone. It will not push past a data problem.
2. Tell Mike in one line that the charts are ready, with a link to `public/releases/<collection>/index.html` and the main numbers from the new build.

Exit codes: `0` done. `1` a step failed: read `work/release_handoff/<key>.md`, fix it, rerun. `2` bad arguments or a refusal. `3` another release is running. `4` behind origin: tell Mike, do not pull on your own. `75` not posted yet: rerun the same command.

`month-end` has no writeup, so this one command also pushes. It refuses to start while another release is waiting to go out. Its handoff marks hand-updated annual inputs that are DUE; pass those on.

## Stage 2: the text

1. **Read `content/releases/<collection>/story.md` as it is now.** Mike may have edited it. Work from that file only.
2. **Run `scripts/release.sh check <collection>`.** It lists every number: `latest`, `dated` and `source` match the data. `OLD` matches an earlier period: update it if it is a leftover, keep it if you mean the comparison. `STALE` and `UNKNOWN` match nothing current and need fixing. It reads numbers only, so an old sentence with no number in it is yours to notice. It also lists question pages whose text still quotes old data.
3. **Read the new data and think, then edit.** Take values from `collections/<collection>/work/builds/<build>/charts/<id>/{data.csv,metadata.json}`, never from memory or a news story. Mike's text is the anchor: an analysis he already made. Work out what the new month does to it, and change what needs changing: numbers, directions, "led by", "highest since", "held steady", comparisons, and headings that no longer describe the month. A number can be right in a sentence that is now false, and the checker cannot see that. Use your judgment. There are no thresholds or trigger words, and a big number is not a reason to stop.
4. **Edit locally.** Keep the structure, definitions, caveats, order and Mike's voice, and leave alone what still holds. If the month breaks one of his arguments, make a careful first pass at the new version, publish it, and tell him what changed and why. He is reading at the same time and will step in if the news is huge. Follow `anti-slop` and `~/.claude/guides/voice.md`. The units and universe traps for each release are in [economic-checks.md](references/economic-checks.md).
5. **Update the listed question pages** in `content/questions/<slug>/story.md`, numbers and the sentences around them only. If the new data break the page's argument, tell Mike. If the check says a draft had unpublished edits, leave it and tell Mike.
6. **Have a second AI read it.** Start a fresh agent with the old text, the new text and the build folder, not your reasoning. Ask whether every sentence and heading is true of the new data, naming the chart and values it relied on, and whether you missed the story of the month. Fix what it gets right. If the two of you still read the month differently, use your best reading and tell Mike about the disagreement.
7. **Finish.**

```bash
scripts/release.sh finish <collection>
```

It checks again, publishes the text, commits only this release's files and pushes. If PCE and GDP are both open, the push waits until both are finished.

**A number no chart shows** goes in `content/releases/<collection>/number-sources.yml`: a calculation (`chart`, `column`, optional `minus`) that is redone every release, or a `note` naming the source for a constant. Copy the format in the jobs file. Do not write a note just to get past the check.

**Exit 6**: a number is wrong or unsourced. Fix it and rerun; approval does not skip this. If only `OLD` numbers are left and each is a comparison you mean, add `--old-numbers-meant`.

**Exit 7**: the data are broken: a step or a chart failed. Fix the cause and rerun stage 1. If it cannot be fixed, tell Mike what failed and what it touches; after he says yes, rerun with `--approved "his words"`. Approval covers only the reasons he saw. Never write an `--approved` he did not give. Nothing about the news itself stops a release.

If every sentence was checked and none needed a change, add `--reviewed-unchanged`.

### Release specifics

- **GDP, advance estimate.** There is no earlier estimate to compare with, so the six revision charts do not exist. Take their `{{chart}}` lines and the revision paragraphs out of `story.md` and write about the quarter's growth. At the second estimate, bring that section back from `content/releases/gdp/archive/` and update it. Second and third estimates compare with the estimate before.
- **Jobs, Pass 2.** Once `finish` has pushed, run `collections/jobs/scripts/release_flatfiles.sh <YYYY-MM>` in the background (3 to 10 minutes). It builds `immigration`, the industry explorer and their question pages. Confirm `CROSS-CHECK PASSED`, then commit the changed files under `content/questions/`, `content/lab/ces-industry-explorer/` and `public/` as `Jobs <Month YYYY> Pass 2 (flat files)` and push. Do not start it before the push.
- **IPUMS.** Takes 5 to 15 minutes in the IPUMS queue; exit 75 means the month is not posted. Job-finding charts lag one month, and telework is annual. It feeds the `ai-effects`, `immigration-jobs` and `deportations-native-workers` pages, whose text quotes regression slopes: check those by hand. It has no museum room. The pipeline prunes old raw extracts itself.
- **PCE** has no writeup yet. Its charts go out alone until Mike writes one or asks for a draft.

### When Mike sends notes or a thread

Turn them into the writeup in his words: strip handles and timestamps, add short subheads, put each chart right after its claim. Check every figure, horizon and unit against the build and flag what does not match instead of quietly changing the argument. If the release is still open, use `finish`. If it is already live, edit `story.md` and run `python3 -m editor publish-text --page <collection>`, then show him the page and ask before committing. For new or changed charts use the `chart-text` skill.

## Stage 3: the museum

After `finish` says it pushed:

```bash
scripts/release.sh museum <collection>
```

It copies the live edition's data into the room in `../museum-release`, runs the museum's tests and build, commits, pushes and waits until museum.workingmacro.org shows it. It changes data only, never the display. Do not touch the `../museum` checkout; it belongs to other work.

**Exit 7** means the room is waiting for Mike: either this is its first automatic update, or the chart style changed. Say which. After his yes, rerun with `--approve` (this room then pushes by itself from now on) or `--accept-renderer`. Rooms already approved are in `../museum-release/curation/auto-push.json`.

## Report

Keep it short: what is live (with links), the headline numbers, the sentences whose **meaning** changed and why, anything you would like his read on, anything that stopped or warned, and the museum. Say the numbers were not checked against the agency's own release unless you did that. Never claim a check or push that did not happen.

## Rules

- Never delete anything in `collections/*/data/runs/` or `content/releases/*/archive/`.
- Never edit files in `public/` by hand.
- Never pull an older month than the one published. Never use `--rehearsal` on release day.
- No browser checks for data or text. They are for design changes.
- If a chart is PENDING or HELD, fix the cause. Do not cut the chart to get past it.
