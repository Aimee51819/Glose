#!/usr/bin/env python3
"""Push metadata/<locale>.json to App Store Connect for the editable iOS version.
Existing locales: only whatsNew is updated (live copy is kept) unless --full (description, keywords,
promotional text, What's New and URLs of the new version). New locales: everything.
Usage: python3 sync_metadata.py [--dry-run] [--full] [locale ...]"""
import json, os, sys
from asc_client import get_all, req
from locales import ASC_LOCALES

APP = "6845801950"
dry = "--dry-run" in sys.argv
full = "--full" in sys.argv
only = [a for a in sys.argv[1:] if not a.startswith("--")] or list(ASC_LOCALES)

ver = next(v for v in get_all(f"/apps/{APP}/appStoreVersions", {"filter[platform]": "IOS"})
           if v["attributes"]["appStoreState"] in ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED"))
info = next(i for i in get_all(f"/apps/{APP}/appInfos") if i["attributes"].get("appStoreState") != "READY_FOR_SALE")
vlocs = {l["attributes"]["locale"]: l for l in get_all(f"/appStoreVersions/{ver['id']}/appStoreVersionLocalizations")}
ilocs = {l["attributes"]["locale"]: l for l in get_all(f"/appInfos/{info['id']}/appInfoLocalizations")}
print("version", ver["attributes"]["versionString"], "| existing", len(vlocs))

for loc in only:
    d = json.load(open(f"metadata/{loc}.json"))
    vattrs = {k: d[k] for k in ("description", "keywords", "promotionalText", "whatsNew", "supportUrl", "marketingUrl")}
    if loc in vlocs:
        attrs = vattrs if full else {"whatsNew": d["whatsNew"]}
        action = "update " + ("all copy" if full else "whatsNew")
        if not dry:
            req("PATCH", f"/appStoreVersionLocalizations/{vlocs[loc]['id']}", json={"data": {
                "type": "appStoreVersionLocalizations", "id": vlocs[loc]["id"], "attributes": attrs}})
    else:
        action = "create"
        if not dry:
            req("POST", "/appStoreVersionLocalizations", json={"data": {"type": "appStoreVersionLocalizations",
                "attributes": {"locale": loc, **vattrs},
                "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": ver["id"]}}}}})
    if loc not in ilocs:
        action += " + name/subtitle"
        if not dry:
            # Creating the version localization may already have created an (empty) app-info localization.
            fresh = {l["attributes"]["locale"]: l for l in get_all(f"/appInfos/{info['id']}/appInfoLocalizations")}
            attrs = {"name": d["name"], "subtitle": d["subtitle"]}
            if loc in fresh:
                req("PATCH", f"/appInfoLocalizations/{fresh[loc]['id']}", json={"data": {
                    "type": "appInfoLocalizations", "id": fresh[loc]["id"], "attributes": attrs}})
            else:
                req("POST", "/appInfoLocalizations", json={"data": {"type": "appInfoLocalizations",
                    "attributes": {"locale": loc, **attrs},
                    "relationships": {"appInfo": {"data": {"type": "appInfos", "id": info["id"]}}}}})
    print(f"{loc:8} {action}{' (dry run)' if dry else ''}")
