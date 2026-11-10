> Paths in this document predate the November 2026 restructure (`collections/`, `public/`, `content/releases/`); see the root `README.md` for the current layout.

# Working Questions Editor
## Implementation plan for the current briefings and question pages

### 1. Directory and URL decision

Use **/updates/jobs/** for the current Employment Situation briefing. The author selected this address. A reader can bookmark it now and see the next briefing at the same address. Use the same convention for future release families, such as /updates/cpi/ and /updates/pce/. Long-running editorial questions get /questions/<slug>/. A page ID, its URL, and the chart collections it uses are separate fields. A labor-market question can cite the jobs collection without becoming a monthly release.

Keep the R jobs project in its current location. Moving it would disturb release commands, registry paths, tests, and data provenance for no editorial benefit. The repository already serves a root homepage and calendar. For the first implementation use real directory indexes under that same local document root. Later hosting can serve an allowlisted static export of the reader files.

Proposed layout, with Jobs as the first working page:

```text
index.html                         existing homepage
site/                              existing shared theme, renderer, vendored JS
calendar/                          existing schedule, coverage config and build
jobs/                              existing R pipeline, registry, tests and runs
  work/builds/<build-id>/           immutable chart specs, data and manifests
  work/editions/                    existing edition metadata and reviewed titles
editor/                            local authoring tool, Python and browser assets
  __main__.py                      python3 -m editor
  pages.yml                        registered pages, routes and chart collections
content/
  updates/jobs/story.md             canonical editable Jobs story
  questions/<slug>/story.md         created when that question is active
.editor-work/                      ignored previews, thumbnails and staging
updates/jobs/
  index.html                       reader-facing current briefing
  library.html                     current jobs chart library
  assets/                          versioned static assets for this output
questions/<slug>/index.html         future reader-facing question
```

Only add Jobs to the initial page registry. The future paths above illustrate how to add pages. Preserve the existing homepage holds until those pages have real content. Keep editorial source in version control. Treat local build data and runs according to the existing backup policy. A clean clone may lack these artifacts even if it can serve the already generated HTML.

### 2. What the author does

1. Run the usual release command when new data are needed. It still fetches, calculates, checks and writes immutable artifacts. Run the editor independently with the proposed command `python3 -m editor` from the repository root. Optional shortcut: `python3 -m editor --page jobs`.
2. The Python process serves a local browser editor on loopback. Its opening page lists the registered titles. Selecting a title opens the draft with the available data period, build time, and save state visible. An occupied port should yield a usable alternative and print the actual URL.
3. Type in a continuous Markdown writing surface. Keep a chart picker beside it with title, small preview, topic, and availability. Search by title or ID. Save the insertion point when focus moves to the picker. Clicking a thumbnail places a chart on its own line at that point. In the middle of a paragraph, split at the caret and preserve the text on both sides. Return focus below the inserted chart. Permit adjacent charts.
4. Give each inserted chart a static inline card with title, rough thumbnail, and, where supported, a time-window selector. Move it up or down, remove it, or undo the edit. Remove affects only that occurrence. Keyboard users can insert and reorder too. Typing, paste, selection and undo across chart boundaries are part of the first implementation.
5. Autosave locally. Preview opens the full reader page with working charts, tooltips, available date controls, PNG downloads and a link to the library. Publish explicitly replaces the current reader edition. Here “publish” means updating the locally generated reader files. Remote deployment is a separate future choice.

### 3. Existing code to reuse

- `jobs/scripts/release.sh` produces the run, build, scratch preview and latest pointer. Preserve its CLI and its ability to run without the editor. The existing latest pointer has an absolute edition path from a previous checkout. Resolve IDs beneath the current repository and validate them.
- `jobs/scripts/build.R` and `jobs/R/` own calculations, data checks, chart statuses and specs. The editor consumes saved outputs offline. An editorial change must not fetch BLS data, recalculate series, or modify a build.
- `jobs/scripts/preview.R` currently reads a build and matching edition, embeds specs in HTML, applies headline overrides to spec copies, and writes a briefing and library. Its default output and legacy edition-only invocation should keep working. Factor its HTML/card assembly into reusable functions, or add a story input to this script. Preserve the existing build-ID mismatch check.
- `site/renderer.js` consumes the spec on each mount. Reuse the page shell, renderer, chart controls and title/PNG behavior. The current briefing keys its embedded specs and element IDs by chart ID alone. Change **story mounts** to key by occurrence so the same chart can appear twice with different views. The library can keep using chart IDs.
- `jobs/work/editions/jobs-2026-10.yml` is the selected editorial starting point. Its assessment is empty and some chart headlines have been accepted for October. It is still a draft. `jobs/work/site-preview/` is generated output. Use it for comparison only.
- `index.html`, `calendar/config/coverage.csv`, `calendar/R/build_calendar.R`, and the README/UX contract contain dependencies on the current URL or release label. Include these in the cutover.

### 4. Content format and editor contract

Use one Markdown source per page. Choose a reversible directive that occupies its own block. For example, this proposed file represents two distinct placements:

```markdown
The unemployment rate is the first measure I want to look at.

{{chart jobs/jobs-unemployment-rate window=12m}}

A longer window puts that movement in context.

{{chart jobs/jobs-unemployment-rate}}
```

The first name identifies the collection, the second the collection's stable chart ID. The optional window is an ID offered by that chart. Omitting it inherits the chart default. The author inserts both through the picker. The saved file should be understandable in a plain text editor.

A practical implementation is a Markdown source editor with block decorations. The underlying document remains text. A decoration displays the complete directive as one selectable, non-editable card. Insert, move, remove and change-window operations are ordinary undoable document transactions. Select an editor component that supports these operations and local asset bundling. Prove typing and undo with two adjacent cards before implementing the full shell. Avoid reconstructing Markdown from arbitrary contenteditable HTML on every save.

Define the supported Markdown subset explicitly: paragraphs, headings, emphasis, links, lists, blockquotes and code. Disable raw HTML in authored prose. Parse directives only at block boundaries outside fenced code and other literal contexts. Preserve unrecognized source on load and save, with a visible diagnostic before publishing. A blank story is a valid draft. Never silently drop prose, malformed directives, unknown chart IDs, or charts absent from the newest build.

The registry supplies stable page ID, title, route, source path and allowed collections. Validate unique IDs/routes and paths under their designated roots. Use a thin collection adapter for chart list, build selection, manifest lookup, chart spec and review metadata. The initial adapter is Jobs. A future CPI adapter can read a different build layout. A question using multiple collections resolves one build per collection and displays each source period. Keep the generic editor independent of Jobs filenames.

### 5. Data refresh, headlines and time windows

| Event | Required behavior |
| --- | --- |
| Open the Jobs draft after an eligible new build | Read the new manifest, resolve the same placements, refresh thumbnails, and show the old and new reference months/build IDs. Preserve the text and order. The public page changes only on Publish. |
| Rebuild twice for the same release | Select the newest eligible completed build for that reference month. Invalidate thumbnail caches even if the chart ID is the same. Keep an explicit notice to review figures and release-specific headlines before publishing. |
| Advance to the next reference month | Use the new month's data and expose its date. Preserve chart selections, prose, and window choices so the author can revise the story. October-only accepted headlines must not carry forward as November headlines. |
| Chart is pending, held, or omitted | Show the actual status and reason for this build in the picker, story placement, and preview. A subset build should not automatically displace the regular release build. Never fill a current slot with a previous observation or cached thumbnail. |
| Choose Last 12 months on one card | Update the card's source directive, thumbnail and default view in preview. Keep the full underlying spec data for the reader's own controls. Choosing Use chart default clears the override. |
| Change a shared chart default | Inherit the new default when the draft follows a build containing that definition. An explicit placement override persists. The published static output changes at the next publish. |

Define “latest” narrowly. Prefer a validated pointer explicitly produced by the normal full release workflow after a successful build. Resolve build → run → reference month using the manifests. Reject rehearsal artifacts, missing manifests, invalid hashes, and regressions to an older reference month. Choose by reference month then build timestamp, with deterministic tie handling. Per-chart pending states are legitimate. A pointer to an unsuccessful run or an arbitrary most-recent directory is insufficient. When no eligible build can be resolved, keep the text editable and show the failure. If a newer build arrives during editing, refresh the draft with a visible notice on reopen or explicit refresh. Keep an open preview pinned to its resolved IDs.

For Jobs, use the curated edition corresponding to the resolved release. Preserve its title overrides, review attribution and neutral titles. On a same-month rebuild create an effective edition matching the new build and run in staging. Do not overwrite the curated edition or bypass its ID checks. Mark previously reviewed claims as needing review if underlying figures changed. On month rollover use that month's editorial metadata or neutral titles. Distinguish the commentary review date from the data period and retrieval vintage.

The unemployment-rate spec already offers `24m`, `12m`, and `max`, and defaults to `24m` in `jobs/R/calculations/headline_revisions.R`. Resolve each placement by copying the spec, applying the edition headline, then choosing its effective default window. Give that same spec to the thumbnail and reader renderer. Preserve the calculated rate, units, missing months, captions, recession bands and all data. Discover available windows from the spec. Hide the control for charts without a time axis or date-window support. If a saved window disappears in a later build, flag the affected card and let the author choose a valid window or clear it.

### 6. Thumbnail and preview implementation

Start with one mechanism for generating static previews from the existing renderer. As a candidate, use a local browser worker to render at a fixed size with bundled assets and capture just the plotted figure once. Cache by build ID, effective spec hash (including title and window), renderer/theme version, and thumbnail size. Populate visible picker rows first. Reuse the same cached image for an inline card with the same settings. Captions and titles can remain selectable HTML. The current Jobs build stores spec JSON and CSV, so budget for thumbnail generation. Measure cold and warm behavior on the October build before committing to a browser dependency. A temporary thumbnail-generation error should show the title and a retry affordance and must not block writing.

Have the Python service parse the saved story into ordered prose and chart placements. Render Markdown with a single local parser and pass sanitized prose and placement data to HTML assembly through a structured temporary file. R retains ownership of Jobs-specific spec resolution or exports the effective specs for the shared assembler. Choose one owner of each transformation. Keep a single implementation of title and window resolution across thumbnails, preview and publication. Bundle dependencies locally so authoring and preview work without network access after installation.

### 7. Local saving and publication

- Expose only registered pages, their allowed charts, editor assets, thumbnails and previews through the editor service. Bind to loopback and restrict write requests to the local editor origin. Accept page IDs and structured inputs. Construct file paths and subprocess argument lists server-side.
- Save story text with a revision token and same-directory atomic rename. Debounce frequent saves and flush before preview, publish or navigation. On a stale revision from another tab or external edit, preserve the unsaved buffer and offer reload or recovery. Distinguish Saving, Saved and Save failed.
- A preview records the story revision, resolved build IDs, edition metadata and effective chart settings. Publish uses that exact preview or requests a fresh preview if the draft or active data changed. Record the reference month, run/build IDs, content hash and publication time. Do not infer review from an automated release step.
- Prepare and validate a complete candidate before activating it. Use immutable versioned assets and library targets with a single atomic replacement of the briefing entry file as the commit point. Keep a stable library URL for navigation. Ensure a failed publish leaves the prior briefing and its referenced assets usable. Keep temporary generations only as needed for in-flight readers and recovery. This creates one public current briefing per category with no monthly archive interface.
- The page header, footer and homepage status should distinguish draft from published and identify the actual reference period. The current preview hardcodes draft wording and noindex. Make these mode-aware. Keep editor and private preview URLs out of reader navigation.

### 8. Cutover and implementation order

1. **Establish the reader route.** Generate the selected October draft with its existing chart lineup in staging. Verify the new route, assets, chart library and home link from a repository-root HTTP server. For a file at updates/jobs/index.html the relative path to the homepage is ../../index.html. Keep “Draft” on the first migrated page. Route migration alone confers no editorial approval.
2. **Migrate links together.** Update the homepage Employment Situation link. Change calendar coverage to the root-relative file path `updates/jobs/index.html`, rebuild its JSON and JS from the existing calendar snapshots, and check calendar → Jobs in both calendar views. Preserve date/status labels. Readers can use the directory URL over HTTP. If offline file opening is supported, use explicit relative index.html filenames in the generated links. Verify the old site-preview path has no remaining active inbound links before retiring it. Update README and UX-CONTRACT with the new source and output ownership.
3. **Implement the shared story format and Jobs adapter.** Seed the October story once from the curated edition, retaining chart order, existing assessment/findings if present, and titles. Protect an existing story from regeneration. Test a paragraph, two charts, and two more paragraphs through the full static preview. Keep the edition-only CLI for legacy callers.
4. **Build the local editor around that working path.** Add page selection, Markdown editing, chart insertion, saved-window override, move/remove, undo, autosave and static thumbnail generation. Apply the existing site design conventions to reader pages. Use compact controls and visible focus in the editor. A narrow window should still permit chart insertion without losing the caret.
5. **Connect refresh and publish.** Establish the eligible release pointer, add stale-data and headline-review notices, and implement staged publication. Drive homepage and calendar analysis labels from the activated briefing's metadata or regenerate them as an explicit cutover step with retry on failure. A draft autosave must never advance those reader labels.
6. **Verify extensibility.** Register a second page in a temporary fixture using the Jobs collection and a separate story. Add a fixture second collection to exercise a cross-collection question. Confirm that the editor can select both pages and prevent state, chart windows, or prose leaking between them. Future real pages should need a registry entry, a story, and an adapter only if they introduce a new data source.

### 9. Acceptance checks for the implementation handoff

| Exercise | Expected result |
| --- | --- |
| Launch editor and open Jobs with the network unavailable | Saved story, available charts and full preview use local artifacts. No API key needed. |
| Click a chart between two paragraphs, insert another immediately below, undo and redo | Text/order survive; focus is useful; save/reopen reproduces the arrangement. |
| Insert unemployment twice, set the first view to 12 months and the second to 24 | Distinct mounts, correct initial windows, matching thumbnails and working PNG downloads. Changing a reader control never edits the draft. |
| Check displayed data against the saved spec/CSV | Same values, units, reference month, seasonal adjustment, population and missing observations. The horizon is a display preference only. |
| Reopen after a newer eligible build and after a month rollover | Same placements resolve to new data. Review notice identifies the change. The old month's headlines do not silently roll over. |
| Simulate a blocked chart, partial test build, missing build, and stale absolute latest pointer | Each produces a visible status or a deterministic valid selection. No stale thumbnail is shown as current. |
| Edit while another tab saves; interrupt a save or a publish | Unsaved work is recoverable, and the last complete reader page still opens. |
| Open homepage → Jobs → library → homepage and calendar → Jobs | Correct routes, labels, assets, period and provenance. Verify direct load of /updates/jobs/ and serving under a project URL prefix. |
| Publish after a build arrives between preview and publish | Prevent silent substitution. The author can preview the new data and explicitly publish that version. |
| Run existing Jobs tests and a before/after library comparison | Legacy preview command, neutral library titles, pending/held reasons, windows, tooltips, exports and data calculations still work. |

Use saved fixtures for new tests and run the existing suite with `Rscript jobs/tests/run_tests.R`. Document the exact editor dependency setup, launch command, static preview command, and Jobs release workflow in the implementation PR. Record which checks actually ran. The deliverable for v1 is one working editor and one current Jobs page, with a repeatable path to the next release or question.
