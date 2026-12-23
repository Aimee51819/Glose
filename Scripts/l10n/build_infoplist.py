#!/usr/bin/env python3
import json, pathlib, subprocess, sys
H = pathlib.Path(__file__).resolve().parent
ROOT = H.parents[1]
sys.path.insert(0, str(H))
from languages import LANGUAGES

KEYS = ["NSMicrophoneUsageDescription", "NSSpeechRecognitionUsageDescription", "NSLocalNetworkUsageDescription",
        "NSCameraUsageDescription", "NSPhotoLibraryUsageDescription"]
added = []
for _, code, *_ in LANGUAGES:
    lproj = ROOT / "TranslateMeApp/Localization" / f"{code}.lproj"
    src = H / "infoplist" / f"{code}.json"
    if (lproj / "InfoPlist.strings").exists():
        continue
    if not src.exists():
        print("missing translation:", code)
        continue
    data = json.loads(src.read_text(encoding="utf-8"))
    lproj.mkdir(parents=True, exist_ok=True)
    esc = lambda v: v.replace("\\", "\\\\").replace('"', '\\"')
    (lproj / "InfoPlist.strings").write_text(
        "".join(f'"{k}" = "{esc(data[k])}";\n' for k in KEYS), encoding="utf-8")
    added.append(code)
if added:
    subprocess.run([sys.executable, str(ROOT / "Scripts/xcode_add.py"), "infoplist-locale", *added], check=True)
print(f"{len(added)} localizations added")
