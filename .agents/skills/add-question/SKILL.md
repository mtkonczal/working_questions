---
name: add-question
description: Add a Working Questions editorial question (add_question), from an editable story and chart collections through a local preview or dated edition. Use when adding a question to this site's editor, homepage, or question archive.
---

# Add a Working Questions question

Work from the repository root. Read the repo instructions, `editor/README.md`, and the working and frozen stories for the closest existing question. DoorDash demonstrates a new collection and offline annual build. Immigration-jobs demonstrates a tracker with fixed exposure weights and changing outcomes. Use `git log -p -- <relevant paths>` when a plan and implementation disagree. The current editor, tests and published pages establish the contract.

## Register the page and write the story

- Keep the requested public title. Choose a stable slug. Check both registries for an existing entry before editing. In `editor/pages.yml`, give the page its ID, title, `kind: question`, route `questions/<slug>`, story path `content/questions/<slug>/story.md`, and allowed collections. This makes it available in the editor.
- Run `python3 -m editor questions add <slug> --title "<title>" --summary "<one line>"` for a new question. This creates the separate reader registry entry as a draft. An existing placeholder may already be current.
- Write the reader-facing answer in Markdown. Lead with a dated observation, organize evidence under descriptive level-two headings, and explain the assumptions that change interpretation. Place each graphic on its own line as `{{chart collection/chart-id}}`; optional `window=<id>` must exist in that spec. Use the chart-text skill for chart titles, subtitles and captions. The story parser accepts a limited Markdown vocabulary. Quarto can supply research inputs; live question pages are assembled by the editor. For a separate hand-authored Lab experience, link to it from the story.

## Supply evidence the editor can resolve

Reuse existing chart IDs and validated builds when they answer the question. A question may use several collections. For new data, follow `collections/cex/scripts/build.R` and its chart YAMLs. Register the collection under `collections:` in `editor/pages.yml`. The empty mapping selects the generic adapter. Set human-readable source and period labels in the collection config.

Keep retrieval separate from the offline R build. Preserve timestamped inputs, source series IDs, actual observation dates, and hashes. Preserve the user's specification and document units, seasonal adjustment, deflators, population, weights, and time aggregation where relevant. Check headline figures against the chart rows and reproduce a source analysis before extending it. Date specific findings so a later graphics refresh leaves the prose intelligible.

A build needs a completed run manifest and matching build manifest, registered chart IDs with built results, per-chart spec, metadata and downloadable CSV, and verified SHA256SUMS. Use the shared utilities and resolver. Give the question a short, executable rebuild/refresh recipe when adding a source. Prefer existing renderer types. When a requested interaction needs a new type, implement it in the shared renderer so editor thumbnails, preview, reader page, and downloads can use the same spec. Inspect the chart at phone and desktop widths and exercise controls, CSV and PNG exports.

## Preview, publish and place on the homepage

1. Run `python3 -m editor preview --page <slug> --out <temporary-directory>`. Verify that the editor resolves every placement against the expected build, the shared masthead and chart controls appear, and the comparison shown matches the underlying data.
2. For a local edition, publish through the editor or follow `collections/cex/scripts/publish.py`: resolve each collection, run the shared strict publish gate, then call the publisher. For a preview-only request, stop at preview. The publisher generates the dated public page, status, the question's stable latest page (`public/questions/<slug>/index.html`, a copy of the newest snapshot, not a redirect) and frozen story, edition record, title overrides and per-collection builds. Leave generated metadata and HTML to the publisher.
3. When adding the question to the homepage, run `python3 -m editor questions current <slug>`. Supply `--position N` only when placement is intended; the default appends. Match the registry’s order, title and link in the baked question list in `public/index.html`. The CLI regenerates the archive and JSON index. Confirm the stable latest page (`questions/<slug>/index.html` has the content itself, no meta refresh, and its Edition dropdown marks the newest snapshot `(latest)`), dated edition, archive search, and homepage fallback from disk. A public link needs a published snapshot. Always link to the stable `questions/<slug>/index.html`, never to a dated snapshot folder; dated folders are reached only from the Edition dropdown.
4. Run `editor/.venv/bin/python -m unittest editor.tests.test_questions`. If a shared renderer or asset changed, the asset hash changes. Use the standard offline `python3 -m editor rebuild-site` and inspect the generated diff; verify existing release content and frozen inputs. Report which validations actually ran. Local publication writes the repo’s static site. External deployment is a separate action.

For later data-only updates use `python3 -m editor questions refresh <slug>`. It checks the newest eligible build and carries forward the last published prose and saved PNG titles, preserving unpublished draft edits. Graphics and text carry separate update times. Publishing again the same New York day replaces that day's snapshot. A later day creates a new dated edition.

## Decisions checked against history

- `934e152`, `73234ab` established dated snapshots, the reader registry, and homepage links for published editions.
- `089f3c3`, `f134ee7` established explicit graphics refresh and the shared publish gate.
- `ed28f91`, `f31b7c1`, `85cf71e` show the immigration and DoorDash authoring, collection and publication paths.
- `798e266` removed the five-question cap. Preserve the current lineup when appending a question.
