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
