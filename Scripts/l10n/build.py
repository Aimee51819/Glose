#!/usr/bin/env python3
"""
Validate translator output and compile runtime tables.

  Scripts/l10n/translations/<code>.json   {"<id>": "<translation>"}  (written by translators)
  -> Packages/TranslateCore/Sources/TranslateCore/L10n/<code>.json  {"<zh key>": "<translation>"}

Usage:
  python3 Scripts/l10n/build.py            # validate all + compile
  python3 Scripts/l10n/build.py --check fr # validate one language only, print problems, no write
  python3 Scripts/l10n/build.py --status   # missing-count per language
"""
from __future__ import annotations

import json
import pathlib
import re
import sys

HERE = pathlib.Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(HERE))
from languages import PROTECTED_TERMS, TRANSLATED  # noqa: E402

CATALOG = HERE / "catalog.json"
WORK = HERE / "translations"
OUT = ROOT / "Packages/TranslateCore/Sources/TranslateCore/L10n"
PLACEHOLDER = re.compile(r"\{\d+\}")


def load_catalog() -> list[dict]:
    return json.loads(CATALOG.read_text(encoding="utf-8"))


def validate(code: str, catalog: list[dict], data: dict) -> tuple[list[str], list[str]]:
    errors, missing = [], []
    for e in catalog:
        t = data.get(e["id"])
        if t is None or not str(t).strip():
            missing.append(e["id"])
            continue
        if sorted(PLACEHOLDER.findall(e["en"])) != sorted(PLACEHOLDER.findall(t)):
            errors.append(f'{e["id"]}: placeholders differ: en={e["en"]!r} -> {t!r}')
        for term in PROTECTED_TERMS:
            if term in e["en"] and term not in t:
                errors.append(f'{e["id"]}: protected term {term!r} missing -> {t!r}')
        if e["en"].count("\n") and not t.count("\n") and len(e["en"]) < 200:
            errors.append(f'{e["id"]}: source has line breaks, translation has none')
        if "](" in e["en"] and "](" not in t:
            errors.append(f'{e["id"]}: markdown link lost')
    return errors, missing


def compile_models() -> None:
    """Model descriptions: Scripts/l10n/model_translations/<code>.json ({key: text}) -> L10n/models/<code>.json.
    To add a model: add a `modelText("key", zh:, en:)` call, re-run extract.py, translate the new key."""
    models = json.loads((HERE / "models_catalog.json").read_text(encoding="utf-8"))
    keys = {m["key"] for m in models}
    out = OUT / "models"
    out.mkdir(parents=True, exist_ok=True)
    gaps = []
    for _, code, _, _, _ in TRANSLATED:
        p = HERE / "model_translations" / f"{code}.json"
        data = json.loads(p.read_text(encoding="utf-8")) if p.exists() else {}
        missing = keys - set(data)
        if missing:
            gaps.append(f"{code}:{len(missing)}")
        table = {k: v for k, v in data.items() if k in keys and str(v).strip()}
        (out / f"{code}.json").write_text(json.dumps(table, ensure_ascii=False, separators=(",", ":"), sort_keys=True), encoding="utf-8")
    if gaps:
        print("model descriptions missing:", " ".join(gaps))


def main(argv: list[str]) -> int:
    catalog = load_catalog()
    ids = {e["id"] for e in catalog}
    if "--status" in argv:
        for _, code, _, name, _ in TRANSLATED:
            p = WORK / f"{code}.json"
            data = json.loads(p.read_text(encoding="utf-8")) if p.exists() else {}
            miss = len(ids - set(k for k, v in data.items() if str(v).strip()))
            print(f"{code:7s} {name:24s} missing {miss}")
        return 0
    only = argv[argv.index("--check") + 1] if "--check" in argv else None
    OUT.mkdir(parents=True, exist_ok=True)
    bad = 0
    for _, code, _, name, _ in TRANSLATED:
        if only and code != only:
            continue
        p = WORK / f"{code}.json"
        if not p.exists():
            print(f"[{code}] no translation file")
            bad += 1
            continue
        try:
            data = json.loads(p.read_text(encoding="utf-8"))
        except json.JSONDecodeError as ex:
            print(f"[{code}] INVALID JSON: {ex}")
            bad += 1
            continue
        errors, missing = validate(code, catalog, data)
        unknown = set(data) - ids
        if errors or missing:
            bad += 1
            print(f"[{code}] {len(errors)} errors, {len(missing)} missing, {len(unknown)} unknown ids")
            for line in errors[:40]:
                print("   ", line)
            if missing:
                print("    missing:", ", ".join(missing[:60]))
        elif only:
            print(f"[{code}] OK ({len(data)} strings)")
        if only:
            continue
        table = {e["zh"]: data[e["id"]] for e in catalog if str(data.get(e["id"], "")).strip()}
        (OUT / f"{code}.json").write_text(
            json.dumps(table, ensure_ascii=False, separators=(",", ":"), sort_keys=True), encoding="utf-8"
        )
    if not only:
        compile_models()
        print(f"compiled -> {OUT.relative_to(ROOT)} ({bad} languages with problems)")
    return 1 if bad and only else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
