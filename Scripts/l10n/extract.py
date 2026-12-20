#!/usr/bin/env python3
"""
Extract every static `tr("中文", en: "English", ...)` / `trf(...)` call from the Swift sources into
`Scripts/l10n/catalog.json` — the single source of truth handed to translators.

Keys are the Simplified Chinese literal (exactly as the runtime `tr()` sees it), matching the
lookup key used by `L10n` at runtime. Literals containing Swift interpolation `\\(…)` are skipped
(they cannot be looked up statically and fall back to English, which is intended for LLM prompts).

Usage:  python3 Scripts/l10n/extract.py
"""
from __future__ import annotations

import hashlib
import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
SOURCES = [
    ROOT / "TranslateMeApp",
    ROOT / "Packages/TranslateCore/Sources/TranslateCore",
]
OUT = pathlib.Path(__file__).resolve().parent / "catalog.json"
MODELS_OUT = pathlib.Path(__file__).resolve().parent / "models_catalog.json"
MODEL_RE = re.compile(r"(?<![A-Za-z0-9_.])modelText\(\s*")

# Files whose tr() calls are prompts for LLMs, not UI — never sent to translators.
PROMPT_FILES: set[str] = set()
# Files that are DEBUG-only demo tooling.
SKIP_FILES = {"ScreenshotCaptureRunner.swift", "LocalizationTable.swift"}

CALL_RE = re.compile(r"(?<![A-Za-z0-9_.])(trf?)\(\s*")


def read_literal(src: str, i: int) -> tuple[str | None, int]:
    """Parse a Swift string literal starting at src[i] ('"' or '\"\"\"'). Returns (value, end_index)."""
    if src.startswith('"""', i):
        j = src.index("\n", i) + 1
        end = src.index('"""', j)
        body = src[j:end]
        lines = body.split("\n")
        # Indentation is defined by the closing delimiter's line.
        last = lines[-1]
        indent = len(last) - len(last.lstrip())
        lines = lines[:-1]
        stripped = [ln[indent:] if ln.strip() else "" for ln in lines]
        raw = "\n".join(stripped)
        # line-continuation backslashes
        raw = re.sub(r"\\\n", "", raw)
        return unescape(raw), end + 3
    if src[i] != '"':
        return None, i
    j = i + 1
    buf = []
    while j < len(src):
        c = src[j]
        if c == "\\":
            buf.append(src[j:j + 2])
            if src[j + 1] == "(":
                # interpolation: skip balanced parens
                depth = 0
                k = j + 1
                while k < len(src):
                    if src[k] == "(":
                        depth += 1
                    elif src[k] == ")":
                        depth -= 1
                        if depth == 0:
                            break
                    k += 1
                buf.append(src[j + 2:k + 1])
                j = k + 1
                continue
            j += 2
            continue
        if c == '"':
            return unescape("".join(buf)), j + 1
        if c == "\n":
            return None, j
        buf.append(c)
        j += 1
    return None, j


def unescape(raw: str) -> str:
    if "\\(" in raw:
        return "\x00INTERP"
    out = []
    i = 0
    while i < len(raw):
        c = raw[i]
        if c == "\\" and i + 1 < len(raw):
            n = raw[i + 1]
            if n == "n":
                out.append("\n")
            elif n == "t":
                out.append("\t")
            elif n == '"':
                out.append('"')
            elif n == "'":
                out.append("'")
            elif n == "\\":
                out.append("\\")
            elif n == "0":
                out.append("\0")
            elif n == "u" and raw[i + 2] == "{":
                end = raw.index("}", i)
                out.append(chr(int(raw[i + 3:end], 16)))
                i = end + 1
                continue
            else:
                out.append(n)
            i += 2
            continue
        out.append(c)
        i += 1
    return "".join(out)


def skip_ws(src: str, i: int) -> int:
    while i < len(src) and src[i] in " \t\r\n":
        i += 1
    return i


def extract_file(path: pathlib.Path) -> list[dict]:
    src = path.read_text(encoding="utf-8")
    found = []
    for m in CALL_RE.finditer(src):
        i = skip_ws(src, m.end())
        if i >= len(src) or src[i] != '"':
            continue
        zh, i = read_literal(src, i)
        if zh is None or src.startswith('"""', m.end() + (len(src[m.end():]) - len(src[m.end():].lstrip()))):
            continue
        i = skip_ws(src, i)
        if not src.startswith(",", i):
            continue
        i = skip_ws(src, i + 1)
        if not src.startswith("en:", i):
            continue
        i = skip_ws(src, i + 3)
        if i >= len(src) or src[i] != '"':
            continue
        en, i = read_literal(src, i)
        if en is None:
            continue
        if "\x00INTERP" in zh or "\x00INTERP" in en:
            continue
        line = src.count("\n", 0, m.start()) + 1
        found.append({"zh": zh, "en": en, "kind": m.group(1), "where": f"{path.name}:{line}"})
    return found


def string_id(zh: str) -> str:
    """Stable 8-hex id derived from the zh key, so re-extraction never renumbers translations."""
    return hashlib.sha1(zh.encode("utf-8")).hexdigest()[:8]


def extract_models(path: pathlib.Path) -> list[dict]:
    """`modelText("key", zh: "…", en: "…")` → model description copy list."""
    src = path.read_text(encoding="utf-8")
    found = []
    for m in MODEL_RE.finditer(src):
        i = skip_ws(src, m.end())
        key, i = read_literal(src, i)
        vals = {}
        for label in ("zh:", "en:"):
            i = skip_ws(src, i)
            if src.startswith(",", i):
                i = skip_ws(src, i + 1)
            if not src.startswith(label, i):
                break
            i = skip_ws(src, i + len(label))
            vals[label[:-1]], i = read_literal(src, i)
        if key and len(vals) == 2:
            found.append({"key": key, "zh": vals["zh"], "en": vals["en"], "where": f"{path.name}:{src.count(chr(10), 0, m.start()) + 1}"})
    return found


SPECS = ROOT / "Packages/TranslateCore/Sources/TranslateCore/ModelSpecs"
SPEC_TEXT_FIELDS = ("title", "intro", "restriction")


def extract_specs() -> tuple[list[dict], list[dict]]:
    """Model spec sheets: UI texts without `key` → tr() strings; with `key` → model description copy."""
    strings, models = [], []
    for path in sorted(SPECS.glob("*.json")):
        spec = json.loads(path.read_text(encoding="utf-8"))
        for field in SPEC_TEXT_FIELDS:
            text = spec.get(field)
            if not isinstance(text, dict) or text.get("zh") == text.get("en"):
                continue
            where = f"ModelSpecs/{path.name}:{field}"
            if text.get("key"):
                models.append({"key": text["key"], "zh": text["zh"], "en": text["en"], "where": where})
            else:
                strings.append({"zh": text["zh"], "en": text["en"], "where": where})
    return strings, models


def main() -> int:
    entries: dict[str, dict] = {}
    spec_strings, spec_models = extract_specs()
    for base in SOURCES:
        for path in sorted(base.rglob("*.swift")):
            if path.name in SKIP_FILES or path.name in PROMPT_FILES:
                continue
            for item in extract_file(path):
                key = item["zh"]
                if key in entries:
                    entries[key]["where"].append(item["where"])
                    continue
                entries[key] = {"zh": key, "en": item["en"], "where": [item["where"]]}
    for item in spec_strings:
        if item["zh"] in entries:
            entries[item["zh"]]["where"].append(item["where"])
        else:
            entries[item["zh"]] = {"zh": item["zh"], "en": item["en"], "where": [item["where"]]}

    def order(e):
        file, _, line = e["where"][0].rpartition(":")
        return (file, int(line) if line.isdigit() else 0)
    ordered = sorted(entries.values(), key=order)
    for e in ordered:
        e["id"] = string_id(e["zh"])
    # Context path is noise for translators; keep only the first location.
    for e in ordered:
        e["where"] = e["where"][0]
    models = []
    for base in SOURCES:
        for path in sorted(base.rglob("*.swift")):
            models += extract_models(path)
    models += spec_models
    seen_keys = set()
    models = [m for m in models if not (m["key"] in seen_keys or seen_keys.add(m["key"]))]
    MODELS_OUT.write_text(json.dumps(models, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    print(f"{len(models)} model descriptions -> {MODELS_OUT.relative_to(ROOT)}")
    OUT.write_text(json.dumps(ordered, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    print(f"{len(ordered)} unique strings -> {OUT.relative_to(ROOT)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
