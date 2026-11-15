# Prototype UI ownership

Business evidence: repository distribution.md and existing piece.js own sample, annualization and availability. Current user decisions own chart-first order, separate form/weighting controls, comparison overlays and display-only tails. README.md records remaining provisional display choices.

## Canonical UI Map

| Capability | Canonical owner | Source of truth | Allowed variants | Verification |
|---|---|---|---|---|
| Select/Listbox | Native HTML select | shell.html, existing Lab | Platform-owned popup | check.py keyboard and selection |
| Date | Native month select | app.js month list | Current and comparison | check.py |
| Form | Labeled native inputs and calculate handler | app.js | Strict above or below | check.py validation |
| Scrollbar | Global stylesheet | style.css | Theme colors | Browser review |
| Toast | Persistent status region | shell.html #status | Export success/error | check.py download |

No CRUD, authentication, table selection or remote operations. Threshold edits become committed only on Calculate shares or Enter. Changing other chart settings recomputes the committed threshold. Invalid thresholds preserve the last valid results and focus the invalid input. Missing data displays its reason and disables export; changing the month recovers. No silent date substitution on measure/window changes.
