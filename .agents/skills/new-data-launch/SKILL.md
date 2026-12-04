---
name: new-data-launch
description: Release-day data launch for Working Questions. Mike names a release ("jobs", "CPI", "JOLTS", "PCE", "GDP", "ECI") and the agent pulls the new numbers, builds every graphic, publishes them to the site with no draft step (briefing, All graphics, homepage date, Lab pieces, stale questions), checks the headline figures, then commits and pushes. Use for "new numbers are out", "run the jobs numbers", "numbers update", "data launch", or a bare release name on release day. The briefing prose is a separate later step (monthly-data-writeup).
metadata:
  version: "0.1"
---

# New data launch

Mike says the release name, often minutes before it posts. Do not ask what to run: this file says. This skill applies only in this repository; identical copies live in `.claude/skills/new-data-launch/` and `.agents/skills/new-data-launch/`, so edit both together. The goal is that every graphic for the new reference month goes live on the local site (`public/`) as soon as the data validate, and then reaches GitHub. Writing the briefing text is **not** part of this skill; that is `monthly-data-writeup`, done afterwards in the editor.

Run everything from the repository root (`/Users/mtkonczal/Documents/GitHub/working_questions`). Keep a task list. Credentials live in `~/.Renviron`; the scripts read them. Never print them.

## 1. Pin the release

| Say | Script | Reference month | Posts (ET) | Lab piece it feeds |
|---|---|---|---|---|
| jobs | `collections/jobs/scripts/release.sh <YYYY-MM> <release-date>` | previous month | 8:30 | labor-market (automatic) |
| cpi | `collections/cpi/scripts/release.sh <YYYY-MM>` | previous month | 8:30 | inflation-distribution |
| pce | `collections/pce/scripts/release.sh <YYYY-MM>` | previous month | 8:30 | inflation-distribution |
| jolts | `collections/jolts/scripts/release.sh <YYYY-MM>` | two months back | 10:00 | none |
| eci | `collections/eci/scripts/release.sh <YYYY-MM>` | last month of the quarter | 8:30 | none |
| gdp | `collections/gdp/scripts/release.sh <YYYY-MM> advance\|second\|third` | last month of the quarter (Q3 = 09) | 8:30 | none |

- Get today's date and the time in New York (`TZ=America/New_York date`). Confirm the reference month against the release calendar (`public/calendar/`), not by guessing. If the release has not posted yet, have the commands ready and start the moment it is out.
- Read `collections/<name>/work/latest.txt` to see last month's run. A new run for the same month is fine (re-runs never overwrite); a reference month older than the published one is a mistake.
- Never pass `--rehearsal` on a real release day, and never treat a rehearsal as a release.

## 2. Pull and build

Run the script in the foreground (timeout up to 10 min) and read its whole summary.

**Jobs** (`release.sh` is pass 1: BLS API, about 90 s). In order it fetches CPS+CES, scrapes the CES revisions page, builds every chart, writes the chartbook, registers the build with the editor, and, when the run is `complete`, publishes:
- `python3 -m editor publish-graphics --page jobs`: briefing at `public/releases/jobs/index.html`, All graphics at `public/releases/jobs/library.html`, and the homepage's "Updated" line (via `public/releases/index.json`).
- The labor-market Lab piece: `Rscript content/lab/labor-market/scripts/update.R --collection jobs --run-id <run>` and then `python3 -m editor lab publish labor-market`.

Jobs-specific failure modes:
- **`status: partial` with `CES0000000001 ... No observations returned`** in the first minute or two after 8:30. BLS posts CPS to the API before CES. Nothing is published from a partial run. Re-run the same command about a minute later; it usually completes on the second try.
- **Revisions run `stale` with `revision_arithmetic` errors** on NSA rows. If the build line says `jobs-payroll-revisions: SA checks passed` and `reconciliation_verdict=ok`, the SA figures in the chart are fine; mention the NSA warning in the report. If the revisions chart is PENDING, re-run `release.sh` later (the README's revisions section has the single-step commands); `publish-graphics` then republishes the month with the newer build.
- Then start **pass 2** in the background (a background task or second terminal), because the CES flat-file download takes 3–10 minutes: `collections/jobs/scripts/release_flatfiles.sh <YYYY-MM>`. It refuses unless pass 1 was complete for the same month. It builds the immigration collection and must print `CROSS-CHECK PASSED`. Report it when the notification arrives; do not poll.

**Every other release:** after the script finishes, publish (the per-collection scripts stop at the rollover):
```
python3 -m editor publish-graphics --page <name>
```
For CPI and PCE, if the script printed `LAB ARTIFACT UPDATED`, also run `python3 -m editor lab publish inflation-distribution`. If it printed `LAB UPDATE FAILED`, the last good Lab data stayed in place; say so, and don't publish the Lab piece.

`publish-graphics` behaves the same for every release page:
- New month: it archives last month's story (`content/releases/<name>/archive/story-<YYYY-MM>.md`), rolls the draft over (headings and chart order kept, prose blanked), and publishes an edition of the **charts alone**, with no headings or prose. Last month's interpretation must never sit over this month's numbers.
- Month already published from an older build (a re-run, or GDP's second and third estimates): it republishes that edition's own text with the new build.
- Same build already published: it does nothing.
- If a chart the story uses is pending, held or unavailable, it publishes nothing and says why. Fix the cause; don't remove the chart to force a publish.

The generic `python3 -m editor release <name> <YYYY-MM>` runs the same steps for any collection. For jobs, use `release.sh`, because the flat-file pass reads the `latest.txt` format that `release.sh` writes.

## 3. Questions

The scripts end with a line like `N question(s) now have newer data`. Refresh them; the graphics update and the text carries forward unchanged:
```
python3 -m editor questions refresh --all-stale
```
Report each `old -> new` vintage it prints. A `REFUSED` question keeps its last snapshot; say which question was refused and why.

## 4. Check before reporting

- **Numbers.** Take the headline figures from the build log and the change report (`collections/<name>/work/builds/<build>/report.md`). For jobs that means payroll change, the prior-two-month revision, the unemployment rate (unrounded), prime-age EPOP and LFPR, AHE growth (1-, 3- and 6-month annualized), the diffusion index and Sahm. State that they were not checked against the agency release unless you actually checked. The generated tweet opener says "check against the BLS release before posting"; keep that caveat.
- **Pages.** Open these in a browser. Claude Code uses the `working-questions-root` preview server (`.claude/launch.json`, port 8766). An agent whose instructions forbid local servers (GEMINI.md does) opens the files directly instead:
  - `public/releases/<name>/index.html`: the new month is the "(latest)" dropdown entry and every chart mount renders.
  - `public/releases/<name>/library.html`: chart count equals the build's "Built" count, with nothing pending.
  - `public/index.html`: the release row reads "<Month YYYY> data · Updated today".
  - the Lab piece, if one was updated (`public/lab/<slug>/`): the date line shows the new month.

  Check the browser console for errors. Measure from the DOM; don't judge from a screenshot alone.
- **Consistency.** A Lab piece and the briefing must show the same vintage. For jobs, `update.R` refuses to write if the industry total differs from the run's total nonfarm.

## 5. Commit and push

Saying the release name is the go-ahead to push the launch. Stage only the files the launch touched:
- `content/releases/<name>/` (new edition folder, archive, story, `edition.json`)
- `public/releases/<name>/`, `public/releases/index.json`, `public/releases/index.js`
- any new `public/assets/<hash>/` that the new pages reference (check with `grep -o 'assets/[0-9a-f]\{10\}'`; a page whose asset folder isn't committed breaks on the live site)
- Lab: `content/lab/<slug>/data/` and `public/lab/<slug>/`, plus `public/lab/index.html`
- refreshed questions: `content/questions/<slug>/<date>/`, `public/questions/`, `public/index.html`

`collections/*/data/runs/` and `work/` are gitignored: never force-add them.

Check `git status` first. If there is unrelated uncommitted work (editor code, other questions), don't sweep it in. Commit only the launch files, unless they depend on that work (for example, shared assets). In that case, ask Mike before including it. Message: `<Name> <Month YYYY> data launch`, with the attribution line. Push to `origin main`, then report the commit hash.

## 6. Report (short)

1. Run, build and status, and whether a re-run was needed and why.
2. Headline numbers as a compact list, marked unverified against the agency release unless checked.
3. What is live locally and what was pushed (briefing, All graphics, homepage, Lab, questions), with links.
4. Warnings: stale revisions, pending or held charts, refused questions, pass 2 still running.
5. Next: the briefing text (`python3 -m editor --open <name>`, the monthly-data-writeup skill). Publishing it replaces the charts-only edition.

Don't claim a check, render or push that didn't happen. If a step failed, say which one and give its exact retry command.
