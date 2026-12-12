#!/usr/bin/env python3
"""Upload each language's universal creative (03_Universal_HeaderAndSearch) to the App Asset Library and
place it as the PRODUCT PAGE HEADER of the matching 2.0 version localization (header only, no search-results).
Usage: python3 sync_creatives.py [locale ...]"""
import sys, time, pathlib, requests
from asc_client import get_all, req
from locales import ASC_LOCALES

APP = "6845801950"
ROOT = pathlib.Path(__file__).resolve().parents[2] / "AppStoreAssets/CreativeAssets"
FILE = "03_Universal_HeaderAndSearch_5244x2950.png"
PLACEMENT = "PRODUCT_PAGE_HEADER_ASSET"
only = sys.argv[1:] or list(ASC_LOCALES)

lib = req("GET", f"/apps/{APP}/assetLibrary")["data"]["id"]
ver = next(v for v in get_all(f"/apps/{APP}/appStoreVersions", {"filter[platform]": "IOS"})
           if v["attributes"]["appStoreState"] == "PREPARE_FOR_SUBMISSION")
vlocs = {l["attributes"]["locale"]: l["id"] for l in get_all(f"/appStoreVersions/{ver['id']}/appStoreVersionLocalizations")}
images = {}  # language -> uploaded image id (shared by regional locales)
# Reuse images uploaded by an earlier run (reference names are unique per library).
for im in get_all(f"/appAssetLibraries/{lib}/images", {"limit": 200}):
    ref = im["attributes"].get("referenceName") or ""
    if ref.startswith("Glose 2.0 header ") and im["attributes"].get("state") != "FAILED":
        images[ref.rsplit(" ", 1)[1]] = (im["id"], im["attributes"].get("state"))

def upload(lang):
    path = ROOT / lang / FILE
    data = path.read_bytes()
    img = req("POST", "/appAssetLibraryImages", json={"data": {"type": "appAssetLibraryImages",
        "attributes": {"category": "CREATIVE_ASSETS", "fileName": f"Glose_{lang}_{FILE}", "fileSize": len(data),
                       "referenceName": f"Glose 2.0 header {lang}"},
        "relationships": {"assetLibrary": {"data": {"type": "appAssetLibraries", "id": lib}}}}})["data"]
    for op in img["attributes"]["uploadOperations"]:
        r = requests.request(op["method"], op["url"], data=data[op["offset"]: op["offset"] + op["length"]],
                             headers={h["name"]: h["value"] for h in op["requestHeaders"]}, timeout=300)
        r.raise_for_status()
    req("PATCH", f"/appAssetLibraryImages/{img['id']}", json={"data": {"type": "appAssetLibraryImages",
        "id": img["id"], "attributes": {"uploaded": True}}})
    for _ in range(60):  # wait for processing
        st = req("GET", f"/appAssetLibraryImages/{img['id']}")["data"]["attributes"].get("state")
        if st not in ("AWAITING_UPLOAD", "UPLOAD_COMPLETE"): break
        time.sleep(5)
    if st == "FAILED":
        raise RuntimeError(f"{lang}: image processing failed")
    return img["id"], st

for loc in only:
    if loc not in vlocs: print(loc, "no localization"); continue
    lang = ASC_LOCALES[loc]
    if lang not in images:
        images[lang] = upload(lang)
    img_id, st = images[lang]
    # Replace this version's existing header (placements of other versions are untouched).
    for pl in get_all(f"/appStoreVersionLocalizations/{vlocs[loc]}/placements"):
        if pl["attributes"].get("placementType") == PLACEMENT:
            req("DELETE", f"/appAssetLibraryPlacements/{pl['id']}")
    req("POST", "/appAssetLibraryPlacements", json={"data": {"type": "appAssetLibraryPlacements",
        "attributes": {"placementType": PLACEMENT},
        "relationships": {"image": {"data": {"type": "appAssetLibraryImages", "id": img_id}},
                          "appStoreVersionLocalization": {"data": {"type": "appStoreVersionLocalizations", "id": vlocs[loc]}}}}})
    print(f"{loc:8} header placed ({lang}, image {st})", flush=True)
