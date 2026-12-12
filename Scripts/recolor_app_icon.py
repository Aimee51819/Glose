#!/usr/bin/env python3
"""
Theme variants of the Glose app icon, recolored from the original (green) 1024px master by
shifting hue only per pixel — same resolution, no resampling, white glyph untouched.

    python3 Scripts/recolor_app_icon.py            # writes AppIcon-Blue / AppIcon-Gold icon sets
    python3 Scripts/recolor_app_icon.py --preview out.png
"""
import json
import pathlib
import sys

import numpy as np
from PIL import Image, ImageDraw

ROOT = pathlib.Path(__file__).resolve().parent.parent
ASSETS = ROOT / "TranslateMeApp/Assets.xcassets"
MASTER = ASSETS / "AppIcon.appiconset/AppIcon.png"

# Hue-shift themes: name -> (hue shift in degrees, saturation multiplier, value multiplier, dark lift)
THEMES = {
    "Gold": (-127, 0.88, 1.12, 0.10),
}
# Palette themes: the icon's light/dark gradient is remapped onto the in-app UI gradient
# (deep -> mid -> light, same stops as ThemePalette in Theme/Aurora.swift).
PALETTES = {
    "Blue": ["#1D4ED8", "#3B82F6", "#38BDF8"],
}


def shift_hue(img: np.ndarray, delta: float, sat: float, val: float, lift: float) -> np.ndarray:
    mx, mn = img.max(-1), img.min(-1)
    d = mx - mn
    r, g, b = img[..., 0], img[..., 1], img[..., 2]
    safe = np.maximum(d, 1e-6)
    rc, gc, bc = (mx - r) / safe, (mx - g) / safe, (mx - b) / safe
    h = np.where(r == mx, bc - gc, np.where(g == mx, 2 + rc - bc, 4 + gc - rc))
    h = np.where(d > 1e-6, (h / 6) % 1, 0)
    s = np.where(mx > 0, d / np.maximum(mx, 1e-6), 0)
    h = (h + delta / 360) % 1
    s = np.clip(s * sat, 0, 1)
    v = np.clip(mx * val + lift * (1 - mx) * s, 0, 1)   # lift only coloured dark areas
    i = np.floor(h * 6).astype(int) % 6
    f = h * 6 - np.floor(h * 6)
    p, q, t = v * (1 - s), v * (1 - f * s), v * (1 - (1 - f) * s)
    out = np.zeros_like(img)
    for k, (a, bb, c) in enumerate([(v, t, p), (q, v, p), (p, v, t), (p, q, v), (t, p, v), (v, p, q)]):
        m = i == k
        out[..., 0][m], out[..., 1][m], out[..., 2][m] = a[m], bb[m], c[m]
    return out


def hex_rgb(h: str) -> np.ndarray:
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)], dtype=np.float32)


def remap_palette(img: np.ndarray, stops: list) -> np.ndarray:
    """Keep each pixel's position in the icon's tonal gradient and its white glow,
    but take the hue/colour from the given gradient stops."""
    mx, mn = img.max(-1), img.min(-1)
    s = np.where(mx > 0, (mx - mn) / np.maximum(mx, 1e-6), 0)
    v = mx
    coloured = s > 0.55
    s0 = np.median(s[coloured])
    vmin, vmax = np.percentile(v[coloured], [2, 98])
    whiteness = np.clip(1 - s / s0, 0, 1)[..., None]
    t = np.clip((v - vmin) / max(vmax - vmin, 1e-6), 0, 1)
    c = [hex_rgb(x) for x in stops]
    lo = (t < 0.5)[..., None]
    a = np.clip(t * 2, 0, 1)[..., None]
    b = np.clip(t * 2 - 1, 0, 1)[..., None]
    base = np.where(lo, c[0] * (1 - a) + c[1] * a, c[1] * (1 - b) + c[2] * b)
    return base * (1 - whiteness) + whiteness


def variants() -> dict:
    src = np.asarray(Image.open(MASTER).convert("RGB")).astype(np.float32) / 255
    res = {"Green": src}
    for name, stops in PALETTES.items():
        res[name] = remap_palette(src, stops)
    for name, args in THEMES.items():
        res[name] = shift_hue(src, *args)
    return {k: Image.fromarray((np.clip(v, 0, 1) * 255 + 0.5).astype(np.uint8)) for k, v in res.items()}


def main(argv):
    icons = variants()
    if "--preview" in argv:
        out = pathlib.Path(argv[argv.index("--preview") + 1])
        sheet = Image.new("RGB", (len(icons) * 300 + 20, 340), (242, 243, 246))
        for k, im in enumerate(icons.values()):
            im = im.resize((280, 280), Image.LANCZOS)
            m = Image.new("L", (280, 280), 0)
            ImageDraw.Draw(m).rounded_rectangle((0, 0, 279, 279), 63, fill=255)
            sheet.paste(im, (20 + k * 300, 30), m)
        sheet.save(out)
        return 0
    for name in list(PALETTES) + list(THEMES):
        d = ASSETS / f"AppIcon-{name}.appiconset"
        d.mkdir(exist_ok=True)
        icons[name].save(d / "AppIcon.png", optimize=True)
        (d / "Contents.json").write_text(json.dumps({
            "images": [{"filename": "AppIcon.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}],
            "info": {"author": "xcode", "version": 1},
        }, indent=2) + "\n")
        print("wrote", d.relative_to(ROOT))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
