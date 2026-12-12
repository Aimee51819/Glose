#!/usr/bin/env python3
"""Validate scenario / poster JSON against the templates.  python3 Scripts/l10n/check_marketing.py <code> [...]"""
import json, pathlib, sys
H = pathlib.Path(__file__).resolve().parent

def shape(x):
    if isinstance(x, dict): return {k: shape(v) for k, v in x.items()}
    if isinstance(x, list): return [shape(v) for v in x]
    return type(x).__name__

def check(kind, template, code):
    p = H / kind / f"{code}.json"
    if not p.exists(): return [f"{kind}: missing file"]
    try: d = json.loads(p.read_text(encoding="utf-8"))
    except Exception as e: return [f"{kind}: invalid JSON {e}"]
    t = json.loads((H / kind / template).read_text(encoding="utf-8"))
    errs = []
    if shape(d) != shape(t): errs.append(f"{kind}: structure differs from {template}")
    def walk(a, path=""):
        if isinstance(a, dict):
            for k, v in a.items(): walk(v, f"{path}.{k}")
        elif isinstance(a, list):
            for i, v in enumerate(a): walk(v, f"{path}[{i}]")
        elif isinstance(a, str) and not a.strip(): errs.append(f"{kind}: empty {path}")
    walk(d)
    if kind == "posters":
        for fam in ("iphone", "ipad"):
            for k, v in d.get(fam, {}).items():
                if k.endswith("_title") and not k.endswith("vid_title") and fam == "iphone" and v.count("\n") != 1:
                    errs.append(f"posters: {fam}.{k} needs exactly one \\n")
    if kind == "scenarios" and d.get("targetLang") != code:
        errs.append("scenarios: targetLang must equal the code")
    return errs

bad = 0
for code in sys.argv[1:]:
    errs = []
    if (H / "scenarios" / f"{code}.json").exists() or "--scenario" in sys.argv:
        errs += check("scenarios", "zh-Hans.json", code)
    if (H / "posters" / f"{code}.json").exists():
        errs += check("posters", "en.json", code)
    if code.startswith("--"): continue
    print(f"[{code}] " + ("OK" if not errs else "\n  ".join(["problems:"] + errs)))
    bad += bool(errs)
sys.exit(1 if bad else 0)
