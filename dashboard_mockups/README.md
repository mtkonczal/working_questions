# Dashboard directions

Open http://127.0.0.1:8765/#gallery while the preview server is running. Or open `index.html` directly; navigation and graphics are buildless and offline. Clipboard access depends on browser permissions.

To restart from the project root:

```sh
python3 -m http.server 8765 --bind 127.0.0.1 --directory dashboard_mockups
```

## Eight directions

| Direction | Design question | Tradeoff |
| --- | --- | --- |
| Briefing | Can five questions and the release calendar fit into a calm daily reading surface? | Recommended foundation; familiar but intentionally restrained. |
| Question index | How little can the homepage show and still be useful? | Fastest scanning; graphics appear only after entering an answer. |
| Evidence atlas | Can a glimpse of each graphic make the questions more inviting? | More visual texture and a longer page. |
| Field notes | Should this feel like an economist's personal notebook? | Strong authorial character; less compact. |
| Daily focus | Can release day have a clear lead without hiding other questions? | One question gets disproportionate space; editorial selection required. |
| Paper layers | Can depth suggest opening research files? | CSS 3D navigation, flat evidence. More flourish than everyday use needs. |
| Moving question | Can type carry the expressive gesture? | Intro motion and a subtle moving word; fixed question targets. |
| Observatory | Can a dark, spatial treatment remain credible? | Decorative rotating wireframe; more atmosphere, less resemblance to the existing site. |

Every direction has five question pages, six release walkthroughs, a graphic gallery, six graphic permalinks, and a month/day calendar. All use shared JavaScript components. View Transitions progressively enhance navigation. OS reduced-motion and a pause button suppress animation.

## Suggested final interaction

Use Briefing's hierarchy, Question index's restraint, and Paper layers' sense of opening a page, with much less perspective in the final version. Maintain stable question URLs. A share action should link to the whole argument, not open a modal or copy a transient chart selection.

Production route proposal: `/dashboard/questions/labor-market/`, `/dashboard/releases/employment-situation/`, and `/dashboard/graphics/job-finding/`. These can be rendered as Quarto pages with optional JavaScript transitions. The current hash routes are local prototype destinations, not public share links. Nothing has been deployed or integrated into the live site.

Question page: claim to test → reviewed short answer → evidence in reading order → counterargument/limitations → what changes the assessment → sources and vintage. Keep commentary review dates independent from automatic data updates. Add dated snapshots for citations. One chart ID should own the visual, methods, and validated vintage in both question and release contexts.

Calendar: agency, release, reference period, Eastern time, and an explicit link to either an available walkthrough or an external source. Production refresh status should distinguish source release, validated chart refresh, and editorial review. Unknown dates must remain unknown.

## Scope and evidence

Reviewed both research audits, both sets of designer proposals and question lineups, their briefs, preview page structures, and contact sheets covering all 60 supplied PNGs. The two `design_exploration` reports are byte-identical copies of the reports in `dashboard_graphics_research`. The prior research run log is a generated execution trace; its header and conclusion were inspected, not every tool trace re-audited. Existing site stylesheet and Quarto configuration were read for visual context.

The four locked questions are retained. Tariffs is a proposed fifth, not an editorial decision for launch. The question/release graphic associations in this study demonstrate navigation, not a finalized empirical registry. The six SVG graphics are deterministic, synthetic layout fixtures. Calendar dates are invented fixtures. No economic pipeline, download, empirical specification, or existing graphic was altered.

## Verification

- `node --check dashboard_mockups/app.js`: passed.
- Premium strict static audit: zero findings, saved in project-root `premium-audit.json`.
- DESIGN.md lint: zero errors; three nonblocking unused-token warnings. Runtime mappings are documented in DESIGN.md.
- Browser: all eight directions checked at 1440px and 390px; five question links, calendar, six release links; no horizontal page overflow. JSON checks and desktop screenshots are in `evidence/`.
- Exercised all five question routes and six release routes; graphic permalink and method disclosure; browser Back; keyboard Enter navigation; skip link and focus target; copy-link success; month navigation; empty calendar date/month; reset filter; motion pause/resume.
- Runtime reduced-motion OS emulation, clipboard-denied path, download completion, screen-reader review, and cross-browser checks were not performed. Reduced-motion and clipboard failure handling were inspected in source.
- No backend, data loading, deployment, production release schedule, or empirical output validation is included.

There was no existing application build, formatter, or test framework in this project. No new framework dependency is required.

## Four glass follow-ups

The gallery now includes twelve directions. Open `#glass-wide` (Glass horizon), `#glass-night` (Night horizon), `#glass-desk` (Glass desk), or `#glass-studio` (Open studio). The first two place the three tools underneath the questions; the latter two place them alongside. All five question links are translucent horizontal rows, stacked top to bottom. The Lab has a shared rotating motif and a placeholder destination, with no new data visualizations.

Follow-up verification: syntax and strict audit pass; all four checked in Chromium at 1440px and 390px with five question links, no horizontal overflow, and no clipped question content. Browser interaction checks passed for keyboard question navigation, calendar day/empty/month states, Lab navigation, reduced motion, pause/resume, and twelve gallery destinations. Screenshots are in `evidence/glass-*.png`. No backend or new empirical data is involved. The standalone DESIGN lint executable was unavailable for this follow-up.
