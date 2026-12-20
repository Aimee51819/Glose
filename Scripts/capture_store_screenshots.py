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
# Simulators (name or UDID), captured through `simctl`; the app writes them like an iPhone.
SIMULATORS = {k: v for k, v in {
    # iPhone screenshots from a simulator instead of a device (e.g. "iPhone 18 Pro Max", 6.9").
    "iPhone": os.environ.get("GLOSE_IPHONE_SIM", ""),
    "iPhoneDuo": os.environ.get("GLOSE_DUO_SIM", ""),
    # Same simulator folded (outer screen): put it in the closed posture before running this family.
    "iPhoneDuoOuter": os.environ.get("GLOSE_DUO_OUTER_SIM", ""),
    # Unfolded and held in portrait (rotate the simulator first); portrait shots only.
    "iPhoneDuoPortrait": os.environ.get("GLOSE_DUO_PORTRAIT_SIM", ""),
}.items() if v}
APP_FOLDER = {"iPad": "iPad", "iPhone": "iPhone", "iPhoneDuo": "iPhone", "iPhoneDuoOuter": "iPhone", "iPhoneDuoPortrait": "iPhone"}
FILES = {
    "iPad": ["cinema_livingroom", "cinema_split_quarter", "offline_meeting", "vision_chat",
             "settings_models", "archive_library"],
    "iPhone": ["cinema_landscape", "live_movie", "offline_meeting", "vision_chat",
               "settings_models", "archive_detail"],
}
FILES["iPhoneDuo"] = FILES["iPhoneDuoOuter"] = FILES["iPhone"]
FILES["iPhoneDuoPortrait"] = ["offline_meeting", "vision_chat", "settings_models", "archive_detail"]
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


def sim_container(sim: str) -> pathlib.Path:
    r = subprocess.run(["xcrun", "simctl", "get_app_container", sim, BUNDLE, "data"], capture_output=True, text=True)
    return pathlib.Path(r.stdout.strip())


def run_simulator(family: str, langs: list[str], batch: int, log: list[str], only: list[str] | None = None) -> None:
    import shutil
    sim = SIMULATORS[family]
    data = sim_container(sim)
    files = [f for f in FILES[family] if not only or f in only]
    for i in range(0, len(langs), batch):
        chunk = langs[i:i + batch]
        (data / "tmp/Scenarios").mkdir(parents=True, exist_ok=True)
        for code in chunk:
            if code not in BUILT_IN:
                shutil.copy(SCENARIOS / f"{code}.json", data / "tmp/Scenarios" / f"{code}.json")
        out = data / "tmp/Screenshots" / APP_FOLDER[family]
        subprocess.run(["xcrun", "simctl", "launch", "--terminate-running-process", sim, BUNDLE,
                        "--capture-screenshots", "--capture-langs", ",".join(chunk),
                        *(["--capture-only", ",".join(only)] if only else [])], capture_output=True)
        marker = out / chunk[-1] / f"{files[-1]}.png"
        deadline = time.time() + 240 * len(chunk)
        while time.time() < deadline and not marker.exists():
            time.sleep(5)
        time.sleep(3)
        for code in chunk:
            for name in files:
                src = out / code / f"{name}.png"
                if src.exists():
                    (RAW / family / code).mkdir(parents=True, exist_ok=True)
                    shutil.copy(src, RAW / family / code / f"{name}.png")
                else:
                    log.append(f"{family}: missing {code}/{name}")
        print(f"[{family}] done {chunk}", flush=True)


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
    ap.add_argument("--families", nargs="*", default=list(DEVICES) + list(SIMULATORS),
                    help="iPhone / iPad / iPhoneDuo; set GLOSE_IPHONE_UDID / GLOSE_IPAD_UDID / GLOSE_DUO_SIM first")
    ap.add_argument("--only", nargs="*", default=None, help="re-capture only these screenshot names")
    args = ap.parse_args()
    log: list[str] = []
    threads = [threading.Thread(target=run_simulator if f in SIMULATORS else run_device,
                                args=(f, args.langs, args.batch, log, args.only)) for f in args.families]
    for t in threads:
        t.start()
    for t in threads:
        t.join()
    print("\n".join(log) if log else "all screenshots captured")
    return 1 if log else 0


if __name__ == "__main__":
    sys.exit(main())
