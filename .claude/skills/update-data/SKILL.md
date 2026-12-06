---
name: update-data
description: Release-day data update for Working Questions. Mike names a scheduled release ("jobs", "CPI", "JOLTS", "PCE", "GDP", "ECI") and the agent pulls the new numbers, builds every graphic, publishes immediately with no draft step (briefing, All graphics, homepage date, Lab pieces, stale questions), checks the headline figures, and commits and pushes. Use for "update jobs", "update the CPI numbers", "new numbers are out", "run the jobs numbers", or a bare release name on release day. Briefing prose is a separate later step (monthly-data-writeup).
metadata:
  version: "0.2"
---

# Update data

Mike names the release, often right around release time. Do not ask what to run: this file says. Identical copies live in `.agents/skills/update-data/` and `.claude/skills/update-data/`; edit both together.

The goal is one connected flow: pull the new data, publish every graphic/Lab/question update immediately with **no draft step**, and **commit and push right away** (git rollback is the safety net). Writing the briefing prose is separate (`monthly-data-writeup`).

Run everything from `/Users/mtkonczal/Documents/GitHub/working_questions`. Credentials live in `~/.Renviron`; the CLI loads them automatically. Never print them.

## 1. Pin the release

Run `python3 -m editor status` and `TZ=America/New_York date` to see what is currently published and confirm today's date.

| Say | Collection | Reference month | Extra flags | Posts (ET) | Lab piece (auto) |
|---|---|---|---|---|---|
| jobs | `jobs` | previous month | `--release-date YYYY-MM-DD` | 8:30 | `labor-market` |
| cpi | `cpi` | previous month | — | 8:30 | `inflation-distribution` |
| pce | `pce` | previous month | — | 8:30 | `inflation-distribution` |
| jolts | `jolts` | two months back | — | 10:00 | none |
| eci | `eci` | last month of quarter | — | 8:30 | none |
| gdp | `gdp` | last month of quarter (Q3 = 09) | `--estimate advance\|second\|third` | 8:30 | none |

- Confirm the reference month against `calendar/` if anything looks ambiguous. Never pull a reference month older than the currently published month.
- Never pass `--rehearsal` on a real release day.

## 2. Pull, build, and publish (one command)

Run the unified release CLI in the foreground (timeout up to 10 min):

```bash
python3 -m editor release <collection> <YYYY-MM> --wait --skip-preview
```

Add `--release-date <YYYY-MM-DD>` for `jobs`, or `--estimate advance|second|third` for `gdp`.

What this single command does automatically:
1. **Refreshes data** — with `--wait`, retries every 30s (up to 10 min) if the agency is still posting (including the 8:30–8:32 BLS stagger where CPS posts before CES).
2. **Builds all charts offline** — for `jobs`, also scrapes CES revisions and includes them even if NSA rows have a `stale` warning (so SA checks still build).
3. **Publishes immediately (no draft step)** — archives last month's story, rolls the draft over, and publishes charts-only to `public/releases/<collection>/` (briefing, All graphics, homepage "Updated" date). On a same-month re-run (e.g., GDP second/third estimate), it republishes that edition's existing text with the new build.
4. **Updates downstream pieces** — updates and publishes linked Lab pieces (`labor-market`, `inflation-distribution`), refreshes `wageprices` (CPI, PCE, ECI), and runs `python3 -m editor questions refresh --all-stale`.
5. **Verifies asset links** — checks that every `public/assets/<hash>/` referenced by published HTML exists on disk.

If a chart in the story is `PENDING`, `HELD`, or unavailable, `publish-graphics` refuses to publish and says why. Fix the cause; do not delete the chart to force a publish.

### Jobs Pass 2 (background flat files)

Right after `jobs` Pass 1 finishes, start Pass 2 in the background (3–10 min for CES flat files):

```bash
collections/jobs/scripts/release_flatfiles.sh <YYYY-MM>
```

Do **not** wait for Pass 2 before committing and pushing Pass 1. When Pass 2 completes, it builds `immigration` (verifying `CROSS-CHECK PASSED`), rebuilds `content/lab/ces-industry-explorer/data/ces_explorer.json` (reusing the Pass 2 CES flat-file RDS or falling back to `--refresh`) and republishes `ces-industry-explorer` when `status: published`, and automatically runs `python3 -m editor questions refresh --all-stale`. Commit and push those updated question and Lab files as a second commit once notified (do not poll).

## 3. Check the data (no browser check needed)

Verify data presence and freshness from the command output and build report — do **not** open browser pages to inspect visual layout:
- Confirm all expected charts built (zero unexpected `PENDING`/`HELD` charts), Lab updated (if applicable), and no questions were `REFUSED` or asset links missing.
- Read the headline figures from `collections/<collection>/work/builds/<build>/report.md` and the build log. For `jobs`, pull payroll change, prior-two-month revision, unrounded unemployment rate, prime-age EPOP and LFPR, AHE growth (1-, 3-, and 6-month annualized), diffusion index, and Sahm.
- State clearly that numbers were not verified against the agency release unless you actually checked them.

## 4. Commit and push immediately

Naming the release is authorization to commit and push.

1. Run `git status` first so unrelated dirty work is not swept in.
2. Stage the release-touched files under `content/` and `public/`:
   - `content/releases/<collection>/`
   - `public/releases/`, `public/assets/`, `public/index.html`
   - `content/lab/<slug>/data/`, `public/lab/` (if a Lab piece updated)
   - `content/questions/`, `public/questions/` (if questions refreshed)
   - Never force-add gitignored `collections/*/data/runs/` or `collections/*/work/`.
3. Commit with `<Name> <Month YYYY> data update` (or `Jobs <Month YYYY> Pass 2 (flat files)` for the follow-up) and push to `origin main`.

## 5. Report (short)

1. **Run & build:** IDs, status, chart count (built vs pending/held), and whether `--wait` retried.
2. **Headline numbers:** compact list from `report.md` (marked unverified against the agency release unless checked).
3. **Live & pushed:** commit hash and what updated (briefing, All graphics, homepage, Lab, questions).
4. **Warnings:** NSA revisions warning, pending/held charts, Lab failure, refused questions, or Jobs Pass 2 running in background.
5. **Next:** briefing prose (`monthly-data-writeup` / `python3 -m editor --open <collection>`).

Never claim a check, build, or push that did not happen. If a step failed, report which one and its exact retry command.
