"""CPI collection adapter: the base class plus the two rules CPI adds.

1. A REHEARSAL build is eligible for preview (that is what the rehearsal is for) but is flagged, and the publish path refuses it.
2. Known-gap preview_only: a stale run whose only missing input is the 12-month effect because the prior-year month was never
   collected may be edited, never published, until the frozen review confirms every available BLS reconciliation check passes.
Spec resolution is owned by R (collections/_shared/scripts/resolve.R). No network, no recalculation, no build edits.
"""
from pathlib import Path

from .base import (BUILD_RE, MONTH_RE, ROOT, RUN_RE, BuildError, BuildRef, CollectionAdapter, _edition_field, _json, verify_hashes)  # noqa: F401


class CpiAdapter(CollectionAdapter):
    HAS_LIBRARY = True
    ALLOW_REHEARSAL_PREVIEW = True
    label = "CPI "

    def check_status(self, m: dict, run: dict, bdir: Path, root: Path):
        if m.get("run_status") == "complete":
            return False, []
        # A known missing annual denominator must not make the draft silently fall
        # back to last month. Allow editing only; retain the publication block.
        import yaml
        cfg = yaml.safe_load((root / "collections/cpi/config.yml").read_text())
        month = run["reference_month"]
        denominator = f"{int(month[:4]) - 1:04d}{month[4:]}-01"
        gaps = {str(x) for x in cfg.get("known_gaps", {}).get("index_months", [])}
        inputs = {x["input"]: x for x in run.get("inputs", [])}
        missing = {k for k, x in inputs.items() if x.get("required") and not x.get("present")}
        current = {"index_sa", "index_nsa", "weight_1m", "effect_1m_sa"}
        preview_only = (m.get("run_status") == run.get("status") == "stale"
                        and denominator in gaps and missing == {"effect_12m_nsa"}
                        and all(inputs.get(k, {}).get("present") is True for k in current))
        if not preview_only:
            raise BuildError(f"run status is {m.get('run_status')!r}, not complete")
        # Clear the expected-gap block only when the frozen review confirms that
        # every available check passes and the sole empty check is annual effects.
        review_path = bdir / "review.json"
        review = _json(review_path) if review_path.is_file() else {}
        recon = review.get("reconciliation", {})
        checks = recon.get("summary", [])
        expected = {"T6 relative importance", "T7 relative importance", "T6 1-month percent change",
                    "T7 12-month percent change", "T6 effect on all items", "T7 effect on all items",
                    "T6 median standard error", "T7 median standard error"}
        reviewed = (review.get("run_id") == m.get("run_id")
                    and review.get("reference_month") == run["reference_month"]
                    and review.get("all_items_ri_ok") is True
                    and recon.get("mismatches") == []
                    and {x.get("check") for x in checks} == expected
                    and len(checks) == len(expected)
                    and all((x.get("n") == 0 if x["check"] == "T7 effect on all items"
                             else x.get("pass") is True and x.get("n", 0) > 0) for x in checks))
        note = ("Known data gap: October 2025 was not collected; published October year-over-year effects are unavailable. All available BLS reconciliation checks pass."
                if reviewed else "DRAFT ONLY: published 12-month effects are unavailable because the prior-year month is a known data gap. Publication remains blocked pending validation review.")
        return not reviewed, [note]

    def pick_build(self, ok: list):
        """Newest reference month, then a NON-rehearsal build over a rehearsal one for the same month, then build time, then id."""
        return max(ok, key=lambda r: (r.reference_month, not r.rehearsal, r.built_at, r.build_id))

    def edition_notes(self, ref: BuildRef, staged, needs):
        if staged:
            ref.notes.append(f"Rebuild for {ref.reference_month}: the curated edition was applied to build {ref.build_id}." + (f" {len(needs)} headline(s) whose figures changed are marked PROPOSED." if needs else ""))


ADAPTER = CpiAdapter("cpi")
NAME, HAS_LIBRARY = ADAPTER.name, ADAPTER.HAS_LIBRARY
validate_build, resolve_build, find_edition, stage_effective_edition = ADAPTER.validate_build, ADAPTER.resolve_build, ADAPTER.find_edition, ADAPTER.stage_effective_edition
chart_csv, run_resolver, _scan = ADAPTER.chart_csv, ADAPTER.run_resolver, ADAPTER._scan
