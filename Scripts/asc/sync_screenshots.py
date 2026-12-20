#!/usr/bin/env python3
"""Replace the iPhone 6.9" and iPad 13" screenshots of every locale with the posters, in priority order.
Usage: python3 sync_screenshots.py [--dry-run] [--iphone-only] [locale ...]"""
import hashlib, os, sys, pathlib, requests
from asc_client import get_all, req
from locales import ASC_LOCALES

APP = "6845801950"
ROOT = pathlib.Path(__file__).resolve().parents[2] / "AppStoreAssets/Posters"
ORDER = {
    "APP_IPHONE_67": ("iPhone", ["01_cinema_desk", "03_offline_meeting_ai", "06_privacy_archive",
                                 "02_live_pip", "05_ondevice_models", "04_local_llm_vision"]),
    "APP_IPAD_PRO_3GEN_129": ("iPad", ["02_ipad_splitview", "01_cinema_livingroom", "03_offline_meeting_ipad",
                                       "06_privacy_archive_ipad", "05_ondevice_models_ipad", "04_vision_chat_ipad"]),
}
dry = "--dry-run" in sys.argv
if "--iphone-only" in sys.argv:
    ORDER = {k: v for k, v in ORDER.items() if k == "APP_IPHONE_67"}
only = [a for a in sys.argv[1:] if not a.startswith("--")] or list(ASC_LOCALES)

ver = next(v for v in get_all(f"/apps/{APP}/appStoreVersions", {"filter[platform]": "IOS"})
           if v["attributes"]["appStoreState"] == "PREPARE_FOR_SUBMISSION")
vlocs = {l["attributes"]["locale"]: l["id"] for l in get_all(f"/appStoreVersions/{ver['id']}/appStoreVersionLocalizations")}

def upload(set_id, path):
    data = path.read_bytes()
    shot = req("POST", "/appScreenshots", json={"data": {"type": "appScreenshots",
        "attributes": {"fileName": path.name, "fileSize": len(data)},
        "relationships": {"appScreenshotSet": {"data": {"type": "appScreenshotSets", "id": set_id}}}}})["data"]
    for op in shot["attributes"]["uploadOperations"]:
        chunk = data[op["offset"]: op["offset"] + op["length"]]
        r = requests.request(op["method"], op["url"], data=chunk,
                             headers={h["name"]: h["value"] for h in op["requestHeaders"]}, timeout=120)
        r.raise_for_status()
    req("PATCH", f"/appScreenshots/{shot['id']}", json={"data": {"type": "appScreenshots", "id": shot["id"],
        "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()}}})
    return shot["id"]

for loc in only:
    if loc not in vlocs:
        print(loc, "no localization yet — run sync_metadata.py first"); continue
    lang = ASC_LOCALES[loc]
    sets = {s["attributes"]["screenshotDisplayType"]: s["id"]
            for s in get_all(f"/appStoreVersionLocalizations/{vlocs[loc]}/appScreenshotSets")}
    for dtype, (fam, names) in ORDER.items():
        files = [ROOT / lang / fam / f"{n}.png" for n in names]
        missing = [f for f in files if not f.exists()]
        if missing: print(loc, dtype, "missing", missing); continue
        if dry: print(loc, dtype, [f.name for f in files]); continue
        sid = sets.get(dtype) or req("POST", "/appScreenshotSets", json={"data": {"type": "appScreenshotSets",
            "attributes": {"screenshotDisplayType": dtype},
            "relationships": {"appStoreVersionLocalization": {"data": {"type": "appStoreVersionLocalizations", "id": vlocs[loc]}}}}})["data"]["id"]
        for old in get_all(f"/appScreenshotSets/{sid}/appScreenshots"):
            req("DELETE", f"/appScreenshots/{old['id']}")
        ids = [upload(sid, f) for f in files]
        req("PATCH", f"/appScreenshotSets/{sid}/relationships/appScreenshots",
            json={"data": [{"type": "appScreenshots", "id": i} for i in ids]})
        print(loc, dtype, "uploaded", len(ids))
