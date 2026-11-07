"""Static chart thumbnails via headless Chrome driving the real renderer (editor/web/worker.html).

One mechanism: a worker page renders each effective spec with site/renderer.js, rasterises the plotted SVG once and POSTs
the PNG back. Cache key = build id + effective spec hash (title and window included) + renderer/theme version + size.
A failed render never blocks writing: the card shows its title and a retry control.
"""
import hashlib
import json
import os
import secrets
import subprocess
import threading
import time
from pathlib import Path

from . import assemble

WIDTH = 560
CHROME_CANDIDATES = [os.environ.get("CHROME_BIN", ""), "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
                     "/Applications/Chromium.app/Contents/MacOS/Chromium", "google-chrome", "chromium", "chromium-browser"]


def chrome_path():
    from shutil import which
    for c in CHROME_CANDIDATES:
        if c and (Path(c).is_file() or which(c)):
            return c
    return None


def renderer_version() -> str:
    return assemble.asset_version()


def thumb_key(build_id: str, spec: dict) -> str:
    blob = json.dumps({"b": build_id, "s": spec, "r": renderer_version(), "w": WIDTH}, sort_keys=True, separators=(",", ":"))
    return hashlib.sha256(blob.encode()).hexdigest()[:24]


class Thumbs:
    def __init__(self, cache_dir: Path, port_getter):
        self.dir = cache_dir; self.dir.mkdir(parents=True, exist_ok=True)
        self.port_getter = port_getter
        self.specs: dict[str, dict] = {}      # key -> effective spec (for generation on demand)
        self.errors: dict[str, str] = {}
        self.pending: list[str] = []
        self.jobs: dict[str, dict] = {}
        self.lock = threading.Lock()
        self.wake = threading.Event()
        self.stats = {"batches": 0, "rendered": 0, "last_batch_s": None}
        threading.Thread(target=self._loop, daemon=True).start()

    def path(self, key: str) -> Path:
        return self.dir / f"{key}.png"

    def register(self, key: str, spec: dict):
        self.specs[key] = spec

    def want(self, key: str) -> str:
        """returns 'ready' | 'queued' | 'error' | 'unknown'"""
        if self.path(key).exists(): return "ready"
        if key in self.errors: return "error"
        if key not in self.specs: return "unknown"
        with self.lock:
            if key not in self.pending:
                self.pending.append(key)
        self.wake.set()
        return "queued"

    def retry(self, key: str):
        self.errors.pop(key, None)

    def _loop(self):
        while True:
            self.wake.wait(); time.sleep(0.15)       # coalesce a burst of visible rows into one browser launch
            self.wake.clear()
            with self.lock:
                batch = self.pending[-16:][::-1]            # most recently asked (visible) first; the rest stay queued
                self.pending = self.pending[:-16]
            if not batch: continue
            try:
                self._run(batch)
            except Exception as e:                    # never let a render failure kill the worker thread
                for k in batch:
                    if not self.path(k).exists(): self.errors[k] = f"render failed: {e}"
            with self.lock:
                if self.pending: self.wake.set()

    def _run(self, batch: list):
        exe = chrome_path()
        if not exe:
            raise RuntimeError("Chrome not found (set CHROME_BIN)")
        job = secrets.token_hex(6)
        self.jobs[job] = {k: self.specs[k] for k in batch}
        url = f"http://127.0.0.1:{self.port_getter()}/worker.html?job={job}"
        t0 = time.time()
        try:
            subprocess.run([exe, "--headless=new", "--disable-gpu", "--no-first-run", "--no-default-browser-check", "--hide-scrollbars",
                            f"--user-data-dir={self.dir / '.chrome-profile'}", f"--window-size={WIDTH},800",
                            "--virtual-time-budget=30000", "--dump-dom", url], capture_output=True, timeout=90)
        finally:
            self.jobs.pop(job, None)
        for k in batch:
            if not self.path(k).exists() and k not in self.errors:
                self.errors[k] = "thumbnail was not produced"
        self.stats["batches"] += 1; self.stats["rendered"] += len(batch); self.stats["last_batch_s"] = round(time.time() - t0, 2)

    def store(self, key: str, data_url: str):
        if not data_url.startswith("data:image/png;base64,"): raise ValueError("not a PNG data URL")
        import base64
        raw = base64.b64decode(data_url.split(",", 1)[1])
        if raw[:8] != b"\x89PNG\r\n\x1a\n" or len(raw) > 4_000_000: raise ValueError("bad PNG")
        tmp = self.dir / f".{key}.tmp"; tmp.write_bytes(raw); os.replace(tmp, self.path(key))
