"""Publish the latest validated rates build through the standard question pipeline."""
from pathlib import Path
from tempfile import TemporaryDirectory

from editor import registry, service

pages, _ = registry.load()
page = pages["interest-rates"]
text = page.story_path.read_text()
ref = service.ADAPTERS["rates"].resolve_build(service.ROOT)
refs = {"rates": ref}
problems = service.publish_problems(page, text, refs, strict=True)
if problems:
    raise SystemExit("\n".join(problem["message"] for problem in problems))
stage_root = service.ROOT / ".editor-work"
stage_root.mkdir(exist_ok=True)
with TemporaryDirectory(dir=stage_root) as stage:
    result = service.publish(page, text, refs, service.story_sha256(text)[:15], Path(stage))
print(f"Published {page.route}/{result['snapshot_date']}/ from {ref.build_id}")
