#!/usr/bin/env python3
"""
Capture real App Store screenshots for many languages on connected devices.

For each device (iPhone + iPad in parallel) and each batch of languages:
  1. push Scripts/l10n/scenarios/<code>.json → app tmp/Scenarios/<code>.json (demo content)
  2. launch the DEBUG app with --capture-screenshots --capture-langs <batch>
  3. wait for the batch's last screenshot, then pull everything into
     AppStoreAssets/RawScreenshots/<iPhone|iPad>/<code>/

    python3 Scripts/capture_store_screenshots.py                 # all store languages
    python3 Scripts/capture_store_screenshots.py --langs de fr   # subset
"""
from __future__ import annotations

import os

import argparse
import pathlib
import subprocess
import sys
import threading
import time

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "Scripts"))
from poster_i18n import STORE_LANGS  # noqa: E402

BUNDLE = "com.zonghangfu.translateme"
SCENARIOS = ROOT / "Scripts/l10n/scenarios"
RAW = ROOT / "AppStoreAssets/RawScreenshots"
# Device UDIDs come from the environment (never commit them):
#   GLOSE_IPAD_UDID=...  GLOSE_IPHONE_UDID=...   (see `xcrun devicectl list devices`)
DEVICES = {k: v for k, v in {
    "iPad": os.environ.get("GLOSE_IPAD_UDID", ""),
    "iPhone": os.environ.get("GLOSE_IPHONE_UDID", ""),
}.items() if v}
FILES = {
    "iPad": ["cinema_livingroom", "cinema_split_quarter", "offline_meeting", "vision_chat",
             "settings_models", "archive_library"],
    "iPhone": ["cinema_landscape", "dynamic_island", "offline_meeting", "vision_chat",
               "settings_models", "archive_detail"],
}
BUILT_IN = {"en", "zh-Hans", "fr", "ar", "ja", "ko"}


def devicectl(*args: str) -> subprocess.CompletedProcess:
    return subprocess.run(["xcrun", "devicectl", "device", *args], capture_output=True, text=True)


def push(device: str, src: pathlib.Path, dest: str) -> bool:
    r = devicectl("copy", "to", "--device", device, "--domain-type", "appDataContainer",
                  "--domain-identifier", BUNDLE, "--source", str(src), "--destination", dest)
    return r.returncode == 0


def pull(device: str, src: str, dest: pathlib.Path) -> bool:
    dest.parent.mkdir(parents=True, exist_ok=True)
    r = devicectl("copy", "from", "--device", device, "--domain-type", "appDataContainer",
                  "--domain-identifier", BUNDLE, "--source", src, "--destination", str(dest))
    return r.returncode == 0


def run_device(family: str, langs: list[str], batch: int, log: list[str], only: list[str] | None = None) -> None:
    device = DEVICES[family]
    files = [f for f in FILES[family] if not only or f in only]
    for i in range(0, len(langs), batch):
        chunk = langs[i:i + batch]
        for code in chunk:
            if code not in BUILT_IN:
                src = SCENARIOS / f"{code}.json"
                if not src.exists() or not push(device, src, f"tmp/Scenarios/{code}.json"):
                    log.append(f"{family}: scenario push failed for {code}")
        launch = devicectl("process", "launch", "--device", device, "--terminate-existing", BUNDLE,
                           "--capture-screenshots", "--capture-langs", ",".join(chunk),
                           *(["--capture-only", ",".join(only)] if only else []))
        if "Launched" not in launch.stdout + launch.stderr:
            log.append(f"{family}: launch failed for {chunk}: {launch.stderr.strip()[-200:]}")
            continue
        last = chunk[-1]
        marker = f"tmp/Screenshots/{family}/{last}/{files[-1]}.png"
        probe = RAW / ".probe.png"
        deadline = time.time() + (240 if not only else 60) * len(chunk)
        while time.time() < deadline:
            time.sleep(10)
            if pull(device, marker, probe):
                break
        time.sleep(4)
        for code in chunk:
            for name in files:
                ok = pull(device, f"tmp/Screenshots/{family}/{code}/{name}.png", RAW / family / code / f"{name}.png")
                if not ok:
                    log.append(f"{family}: missing {code}/{name}")
        print(f"[{family}] done {chunk}", flush=True)
    probe = RAW / ".probe.png"
    if probe.exists():
        probe.unlink()


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--langs", nargs="*", default=STORE_LANGS)
    ap.add_argument("--batch", type=int, default=6)
    ap.add_argument("--families", nargs="*", default=list(DEVICES),
                    help="iPhone / iPad; set GLOSE_IPHONE_UDID / GLOSE_IPAD_UDID first")
    ap.add_argument("--only", nargs="*", default=None, help="re-capture only these screenshot names")
    args = ap.parse_args()
    log: list[str] = []
    threads = [threading.Thread(target=run_device, args=(f, args.langs, args.batch, log, args.only)) for f in args.families]
    for t in threads:
        t.start()
    for t in threads:
        t.join()
    print("\n".join(log) if log else "all screenshots captured")
    return 1 if log else 0


if __name__ == "__main__":
    sys.exit(main())
