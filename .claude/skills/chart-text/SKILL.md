---
name: chart-text
description: Write or revise the title, subtitle, and caption of any Working Questions chart (CPI, jobs, BEA, any new collection). Use whenever creating or editing a chart definition, a chart builder in collections/cpi/R/charts.R or jobs/, or a briefing story that carries chart text.
---

# Chart text standard

Each chart carries three pieces of text. Each has one job. Nothing repeats what the legend, the axes, or the end labels already show.

## Title: what the chart shows and what to take from it
- States the subject and, where it can be neutral, the point ("Core services: contribution to inflation by component").
- Release-specific claims ("Inflation re-accelerates") belong in the edition headline, never in the neutral default.
- No months, no values in the neutral default.

## Subtitle: stands in for a y-axis label
- What the axis measures: the series or basket, the units, the transformation. One line.
- Good: `All items less food, shelter, energy, and used cars and trucks. Annualized percent change.`
- Never: the reference month, latest values (the end labels show them), the legend's content, definitions of the series, "one panel per part", method formulas.

## Caption: one line, only what a reader cannot infer
- Pattern: `<Source>, <adjustment>. <caveat, only if it changes how to read the chart>. <Byline>.`
- Default: `BLS, CPI-U, seasonally adjusted. Missing values interpolated. Mike Konczal.`
- The byline is always in the caption.
- Caveats allowed: interpolation, a missing month inside the plotted range. Weight and basket-definition detail does not go in the caption. It lives in the review and `collections/cpi/INVENTORY.md`.
- Never: what the bars or lines are (the legend says), formulas, file paths, "Author's calculations".

## Length
- Subtitle and caption each fit on one line at briefing width: at most 120 characters, aim for 100 or fewer.
- A second line only when a caveat changes how the chart must be read. That is rare; ask first.

## Process
1. Write the title, then the subtitle as a y-axis label, then the caption.
2. Delete anything the legend, axis, or end labels already say.
3. Check the lengths in the spec; `check_chart_text()` enforces them at build. No rendered-page check is needed.

## Enforcement
`check_chart_text()` in `collections/cpi/R/checks.R` fails a build on: a subtitle or caption over 120 characters, a subtitle with a month, year, or data value, or a caption without the byline. Port it to a new collection when one is added.
