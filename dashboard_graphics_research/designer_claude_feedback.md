# Designer feedback: a curated Konczal economics dashboard

designer_claude, November 3, 2026.

**Notation.** `C#` refers to `claude_economics_graphics.md`, `X#` to `codex_economics_researcher_graphics.md`. Where both audits describe the same graphic, I write it as `C6/X3`. I read both audits, the preview HTML, the homepage `index.qmd` and `scripts/build_macro.R`, `_quarto.yml`, and the affordability dashboard README. I ran no R code and rendered nothing.

One inconsistency to fix before anyone builds from these files: the preview HTML's Claude labels do not always match `claude_economics_graphics.md`. For example, the preview's "Claude #16" is the CPI onion chart, but the audit's C16 is the CPI vs. PCE housing gap. Its "Claude #21" is JOLTS openings by industry, but the audit's C21 is quits and hires by industry. Deduplicate both lists into one numbered registry first (step 2 below).

---

## 1. How I would approach it

1. **Write the question list before touching code.** Draft 5 to 7 questions, one paragraph each, and test every one: could I say what evidence would change my answer? Questions that fail that test are topics, not questions. Cut them.
2. **Build one graphic registry.** A single `dashboard/registry.yml` with one entry per graphic: `id`, title, `release` (exactly one), `questions` (one or more), source series IDs, script path, frequency, units, SA/NSA, the key empirical choice (baseline, threshold, component list), caveat text, and `status` (draft, launch, retired). Both views, the many-to-many mapping, and the methods notes are all generated from this file. Do this first because it forces deduplication: the two audits contain about 70 rows but roughly 50 distinct graphics.
3. **Run a launch gate on each graphic.** The Codex audit lists concrete defects: stale CPI breadth counts (X4), a wage-dispersion export with only three industries (X15), a mislabeled PCE horizon (X17), unseeded jitter in the trimmed-PCE strip (X12), a "Sahm" rule that is a variant (X18), and a payroll revisions scraper hitting bot protection (X5). A graphic launches only when its definition is fixed and written into the registry. Each of these fixes is an empirical choice for you, not cleanup.
4. **Separate the data layer from the chart layer.** One R job per source writes a dated CSV plus a manifest row (pull time, latest observation, series IDs, package version). Chart scripts read only those CSVs and write PNG or SVG files. Quarto renders pages from the registry and the image files. Nothing fetches data at render time.
5. **Set one house chart style.** Use one ggplot theme matched to the site (flatly plus `styles.css`), a fixed width, and a standard footer with source, as-of date, and "author's calculations." The candidate PNGs currently carry several years of styles and old titles.
6. **Build three page templates:** question page, release page, and graphic permalink page. The permalink matters most for your real users: a journalist or Hill staffer needs one URL, one PNG, and one CSV.
7. **Build the calendar from a hand-checked CSV** (section 4).
8. **Schedule the jobs.** Use GitHub Actions for public-API sources. IPUMS CPS stays local, because the extract key and the microdata cannot sit in CI; that job pushes aggregates only.
9. **Run a private soft launch.** Keep the page `noindex` for two full release cycles (one jobs day, one CPI day, one PCE day each). Count how often a pipeline broke and how long it took you to update the text. Then launch publicly with 4 questions and about 15 graphics, not 7 and 35.

## 2. Pros and cons of questions + releases + calendar

**Pros**

- Questions are the right primary axis. They are what distinguishes you from BLS, FRED, and EconVitals: they encode judgment about what matters, which is your comparative advantage.
- The release view gives a natural release-day landing page you can send to political actors ("here is what I look at in the jobs report").
- Many-to-many is honest. A flows chart really does bear on both "is the labor market breaking" and "is AI hitting young workers."

**Cons and failure modes**

- **"Exactly one release" breaks.** Several of your best graphics combine releases: X7 (JOLTS plus CPS), C22 (JOLTS plus ECI), C16 (CPI plus PCE), X8 and X22 (earnings plus CPI). Rule: the home release is the one whose arrival makes the graphic update, which in practice is the later one. Put that rule in the registry.
- **Much of the distinctive material has no release day.** IPUMS-based graphics (C1, C2, C30, C31/X13, C34/X27, X8, X21, X23, X25, X26) update weeks after the jobs report, on IPUMS's schedule. Treat "CPS microdata refresh" as its own pseudo-release. Otherwise these graphics look stale on jobs day, when traffic peaks.
- **Questions go out of date.** "Are tariffs showing up in prices?" has a shelf life. Without an explicit lifecycle the page will look abandoned within six months. Give every question an opened date, a last-reviewed date, and a "retired" state with a one-paragraph verdict. A retired-questions archive builds credibility rather than costing it.
- **Editorial burden is the real constraint, not code.** Automated charts plus unautomated prose produces text that contradicts the chart next to it. That is the worst outcome for someone whose brand is rigor. Keep prose at the question level (one dated note), not per graphic, and show the last-reviewed date prominently.
- **Release-day workload.** You already thread jobs day. The dashboard must update without you. If it needs you to write before it can publish, it will lag your Twitter thread and nobody will use it.
- **Several candidates fail your own "not on BLS/BEA" test.** C8 (published duration series), C18 (ECI components are published), C32 (nativity rates are published), and C15 (Dallas and Cleveland publish the trimmed series). Cut these, or keep them only where the calculation adds something (C15 only as the X12 tail decomposition).
- **A front-page calendar on its own is a commodity.** Every Bloomberg terminal and EconVitals has one. Its value on your page comes only from linking each release to your walkthrough and a one-line note on what you will look at. Make questions the hero and the calendar a sidebar strip.

## 3. Proposed big questions and the mapping

Launch-set graphics are in **bold**.

| Question | Framing | Graphics |
|---|---|---|
| Q1. Is the labor market frozen or breaking? | Low hiring with low firing can persist; the question is whether separations start rising. | **C3/C4 with X1, X2** (one flows card plus decomposition), **X20**, X19, **X7**, C9, C25/X5 |
| Q2. Where is weakness spreading? | Breadth across industries and states moves before aggregates. | **C6/X3**, **C5**, **C21/X14**, C24/X18, C23, C26, C27 |
| Q3. Are young and college-educated workers being shut out, and is AI the reason? | Separate the cyclical youth penalty from anything structural. | **C1/X6**, **C2**, C30, C34/X27, X26, C28, C29, X31, X32 |
| Q4. Is inflation broad or concentrated? | Whether the last mile is a few categories or the whole basket. | **C10/X4**, **X10**, **C11**, C15/X12, X17, C13, C12/X28 |
| Q5. Are tariffs reaching consumer prices? | A fixed, pre-registered goods basket against trend. | **C17/X16**, C14/X29, C27 |
| Q6. Are workers gaining real ground, and which workers? | Distribution and composition, not mean AHE. | **X22**, X8, X23, C7/X15, **C20/X11**, C19, C22, C36 |
| Q7. What is immigration policy doing to the labor market? | Labor supply effects without overclaiming citizenship identification. | **C33/X24**, X21, X25, C31/X13 |

C27 sits in Q2 and Q5; C3/C4 also feed Q3 if you build the young-worker flows from microdata. I would launch Q1, Q3, Q4 and Q6. They have the strongest ready material and are the questions you are most associated with. Hold Q5 and Q7 until their graphics pass the launch gate. Q7 especially needs care: X24 is descriptive exposure and should be framed that way on the card.

**Releases → graphics**

| Release (agency) | Graphics |
|---|---|
| Employment Situation (BLS) | C3/C4, X1, X2, X19, X20, C9, C25/X5, C5, C6/X3, C7/X15, C26, C27, C33/X24 |
| CPS microdata refresh (IPUMS; pseudo-release) | C2, C30, C31/X13, C34/X27, X8, X21, X23, X25, X26 |
| CPI (BLS) | C10/X4, X10, C17/X16 |
| Personal Income and Outlays (BEA) | C11, C12/X28, C13, C14/X29, C15/X12, X17, C16 |
| JOLTS (BLS) | C21/X14, X7, C22 |
| State Employment and Unemployment (BLS) | C24/X18, C23 |
| Employment Cost Index (BLS, quarterly) | C18, C19, C20/X11 |
| Usual Weekly Earnings (BLS, quarterly) | X22 |
| GDP (BEA, quarterly) | C36, X32 (GDP by industry) |
| Productivity and Costs (BLS) | C35 |
| NY Fed college labor market (quarterly) | C1/X6 |
| Census BTOS (biweekly) | C28, C29 |
| Census QWI | X31 |

**Orphans** (no good question home, or a question that does not deserve to exist yet):

- **C35, C36 (labor share).** These overlap the homepage labor-share cell. Fold one into Q6 or leave it on the homepage.
- **X9 (rent in hours of work).** This is affordability-dashboard material, which you said you do not want here. Link to the affordability dashboard instead.
- **X30 (housing vacancy shortfall).** It needs a housing question you have not posed. Good material, wrong product for now.
- **X33 (family inflation).** It fails its own measurability test. Cut it.
- **X34, A1 to A5 (annual).** Put them on an "annual features" shelf if you want them at all, not on the question pages.
- **C8, C18, C32.** Cut, as above.

## 4. The calendar

**Include:**

- **BLS:** Employment Situation, CPI, JOLTS, ECI, Productivity and Costs, State Employment and Unemployment, Usual Weekly Earnings, Real Earnings (same day as CPI, so one row).
- **BEA:** GDP (advance, second, third), Personal Income and Outlays, and GDP by Industry.
- **Federal Reserve:** FOMC decisions, marked when they come with an SEP. Optionally include minutes; skip speeches.
- **Census:** BTOS, the quarterly Housing Vacancies release (only if X30 returns), and QWI.
- **NY Fed:** college labor market updates (quarterly) and the Household Debt and Credit report (quarterly, only if you add a household-finance question).
- **IPUMS:** CPS monthly availability, which drives the pseudo-release.
- **Treasury:** skip unless you add a fiscal question. Nothing in either audit depends on it.

Skip PPI, ISM, claims, Michigan sentiment, retail sales and other central banks. They have no graphics behind them here, and a calendar row that leads nowhere trains readers to ignore the calendar.

**Sourcing.** Keep a hand-maintained `calendar.csv` (date, agency, release, reference period, release id, confirmed or estimated). BLS and BEA publish full-year schedules in advance; the Fed publishes FOMC dates a year ahead. Populate the CSV once a year, then run a weekly job that scrapes the BLS, BEA, Census and Fed schedule pages and **opens an issue or emails you on any diff**. Do not let it overwrite the CSV automatically. Rescheduling is real: the October 2025 CPS gap in the audits came from a shutdown. Mark any date you inferred (for example, IPUMS) as "estimated." BLS and BEA may publish machine-readable (ICS) schedules; I did not verify this, so check before relying on it. Generate an `.ics` subscribe feed from the same CSV.

**Front page.** Use a compact strip covering this week and next. Each row shows the date, release name, and reference period, plus your one-line "what I'll look at" note and a link to the release walkthrough. After a release, the row flips to "updated: 6 graphics" and links to them. Use a monthly grid only on the full calendar page. Add a staleness rule: if a release date has passed and its graphics' vintage has not changed, show a visible "update pending" badge. That one feature protects you more than anything else on the page.

## 5. EconVitals comparison

**What I could verify.** I could not reach EconVitals through search; `econvitals.com` resolves to a Porkbun parking page. I did reach **econvitals.org**, but it is a JavaScript single-page app that my fetch tool could not render. Everything below comes from its HTML metadata, sitemap, chart manifest, and calendar JSON, plus press coverage. I have not seen the page as a reader sees it, and I did not read any of its AI-generated papers.

**What the files and press show:**

- **Self-description:** "A running read on the health of the U.S. economy... in one page of charts updated as the numbers come out."
- **Sections (from the sitemap):** labor, inflation, GDP, financial, fiscal, international, household finance, a methods page, a calendar, "briefings" with AI blogs and AI briefings subpages, and a tools section. The tools are a Taylor rule, Fed dot plot, Fedspeak analysis, central-bank stance, interest-rate decomposer, trend gaps, forecasts, GDP trackers, and a fiscal explorer.
- **Scale:** the chart manifest lists 110 chart IDs, and the alt-text file has about 720 entries.
- **Content mix:** mostly standard series (payrolls, core CPI, real GDP, participation, Beveridge curve), plus cross-country panels and composite indicators built from 14 series.
- **Calendar:** 52 rows for October 1 to November 30, 2026, in three tiers (L0, L1, L2). Each row shows consensus vs. actual with a "surprise" direction flagged good or bad. It covers ISM, claims, Michigan sentiment, ECB and BoJ decisions, and Fed chair speeches.
- **Market data:** intraday market data refreshes every 30 minutes, and Kalshi feeds are in the code.
- **Automation:** code comments say "Nothing is hand-entered here."
- **AI use (press):** coverage says it publishes AI-generated research summaries and papers and was built with Claude and Codex. A [Crypto Briefing](https://cryptobriefing.com/jason-furman-ai-over-economists-cea/) piece dates the launch to October 23, 2026; the [Axios Macro](https://www.axios.com/newsletters/axios-macro-6998d660-cee6-11f1-aad7-3b22a2916485) issue covering it returned a 403 to my fetch.

**Borrow:** alt text on every chart (they did it systematically), a methods page, a tiered calendar, and a single machine-readable calendar file that drives the page.

**Avoid:** breadth for its own sake, consensus and surprise scoring (it frames data as a market event, which is not your angle), market tickers, and AI-written prose under your name. One person's credibility cannot backstop 110 charts plus generated papers.

**How yours differs:** about 25 graphics, not 110. It is organized by question, not by indicator. Every graphic is a calculation not shown elsewhere, and every word is yours and dated. EconVitals answers "what did the data do"; yours should answer "what does Mike think this means, and what would change his mind."

## 6. Other ideas

**Do:**

- **A dated "Where I am" note on each question,** two to four sentences long, signed, with a last-reviewed date.
- **A "What would change my mind" line on each question.** It is cheap to write, rare in the field, and exactly the credibility signal your audience values.
- **Release-day mode.** On a release day the front page leads with that release's walkthrough and a link to your thread. No new writing is required.
- **Retired questions archive,** with the verdict and the date. This turns staleness into a track record.
- **Graphic permalinks** with a PNG, a CSV, a suggested citation, and as-of dates. This is aimed at journalists.
- **Links to your Substack posts** per question, from your existing `work_database.csv`.

**Skip:**

- Email alerts (Substack covers this).
- Comments.
- Nowcasts and forecasts.
- Interactive controls beyond a single date-range toggle (you already built that machinery for the affordability dashboard; this product's value is curation, not exploration).
- AI-generated summaries.
- State maps beyond C24.

## 7. Technical approach and top risks

**Layout:**

- **Location:** a `dashboard/` subdirectory of the Quarto site.
- **Data:** `data/dashboard/<source>/<YYYY-MM-DD>.csv`, plus `manifest.csv`.
- **Scripts:** `scripts/dashboard/pull_<source>.R` and `scripts/dashboard/chart_<id>.R`.
- **Registry:** `dashboard/registry.yml`.
- **Page generation:** a Quarto `pre-render` R script writes one `.qmd` per question, release, and graphic from the registry. The site already uses `pre-render`, so this pattern fits.

**Scheduling:**

- **One daily GitHub Actions workflow** reads `calendar.csv` and runs only the pulls due today. It retries hourly until the vintage changes, then commits the CSVs and charts and rebuilds. This is the `refresh-newsletter.yml` and affordability pattern: on failure, keep the last good data and show the stale badge.
- **IPUMS** runs as a local `launchd` job that commits aggregates only.
- **Package pinning:** pin `tidyusmacro` to a commit.

**Top 5 risks**

1. **Silent staleness.** The pipeline fails and the page looks current. Mitigate with per-graphic as-of stamps and the calendar-driven "update pending" badge.
2. **A methodological error published under your name.** The audits already document several. The launch gate and registry-recorded definitions are the defense, so never let an agent "fix" a definition silently.
3. **Editorial decay.** Notes stop matching charts. Mitigate with question-level notes only, visible review dates, and a quarterly review reminder.
4. **Source breakage.** BLS bot protection (already hit by the revisions scraper), schema changes in old scripts, and shutdown gaps. Mitigate by failing loudly per source, so one source breaking does not block others.
5. **IPUMS dependence.** It brings lag, licensing limits (aggregates only, plus citation), a local-only job, and a single point of failure in you. Q3 depends on it heavily; C1/X6 on the NY Fed file is the one public-source anchor.

## 8. Strongest recommendation, and what to cut

**Recommendation:** make the registry the product's spine and make the questions the product's face. Launch with 4 questions and about 15 graphics after two private release cycles. Give every question a dated "where I am" note and a "what would change my mind" line, and give every graphic a calendar-driven staleness badge. Curation with visible dates is what EconVitals cannot copy and what your audience will trust.

**Cut:**

- **Graphics:** the published-series graphics (C8, C18, C32), the affordability overlap (X9), X33, the annual extras, and duplicate views of the same flows result (keep one flows card plus one decomposition).
- **Calendar:** every release with no graphic behind it.
- **Features:** consensus and surprise, market data, and all AI-generated prose.
- **Questions:** hold Q5 and Q7 until their graphics pass the launch gate.
