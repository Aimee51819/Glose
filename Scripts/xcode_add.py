#!/usr/bin/env python3
"""Add files to the Glose app target in TranslateMe.xcodeproj (flat, hand-maintained pbxproj).

  python3 Scripts/xcode_add.py source TranslateMeApp/Theme/Aurora.swift
  python3 Scripts/xcode_add.py resource TranslateMeApp/Onboarding/OnboardingShots   (folder reference)
  python3 Scripts/xcode_add.py infoplist-locale ru                                   (InfoPlist.strings variant)
Idempotent: files already referenced are skipped.
"""
import hashlib
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
PBX = ROOT / "TranslateMe.xcodeproj/project.pbxproj"


def uid(seed: str, salt: str) -> str:
    return "EE" + hashlib.sha1((salt + seed).encode()).hexdigest()[:22].upper()


def insert_after(s: str, anchor: str, text: str) -> str:
    i = s.index(anchor)
    j = s.index("\n", i) + 1
    return s[:j] + text + s[j:]


def add(kind: str, rel: str) -> None:
    s = PBX.read_text()
    name = pathlib.Path(rel).name
    if f'path = "{rel}"' in s:
        print("exists:", rel)
        return
    fref, bfile = uid(rel, "ref"), uid(rel, "build")
    if kind == "source":
        ftype, phase, anchor_ref, anchor_build = (
            "sourcecode.swift", "Sources",
            "BB0100000000000000000005 /* DesignSystem.swift */",
            "CC0100000000000000000005 /* DesignSystem.swift in Sources */",
        )
    else:
        is_dir = (ROOT / rel).is_dir()
        ftype = "folder" if is_dir else ("text.json" if rel.endswith(".json") else "file")
        phase = "Resources"
        anchor_ref = "AA0900000000000000000001 /* Assets.xcassets */"
        anchor_build = "AA0900000000000000000002 /* Assets.xcassets in Resources */"
    s = insert_after(s, anchor_build + " = {isa",
                     f"\t\t{bfile} /* {name} in {phase} */ = {{isa = PBXBuildFile; fileRef = {fref} /* {name} */; }};\n")
    s = insert_after(s, anchor_ref + " = {isa",
                     f'\t\t{fref} /* {name} */ = {{isa = PBXFileReference; lastKnownFileType = {ftype}; name = "{name}"; path = "{rel}"; sourceTree = SOURCE_ROOT; }};\n')
    s = insert_after(s, "\t\t\t\t" + anchor_ref + ",", f"\t\t\t\t{fref} /* {name} */,\n")
    s = insert_after(s, "\t\t\t\t" + anchor_build + ",", f"\t\t\t\t{bfile} /* {name} in {phase} */,\n")
    PBX.write_text(s)
    print("added", kind, rel)


def add_locale(code: str) -> None:
    s = PBX.read_text()
    rel = f"TranslateMeApp/Localization/{code}.lproj/InfoPlist.strings"
    if f'path = "{rel}"' in s:
        print("exists:", rel)
        return
    fref = uid(rel, "ref")
    qname = f'"{code}"' if "-" in code else code
    s = insert_after(s, "DD020000000000000000001B /* ar */ = {isa",
                     f'\t\t{fref} /* {code} */ = {{isa = PBXFileReference; lastKnownFileType = text.plist.strings; name = {qname}; path = "{rel}"; sourceTree = SOURCE_ROOT; }};\n')
    s = insert_after(s, "\t\t\t\tDD020000000000000000001B /* ar */,", f"\t\t\t\t{fref} /* {code} */,\n")
    # knownRegions
    i = s.index("knownRegions = (")
    j = s.index(");", i)
    if f"\t\t\t\t{qname},\n" not in s[i:j]:
        s = s[:j] + f"\t{qname},\n\t\t\t" + s[j:]
        s = s.replace(f"\t{qname},\n\t\t\t);", f"\t{qname},\n\t\t\t);")
    PBX.write_text(s)
    print("added locale", code)


if __name__ == "__main__":
    kind = sys.argv[1]
    for arg in sys.argv[2:]:
        add_locale(arg) if kind == "infoplist-locale" else add(kind, arg)
