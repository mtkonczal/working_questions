> Paths in this document predate the November 2026 restructure (`collections/`, `public/`, `content/releases/`); see the root `README.md` for the current layout.

# Working Questions: first working index

## Objective

Create `index.html` in the repository root, based on the approved Glass horizon direction (`dashboard_mockups/index.html#glass-wide`). The first working version has one live destination: the existing jobs analysis, reached from **Monthly data → Employment Situation**. Everything else remains visibly on hold.

This file is an implementation plan. It does not create the index, refresh data, regenerate the jobs briefing, or publish anything.

## Approved appearance

Use the latest Glass horizon implementation in `dashboard_mockups/app.js` and `dashboard_mockups/styles.css`, not an earlier screenshot.

- Title: **Working Questions**.
- Subtitle: **Mike Konczal's current economic investigations.**
- Five horizontal question rows, stacked top to bottom in their current order. Text wraps only when the available width requires it.
- Pale blue background; translucent white question surfaces, currently 46% opacity. Text remains fully opaque. Preserve the local serif title and sans-serif body font stacks.
- No background circles behind the questions, navigation arrows, or old Mike Konczal / Overview / Releases / Graphics study masthead.
- Monthly data, Calendar, and Data Visualization Lab remain three boxes underneath the questions on desktop and stack on narrow screens.
- Keep the provisional rotating GDP/GDI motif inside the Lab only. Honor reduced motion and provide a pause control while it animates.
- Remove the design-study switcher, concept names, and comparison footer from the root index. Keep the twelve mockups separately available in `dashboard_mockups/`.
- Apply the anti-design-slop and frontend-design-premium skills, together with the required frontend-design foundation, during implementation.

## What is active and what is on hold

| Area | First-version behavior |
| --- | --- |
| Five question rows | Preserve the exact current titles. Show plain text “On hold” with each row. These are noninteractive sections, not links or disabled-looking links with working destinations. Even the labor-market question stays on hold; a release briefing is not a completed answer to that question. |
| Monthly data: Employment Situation | A working link to the generated jobs briefing. Identify the data reference month and draft/review status from the selected artifacts. |
| Other monthly releases | Keep the existing release names as text with “On hold”. No links to synthetic walkthroughs. |
| Calendar | Heading and “On hold”. Remove the invented dates, sample release events, month controls, and date buttons from this version. |
| Data Visualization Lab | Keep the motif and circular-flow copy, add “On hold”, and remove the click target and “Explore the Lab” action. No visualization destination yet. |

Retain the current fifth tariff question as provisional; this plan does not settle the editorial lineup. Do not copy the mockup's synthetic charts or illustrative calendar into the working site.

The existing pending/held statuses **inside the jobs module** have a different meaning from these homepage holds. Preserve them and their reasons; do not change chart eligibility to make the homepage look complete.

## Reuse the existing jobs pipeline

Read these files before implementing:

- `jobs/README.md`: release-day commands and recovery steps.
- `jobs/DECISIONS.md`: accepted methodology and presentation decisions.
- `jobs/scripts/preview.R`: offline HTML generation and asset copying.
- `jobs/work/editions/jobs-2026-10.yml`: selected October edition and accepted chart headlines.
- `DESIGN.md` and `UX-CONTRACT.md`: current design and behavior ownership.

Use the existing static HTML briefing and Observable Plot renderer. Do not introduce Quarto, an iframe, a second chart renderer, or a browser-side BLS fetch for this step. R computes; the existing JavaScript draws. Preserve chart specifications, units, date-window controls, tooltips, PNG downloads, captions, and pending/held states.

At inspection on November 6, the selected edition recorded:

```text
edition:  jobs/work/editions/jobs-2026-10.yml
build_id: build-20261106T133612Z-967a
run_id:   run-20261106T133604Z-339d
status:   draft
```

The edition includes accepted individual chart headlines, but the edition itself is still a draft and its overall assessment is empty. Do not relabel it reviewed or published. These identifiers were read from local files, not independently validated against the BLS release for this plan.

`jobs/work/latest.txt` is useful for locating a recent run, but currently contains an edition path under the former `/Users/mtkonczal/Documents/Dashboard_project` location. Do not source that file as shell code or trust its absolute edition path. Use repository-relative paths and explicitly selected edition/build IDs. Do not select an edition merely by newest filename: that could discard accepted headlines in favor of a fresh neutral draft.

## Implementation sequence

1. **Confirm the selected artifacts.** Read the selected edition and build manifest. Check that the build exists, the edition's build/run IDs agree with the manifests, and its referenced chart specs are present. Read the build report for pending/held charts and validation failures. If artifacts are missing, stop the jobs integration with a clear explanation rather than substituting synthetic data.

2. **Generate an isolated jobs destination.** Use the existing `preview.R --out` option to write the selected briefing to `jobs/work/site-preview/`. This keeps the homepage's chosen edition separate from the release wrapper's rolling `jobs/work/preview/` output. The output includes `index.html`, `library.html`, and local assets. The homepage links to `jobs/work/site-preview/index.html`. This is a local integration target, not a publishing pipeline.

3. **Create the root homepage.** Add `index.html` and narrowly scoped `site/home.css`; add `site/home.js` only if needed for the Lab pause control. Extract the Glass horizon visual treatment rather than loading the mockup router and all twelve themes. Do not overwrite `site/style.css` or `site/renderer.js`, which the jobs briefing already uses. Define the homepage's palette and translucent surfaces once in its stylesheet and document their ownership in `DESIGN.md`.

4. **Wire one live destination.** Use a relative link from Monthly data to the generated jobs briefing. Show “October 2026 data · Draft briefing” only after checking that reference month and status against the selected artifacts. Do not treat the filesystem modification time as the data vintage. For this first static version, updating this label is part of the explicit edition-selection step; do not implement automatic “latest” discovery.

5. **Make holds honest.** Use semantic headings/sections for unavailable areas, plain readable hold labels, and ordinary cursors. Remove hover elevation and clickable styling from held question rows. Keep the translucent appearance. Only actual links/buttons receive pointer and focus states. The Lab's animation does not imply it is available.

6. **Provide a return path from jobs.** Make a small presentation-only extension to `preview.R`: accept an optional `--home-url` argument, render a “Working Questions” link when provided, and preserve current output when omitted. From `jobs/work/site-preview/`, the root homepage is `../../../index.html`. Escape the supplied attribute value. Do not change any chart or edition semantics. This option is proposed here and does not exist yet.

7. **Document the working entry point.** Update the root README with the chosen edition/build, generation command, local server command, and draft status. Update design/behavior context to record Glass horizon as the chosen foundation. Keep the exploration files intact.

## Commands

Run from the repository root. These commands are instructions for the implementer; they were not executed while writing this plan.

Generate the selected briefing using options that already exist:

```sh
Rscript jobs/scripts/preview.R \
  --build-id build-20261106T133612Z-967a \
  --edition jobs/work/editions/jobs-2026-10.yml \
  --out jobs/work/site-preview
```

After implementing the optional return-link argument, use:

```sh
Rscript jobs/scripts/preview.R \
  --build-id build-20261106T133612Z-967a \
  --edition jobs/work/editions/jobs-2026-10.yml \
  --out jobs/work/site-preview \
  --home-url ../../../index.html
```

The current root README's edition-only preview example is incomplete: `preview.R` requires `--build-id`, even when `--edition` is supplied. Correct that example during implementation.

Serve the **repository root**, using a separate port from the existing mockup server:

```sh
python3 -m http.server 8766 --bind 127.0.0.1 --directory .
```

Open `http://127.0.0.1:8766/`. The current port 8765 serves `dashboard_mockups/`, so it will not expose the new root index. Prefer HTTP preview over double-clicking local files.

No new data pull is needed to connect the saved analysis. For a future release, use the established runbook:

```sh
jobs/scripts/release.sh YYYY-MM YYYY-MM-DD
```

The first argument is the data reference month; the second is the actual release date. After that run, choose/review its edition explicitly, regenerate the isolated destination, and update the homepage label. Do not carry October's accepted headlines into a different release. Credentials stay in the local environment or `.Renviron`; never expose them in HTML or JavaScript.

## Acceptance checks

- Root URL loads the new title, exact subtitle, five ordered translucent rows, and three supporting boxes; no mockup switcher, old masthead, background circles, or decorative arrows.
- Employment Situation opens the real generated briefing. All other homepage content is visibly on hold and has no false click affordance.
- Selected edition/build/run IDs agree. Draft and rehearsal warnings, if applicable, remain visible. Missing or stale inputs remain pending rather than appearing current.
- Compare the generated briefing with the existing selected edition: identical lineup, accepted headlines, numbers, units, transformations, captions, and date coverage. No empirical specification changes.
- Test chart hover, date-window controls, PNG download, chart-library navigation, the homepage return link, and browser Back.
- Test desktop and 390px mobile layouts, keyboard focus on real controls, reduced motion, and pause/resume. No clipped text or horizontal page overflow.
- Confirm the new index contains no invented calendar dates or mockup chart values. No request to a data API occurs when loading it.
- Run `Rscript jobs/tests/run_tests.R` after changing the preview generator. Run the premium strict audit with the new homepage files included in its source scope; check any added JavaScript with `node --check`. Report actual commands and results.
- Do not infer “current” from a successful page render. Verify reference period, retrieval vintage, and existing build checks separately.

## Deferred

Question answer pages, other release pipelines, a real calendar feed, Lab visualizations, new chart types, empirical revisions, automated homepage refreshes, public hosting, and edition publishing are outside this first implementation. A local preview is not a public release; generated `jobs/work/` artifacts require a separate packaging decision before deployment.
