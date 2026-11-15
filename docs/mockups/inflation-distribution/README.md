# Inflation distribution design studies

Six review-only mockups: Blue paper, Chart desk, Reading room, Signal, Plum, Gallery. These do not replace the published Lab page. Existing visual context: `docs/DESIGN.md`; no site-wide tokens changed.

Build from the repository root:

```sh
python3 docs/mockups/inflation-distribution/build.py
python3 docs/mockups/inflation-distribution/check.py
```

Open `tmp/inflation-mockups/index.html` directly, or serve the repository and visit `/tmp/inflation-mockups/index.html`. Everything required by the prototype is embedded; no external requests or installation required. The build reads the saved artifact and extracts the unchanged mathematical module from the existing Lab code, so there is no independently maintained copy of the estimator.

## Design and ownership

`style.css` owns exploratory tokens; `:root` reproduces the site's Blue paper palette and local font families. Named body selectors own the six provisional layout/palette variations. Three site-family directions reuse Bodoni/Jost; exploratory Signal and Plum use Jost display, Gallery uses Caslon. Shared markup, controls, plotting, results and exports are identical across themes. No selected production identity is implied.

Native select popups are intentionally platform-owned, matching the existing Lab workflow. Months are labeled selects, not date pickers. `app.js` owns interaction and validation; `#status` owns download feedback; the root stylesheet owns global scrollbar states. This single review page has no accounts, mutations, network loading, server search, or destructive actions.

## Analytical behavior

- Chart form and weighting are independent controls.
- Both dates use the same measure, window, axes, and histogram bin boundaries.
- Tail cropping uses item-count percentiles, independent of chart weighting. The axis spans both dates' central ranges plus a 6% margin. Exact outside-view counts and covered weights are reported. The provisional default is 5% at each end.
- Thresholds are strict inequalities, computed over the full eligible sample. Basket shares normalize over covered weight, explicitly labeled. Equal-to-threshold observations belong to neither strict side.
- Existing coverage floor, seasonal rules, annualization, price endpoints, weight fallback, and density bandwidth calculations are preserved.
- Histograms use 1 pp bins extending over the observed range. This is a display choice for the mockups; the production histogram's overflow bins remain unchanged.
- Density uses all observations. Each date retains its existing automatic bandwidth; different smoothing can affect visual spread comparisons. A common-bandwidth option should be considered before production, without silently changing the estimator.
- Defaults use September 2026 versus September 2025, because October CPI's 12-month sample fails coverage. Measure changes retain selected dates, including unavailable states.
- PNG exports include chart, source, dates, crop disclosure, coverage and calculated threshold results.

## Verification

`check.py` exercises six desktop and mobile layouts, all major controls, threshold validation, tail/weight invariance of statistics, unavailable coverage, comparison removal/restoration, native-select keyboard selection, and actual PNG download. Screenshots and generated HTML live in ignored `tmp/inflation-mockups/`.

## Chart Desk typography follow-up

The user selected Chart Desk's structure and Signal's oversized typography, while retaining the site's fonts. Open `tmp/inflation-mockups/hybrids.html` for three further studies; the original six remain in `index.html`.

- Bodoni headline: oversized left-aligned Bodoni title, Caslon introduction underneath.
- Split headline: two-line Bodoni title with Caslon introduction beside it on desktop.
- Jost headline: oversized centered Jost title, Bodoni chart and section headings.

All share Chart Desk's blue palette, white chart surface, navy controls, and larger Jost result numerals. `body.desk-hybrid` owns the common structure; named selectors own typography and introduction layout. The selected visual base is recorded here without changing the production page. No empirical behavior changed.

Validate these variants with `python3 docs/mockups/inflation-distribution/check.py --hybrids`.

## Standard typography selection

`selected.html` retains Chart Desk with the existing Lab's Bodoni Moda 700 title at up to 2.6rem, Jost chart/section headings and controls. Common ligatures are disabled within this preview: the bundled Bodoni font substitutes `f` + `l` with a joined `fl` glyph, which the user disliked at the exploratory sizes. The original studies remain available. Verify with `check.py --selected`.
