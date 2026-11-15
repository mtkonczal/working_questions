"""Jobs collection adapter: the base class plus the rules jobs adds.

1. A validated release pointer (collections/jobs/work/released.json, written by release.sh) names the build before a scan is tried.
2. Rehearsal builds are rejected outright (config.yml: editor.allow_rehearsal_preview is false).
Spec resolution (headline and window) is owned by R (collections/_shared/scripts/resolve.R, collections/jobs/R/hooks.R);
this module resolves WHICH build to use and calls R in batch. No network, no recalculation, no build modification.
"""
import hashlib
import json
from pathlib import Path

from .base import (BUILD_RE, MONTH_RE, ROOT, RUN_RE, BuildError, BuildRef, CollectionAdapter, _edition_field, _json, verify_hashes)  # noqa: F401


class JobsAdapter(CollectionAdapter):
    HAS_LIBRARY = True
    STAGED_PREFIX = ""                 # staged effective editions keep their historical name: <build id>.yml

    def pointer_path(self, root: Path = ROOT) -> Path:
        return root / "collections/jobs/work/released.json"

    def select_build(self, root: Path, notes: list) -> BuildRef:
        """Validated pointer first; otherwise scan (newest reference month, then build time, then id)."""
        ptr = self.pointer_path(root)
        if ptr.is_file():
            try:
                data = _json(ptr)
                ref = self.validate_build(data["build"], root)
                if ref.run_id != data.get("run") or ref.reference_month != data.get("reference_month"):
                    raise BuildError("pointer disagrees with manifests")
                ref.source = "pointer"
                return ref
            except (BuildError, KeyError, ValueError) as e:
                notes.append(f"released.json rejected ({e}); scanned builds instead")
        return super().select_build(root, notes)

    def write_pointer(self, build_id: str, root: Path = ROOT) -> dict:
        """Called by release.sh after a successful full release. Refuses anything that is not eligible."""
        ref = self.validate_build(build_id, root)
        data = {"build": ref.build_id, "run": ref.run_id, "reference_month": ref.reference_month,
                "manifest_sha256": hashlib.sha256((self.builds_dir(root) / build_id / "manifest.json").read_bytes()).hexdigest(),
                "written_at": ref.built_at}
        tmp = self.pointer_path(root).with_name("released.json.tmp")
        tmp.write_text(json.dumps(data, indent=2) + "\n")
        tmp.replace(self.pointer_path(root))
        return data


ADAPTER = JobsAdapter("jobs")
NAME, HAS_LIBRARY = ADAPTER.name, ADAPTER.HAS_LIBRARY
validate_build, resolve_build, find_edition, stage_effective_edition = ADAPTER.validate_build, ADAPTER.resolve_build, ADAPTER.find_edition, ADAPTER.stage_effective_edition
chart_csv, run_resolver, _scan, write_pointer = ADAPTER.chart_csv, ADAPTER.run_resolver, ADAPTER._scan, ADAPTER.write_pointer
