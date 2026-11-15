---
version: alpha
name: "Konczal dashboard exploration"
description: "A question-led economics briefing, explored through eight provisional visual directions."
colors:
  primary: "#3067a8"
  background: "#fbfcfc"
  surface: "#ffffff"
  ink: "#16242a"
  muted: "#53646b"
  border: "#dce3e6"
typography:
  display:
    fontFamily: "Iowan Old Style, Palatino Linotype, Georgia, serif"
  body:
    fontFamily: "Avenir Next, Segoe UI, Arial, sans-serif"
rounded:
  DEFAULT: "10px"
spacing:
  page-max: "1300px"
  page-inset: "44px"
components:
  question:
    rounded: "10px"
  button:
    rounded: "6px"
---

> Paths in this document predate the November 2026 restructure (`collections/`, `public/`, `content/releases/`); see the root `README.md` for the current layout.
# Dashboard design exploration

## Overview

This is an exploratory local prototype, not an approved redesign or production dashboard. The product is a personal economist's briefing desk for reporters, policy staff, and serious readers. Its job is to guide a reader from a question to evidence and caveats. US English; release times use America/New_York. No Japan-market scope.

The current task supersedes the old four-question count with five. Preserve the four locked titles in `dashboard_graphics_research/designer_followup_brief.md`. Tariffs is a provisional fifth drawn from `designer_claude_questions.md`. No empirical specification or existing research output is changed.

Eight deliberately distinct candidates: briefing (two-column question cards and calendar), index (typographic rows), atlas (chart-led cards), notebook (editorial margin), focus (release-day lead), layers (CSS 3D paper), kinetic (animated headline), observatory (dark spatial ornament). None is selected as the final identity. The briefing is the recommended starting point.

Anti-references: terminal grids, economy scores, decorative gauges, continuous market tickers, and automatic judgments attributed to Mike.

## Colors

Runtime ownership: `dashboard_mockups/styles.css` is canonical for this exploration. Frontmatter mirrors the default briefing values. primary → --accent; background → --bg; surface → --surface; ink → --ink; muted → --muted; border → --rule. Shared cards, navigation, charts, controls, and focus indicators consume these variables. Named body[data-theme] overrides implement the other seven hypotheses. Palette is expressive, not an economic positive/negative score.

## Typography

Display → --display; body → --body. Locally available font stacks avoid remote dependencies and font-load shifts. Serif headings echo the existing site's Newsreader direction without requiring its web font. Sans-based index, focus, layers, and kinetic variants test a sharper alternative. Data labels remain in the body stack.

## Layout

Default page max 1300px, 44px desktop inset. Breakpoints 1100, 760, 440px. Document owns scrolling. Narrow layouts stack questions before the calendar and releases. All five questions are directly accessible; no carousels or hidden question navigation. Detail pages use a readable evidence column and supporting rail; at narrow widths the share action moves above the answer.

## Elevation & Depth

Quiet directions rely on rules and surface contrast. Only layers uses perspective on navigation cards. Charts in answer pages are always flat. Observatory's wireframe is decorative and hidden from assistive technology. No chart value is encoded in perspective or animation.

## Shapes

Default radius 10px → --radius; compact controls use 6px. Index/kinetic flatten the geometry. No pill-shaped KPI clouds.

## Components

Shared renderers in app.js own question cards, evidence cards, calendar, releases, and masthead. Link destinations and action names stay identical across directions. Each control has native semantics, visible focus, hover, and pressed feedback. A single status live region reports copy/download results. Calendar dates are buttons, not a date-entry widget; native keyboard tab order applies. No forms, destructive actions, accounts, or external mutations.

Motion: 320ms route transitions with progressive enhancement; immediate fallback. Kinetic type and observatory wireframe can be paused. OS reduced-motion disables animations and 3D movement. Charts are deterministic SVG with synthetic values and explicit labels. Final ggplot styling and production data integration are deferred.

## Do's and Don'ts

- Show five questions, releases, and a calendar on every homepage direction.
- Keep the data date separate from the commentary review date.
- Reuse one graphic definition across question/release views.
- Do not publish invented figures as current findings.
- Do not suggest that a residual identifies AI or tariff effects.
- Do not make motion necessary to navigate.

## Glass follow-up studies (November 6)

Four additional provisional directions extend the original eight without choosing a final identity: glass-wide and glass-night put five full-width translucent question rows, stacked top to bottom, above Monthly data, Calendar, and Data Visualization Lab; glass-desk and glass-studio put the tools beside the questions. The revised user request replaces square tiles with horizontal rows in all four directions. Text wraps naturally only when the available width requires it. The user requested translucency, three tool boxes, and a rotating circular-flow motif. These are scoped exceptions to the general preference against repeated containers and opacity treatments.

Runtime ownership remains styles.css. body.glass-study sets --glass, --glass-hover, and --glass-art alongside existing palette tokens; each named theme changes those same tokens. Local display/body stacks are reused, with native letter spacing. Question rows sit on the plain page background; the user rejected decorative circles behind them. circulation() owns one SVG motif and the inherited pause/reduced-motion controls stop it. GDP and GDI label two perspectives, with no claim that measured series coincide. Lab navigation opens a clearly marked future workspace; no new visualizations or data are fabricated.

The glass dashboard title is “Working Questions”, followed by “Mike Konczal’s current economic investigations.” The old author/navigation masthead is removed. Navigation links use plain text without decorative arrows; calendar navigation uses Previous/Next labels. The study direction switcher remains available while comparing mockups.

## Working Questions homepage ("Blue paper")

The root `public/index.html` follows the approved Blue paper study, with a smaller calendar. The earlier Glass horizon direction and the twelve `dashboard_mockups/` explorations no longer describe the homepage.

Runtime ownership: **`public/site/theme.css` is the single source for the whole site's look**, and every page (homepage, calendar, published briefings, All graphics library, draft previews) gets it. It defines the Blue paper palette as variables (`--bg` `#eef4fa`, `--surface` `#fff`, `--ink` navy `#12365a`, `--muted` `#425b6b`, `--accent` `#215c8a`, `--rule` `#c3d3e3`, `--tint` `#d1e2ee` for hovers, `--gold` `#e7aa28` for today, `--radius` 2px, banner colors, `--chart-*` series colors), the three font stacks (`--display`, `--prose`, `--body`, plus `--chart-font` for chart text) and the `@font-face` rules. `home.css`, `style.css` (briefing and library layout) and `calendar.css` contain no color values or font names, only `var(--...)`; `site/renderer.js` reads the `--chart-*`, `--bg`, `--display` and `--body` variables when it draws and when it makes a PNG. To restyle the site, edit `theme.css` (and the layout files for spacing), then run `python3 -m editor rebuild-site`.

Fonts are self-hosted in `public/site/fonts/` (no network font requests): Bodoni Moda 500 and 700 (`--display`: title, section headings, calendar month), Libre Caslon Text 400 and 700 (`--prose`: the five questions, release names, briefing text), Jost 400, 500 and 600 (`--body` and `--chart-font`: utility text, controls, chart text, calendar numerals). `theme.css` declares them as `url(fonts/<file>)`. The homepage and calendar load `site/theme.css` directly. Published briefing pages load a copy in `public/assets/<hash>/`, so `editor/assemble.py` (`FONT_FILES`, part of `SHARED_ASSET_FILES`) copies the font files to `public/assets/<hash>/fonts/`, they are part of the hash, and the editor server serves them for draft previews. Adding or replacing a font means putting the `.ttf` in `public/site/fonts/`, declaring it in `theme.css` and running `rebuild-site`.

Layout: pale blue page, no cards. A large illustration (`public/site/wide-collaboration.png`, drawn on white and blended with `multiply`) sits beside a Bodoni "Working Questions" title. Below, two columns share one grid. The five questions are set in Caslon down the wide left column with no boxes; Monthly data is a white box with a 2px navy border and a solid navy heading band on the right. A second row holds Calendar on the left and the Data Visualization Lab in the right column under Monthly data. Below 760px everything stacks and the Monthly data box runs edge to edge.

Calendar: a white sheet with a navy month heading and a stacked-paper edge, about 460px wide at desktop (about 60% of the study's 777px). Release days that have a published briefing are navy cells labelled with the release's short name (Jobs, CPI, JOLTS, PCE, GDP, ECI; `home.js` maps the collection in `analysis_url`, and falls back to the event's display name); other release days have an underlined numeral; today has a gold inset outline. The popover, Calendar/List toggle, Previous/Next and "Go to full calendar" are unchanged. Cell labels shrink at 400px and below so "JOLTS" fits at 320px.

Held areas ("On hold") are semantic sections with ordinary cursors and no hover elevation. The Lab uses an animated clockwise two-sector circuit: the upper arrow carries spending from households to producers, and the lower arrow carries income back. The arrowheads circulate while labels stay still. Readers can pause the animation, and reduced motion starts with static arrows. Its caption connects the schematic to GDP and GDI.

## Release calendar

`public/calendar/index.html` uses `public/site/theme.css` and `public/site/calendar.css` (variables only). Layout: month navigation and
filters on top, a month grid with per-day release counts beside an agenda grouped by date (stacked below 900px).
The grid is a bordered white sheet with navy 1px cell borders. Days with a release covered here are navy cells with the count in white, matching the homepage calendar; today is outlined in gold; the selected day is tinted. The agenda marks covered releases with bold type and the words "Covered here"; uncovered releases are plain and
equally clickable. The grid is a set of day buttons that filter the agenda, not a date picker. Events are native
`details` elements. No decorative badges, dividers or gradients.

## Briefing and library pages (Blue paper)

Published briefings, their All graphics pages and draft previews share `public/site/style.css`. A white band holds the masthead (`public/site/working-questions.svg`: the desk illustration and "Working Questions" outlined in Bodoni Moda, so it needs no font file; it links home) with the Edition dropdown at the right, and a 1px `--rule` line below it. The draft banner keeps its warning color with navy text. The page title ("CPI Briefing") is small Jost 500 with the dateline in muted Jost 14px. Briefing sections use a Bodoni Moda 34px subhead (29px on phones) followed by Libre Caslon Text 17px prose. Chart subtitles are Jost 17px, captions Jost 13.5px muted, window buttons, selects and Download buttons are Jost with a 1px accent border (the selected window is a solid accent fill). The footer is muted Jost 13px. The All graphics rail and viewer controls use the same tokens.

Charts keep their data, specs and series colors (`--chart-1..3`). Chart text uses `--chart-font`, which is Jost, so no `!important` override is needed. PNG downloads draw their title in `--display` on `--bg` and their body text in `--chart-font`.

## Text-first reader pages

The Python editor's reader template uses a single 720px column on the site background. Jobs and CPI sections use a level-two subhead followed by commentary and full-width stacked figures. Each figure identifies its measure and units in a 17px subtitle, with its source in a 13.5px caption. PNG exports use a 14px subtitle at the logical canvas size. Its headline is hidden by default. An optional per-placement headline uses the PNG title. The download panel inherits the current subhead, allows a persistent chart override in the editor and accepts one-time edits, including a blank title. Put release statistics in the commentary. Ordinary time series render at 323px tall with readable axis labels. Window controls, tooltips, and PNG downloads use the same resolved chart spec. Each Jobs figure opens with its own editorial window. Its controls offer that default, Since December 2024, and Select start year. Download CSV exports the selected period from the frozen chart file. Download PNG renders the selected period in a 3:2 landscape layout for sharing from any device. The chart library retains its wider exploratory layout.

## Working Questions editor feedback and text entry

`editor/src/main.js` owns shared Jobs/CPI publication feedback. `editor/web/editor.css` consumes the site theme tokens. A persistent viewport status reports publishing, success with Eastern time and a reader-page link, or failure; it does not move the editing surface or take focus. The Publish button has a stable width and blocks repeat activation while busy. `editor/web/editor.html` owns its polite live region and the app-owned review dialog.

CodeMirror chart block widgets have no vertical margins, and asynchronous thumbnails request a layout measurement. The content area has bottom padding; Add paragraph focuses an existing final blank line or inserts a new paragraph as one undoable edit. Merely opening the editor does not add returns to the story.

## Publication masthead

Crossover is the Working Questions masthead. `public/site/working-questions.svg` holds the desk illustration (embedded PNG) and the title as Bodoni Moda outlines. The homepage does not use this SVG; its title is live Bodoni Moda text beside the illustration. The calendar, briefing, and chart library use it as the link back to the homepage.


## Inflation across price categories Lab

The inflation Lab reuses the Blue paper theme and native labeled selects. It is a single-version Lab piece (`versions: single`), published at `public/lab/inflation-distribution/index.html`. The current page is a plain, working version of the views and controls: one global control set, two summary sentences, a fixed-bin histogram with click-to-list items, a share-over-time line and a weighted density, all drawn with d3 in `piece.js` and styled by theme variables in `piece.css`. Its visual design (colors, type, layout polish) is deliberately a later step; the old equal-weight page and its two local series colors are retired.

Selected months persist when the measure or window changes. An unavailable slice stays on the page and says why in words (missing prices, missing weights, or under the 90 percent coverage floor); it is never interpolated or zero-filled. When a month has no published weights the page says which earlier month's weights it used. The methods list is on the page and in `support/PROVENANCE.md`. Local publication uses the static Lab publisher, with independent CPI and PCE data vintages shown from the artifact's metadata.

## Inflation distribution: approved Chart Desk

The current single-version Lab uses the approved Chart Desk: short introduction, white distribution plot, navy controls below, then threshold shares and methods. It consumes the shared theme palette and fonts. Bodoni Moda 700 titles retain the Lab scale (maximum 2.6rem); Jost owns chart/section headings, controls and figures. Ligatures are disabled locally. The comparison uses a dashed rust overlay, distinguished by line style as well as color. Native selects remain platform-owned.

Chart form and weighting are independent. Tail controls crop the view without changing threshold statistics. No item drilldown or separate time-series panel is shown. The default is the latest available 12-month CPI slice with a prior-year comparison when available. Coverage failures remain explicit. The piece stylesheet and JavaScript own layout and interactions; the mathematical module is unchanged.
