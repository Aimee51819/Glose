#!/usr/bin/env python3
"""
Composite REAL captured iPhone & iPad SwiftUI screenshots into warm, modern App Store posters
(132 PNGs total: 6 iPhone 1320x2868 + 6 iPad 2752x2064 across 11 languages, flat RGB).
"""

from __future__ import annotations

import argparse
import html as htmllib
import pathlib
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor, as_completed
from PIL import Image

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from poster_i18n import POSTER_COPY, POSTER_LANGS, RTL_LANGS, UI_LANG_FOR_POSTER  # noqa: E402

ROOT = pathlib.Path(__file__).resolve().parent.parent
SCENES = ROOT / "AppStoreAssets/RawScenes"
RAW_SHOTS = ROOT / "AppStoreAssets/RawScreenshots"
ICON_PATH = ROOT / "TranslateMeApp/Assets.xcassets/AppIcon.appiconset/AppIcon.png"
OUT_ROOT = ROOT / "AppStoreAssets/Posters"
CHROME_BIN = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"


def e(text: str) -> str:
    return htmllib.escape(text, quote=True)


def br(text: str) -> str:
    return "<br>".join(e(line) for line in text.split("\n"))


def uri(path: pathlib.Path) -> str:
    return path.resolve().as_uri()


COMMON_CSS = """
* { box-sizing: border-box; margin: 0; padding: 0; }
html, body {
  width: 100%;
  height: 100%;
  overflow: hidden;
  -webkit-font-smoothing: antialiased;
  font-family: system-ui, -apple-system, "SF Pro Display", "PingFang SC", "PingFang TC", "Hiragino Sans", "Apple SD Gothic Neo", "Geeza Pro", "Helvetica Neue", sans-serif;
  background: linear-gradient(155deg, #FCF8F2 0%, #F5EBDD 54%, #ECDEC9 100%);
  color: #1B1714;
}
.poster {
  position: relative;
  width: 100%;
  height: 100%;
  overflow: hidden;
  display: flex;
  flex-direction: column;
}
.glow-a {
  position: absolute;
  width: 520px;
  height: 520px;
  border-radius: 50%;
  background: radial-gradient(circle, rgba(226, 152, 92, 0.22) 0%, rgba(226, 152, 92, 0) 70%);
  top: -150px;
  inset-inline-end: -130px;
  pointer-events: none;
}
.glow-b {
  position: absolute;
  width: 480px;
  height: 480px;
  border-radius: 50%;
  background: radial-gradient(circle, rgba(5, 125, 102, 0.10) 0%, rgba(5, 125, 102, 0) 72%);
  bottom: -140px;
  inset-inline-start: -140px;
  pointer-events: none;
}

/* Editorial Header */
.hero-header {
  position: relative;
  z-index: 4;
  padding: 46px 46px 0 46px;
  display: flex;
  flex-direction: column;
  align-items: center;
  text-align: center;
}
.hero-header.phone-stage {
  padding: 56px 46px 0 46px;
}
.eyebrow-row {
  display: inline-flex;
  align-items: center;
  gap: 8px;
  padding: 6px 14px 6px 8px;
  border-radius: 999px;
  background: rgba(255, 252, 247, 0.88);
  border: 1px solid rgba(164, 124, 86, 0.20);
  box-shadow: 0 6px 18px rgba(84, 56, 28, 0.06);
  margin-bottom: 18px;
}
.eyebrow-icon {
  width: 26px;
  height: 26px;
  border-radius: 6px;
  object-fit: cover;
}
.eyebrow-text {
  font-size: 16px;
  font-weight: 700;
  letter-spacing: -0.01em;
  color: #8F4F24;
}
.hero-title {
  font-size: 52px;
  line-height: 1.12;
  font-weight: 700;
  letter-spacing: -0.025em;
  color: #1B1714;
  margin-bottom: 12px;
}
.hero-sub {
  font-size: 22px;
  line-height: 1.4;
  font-weight: 500;
  color: #635549;
  max-width: 580px;
}
.chip-row {
  display: flex;
  flex-wrap: wrap;
  justify-content: center;
  gap: 8px;
  margin-top: 15px;
}
.warm-chip {
  padding: 6px 12px;
  border-radius: 999px;
  background: rgba(255, 252, 247, 0.88);
  border: 1px solid rgba(164, 124, 86, 0.22);
  font-size: 15px;
  font-weight: 650;
  color: #4D4036;
  box-shadow: 0 4px 12px rgba(84, 56, 28, 0.05);
}
.warm-chip.jade {
  background: rgba(5, 125, 102, 0.11);
  border-color: rgba(5, 125, 102, 0.24);
  color: #056653;
}


/* iPhone Duo: book-style foldable. Inner = nearly square portrait panel with a hinge crease;
   outer = tall cover screen with a corner punch-hole camera. No Dynamic Island. */
.duo-shell {
  border-radius: 44px;
  padding: 9px;
  border: 2.5px solid transparent;
  background:
    linear-gradient(#050506, #050506) padding-box,
    linear-gradient(145deg, #8E9196 0%, #3A3C40 30%, #1F2023 55%, #5E6166 80%, #2A2B2E 100%) border-box;
  box-shadow: 0 30px 64px rgba(30, 22, 14, 0.26), 0 8px 18px rgba(30, 22, 14, 0.14);
  position: relative;
}
.duo-screen {
  width: 100%; height: 100%;
  border-radius: 34px;
  overflow: hidden;
  position: relative;
  background: #F2F2F7;
}
.duo-crease {
  position: absolute; top: 0; bottom: 0; left: 50%; width: 14px; transform: translateX(-50%);
  background: linear-gradient(90deg, rgba(0,0,0,0) 0%, rgba(0,0,0,0.055) 45%, rgba(255,255,255,0.10) 55%, rgba(0,0,0,0) 100%);
  pointer-events: none;
}
.duo-hinge {
  position: absolute; top: 18%; bottom: 18%; left: -6px; width: 4px; border-radius: 2px;
  background: linear-gradient(90deg, #2A2B2E 0%, #7A7D82 60%, #3A3C40 100%);
}
/* Folded (outer) iPhone Duo, traced from Xcode's iPhone Duo device chrome: hinge barrel on the left,
   nearly square left corners, rounded right corners, volume buttons on the top edge, power on the right. */
.duo-shell.outer { border-radius: 16px 50px 50px 16px; }
.duo-shell.outer .duo-screen { border-radius: 9px 40px 40px 9px; }
.duo-spine {
  position: absolute; left: -17px; top: 0.6%; bottom: 0.6%; width: 13px;
  border-radius: 10px 3px 3px 10px;
  background: linear-gradient(90deg, #5E6166 0%, #2A2B2E 45%, #1A1B1E 80%, #3A3C40 100%);
  box-shadow: 0 10px 24px rgba(30, 22, 14, 0.18);
}
.duo-top-btn {
  position: absolute; top: -6px; height: 4px; border-radius: 2px;
  background: linear-gradient(180deg, #7A7D82 0%, #2A2B2E 100%);
}
.duo-side-btn {
  position: absolute; right: -6px; width: 4px; border-radius: 2px;
  background: linear-gradient(90deg, #2A2B2E 0%, #7A7D82 100%);
}
.duo-camera {
  position: absolute; top: 16px; right: 18px; width: 15px; height: 15px; border-radius: 50%;
  background: #050506; box-shadow: inset 0 0 0 2px #1C1D20; z-index: 4;
}
/* Exact iPhone 15 Pro Max Portrait Proportions (430:932 -> 448x971 standard, 424x919 compact) */
.stage-center {
  position: relative;
  z-index: 3;
  flex: 1;
  display: flex;
  flex-direction: column;
  align-items: center;
  justify-content: center;
  padding: 18px 0 28px 0;
}
.iphone-shell {
  width: 442px;
  height: 935px;
  border-radius: 64px;
  padding: 7.5px;
  border: 2.5px solid transparent;
  background:
    linear-gradient(#050506, #050506) padding-box,
    linear-gradient(145deg, #8E9196 0%, #3A3C40 30%, #1F2023 55%, #5E6166 80%, #2A2B2E 100%) border-box;
  box-shadow:
    0 30px 64px rgba(30, 22, 14, 0.26),
    0 8px 18px rgba(30, 22, 14, 0.14);
  position: relative;
}
.iphone-shell.compact {
  width: 420px;
  height: 888px;
  border-radius: 61px;
}
.hw-btn-left-1, .hw-btn-left-2, .hw-btn-left-3, .hw-btn-right {
  position: absolute;
  width: 3px;
  border-radius: 2px;
  background: linear-gradient(90deg, #2A2B2E 0%, #7A7D82 60%, #3A3C40 100%);
  pointer-events: none;
}
/* Action button + volume buttons (left), side button (right), at iPhone 15 Pro Max proportions */
.hw-btn-left-1 { left: -5px; top: 168px; height: 32px; }
.hw-btn-left-2 { left: -5px; top: 228px; height: 60px; }
.hw-btn-left-3 { left: -5px; top: 302px; height: 60px; }
.hw-btn-right  { right: -5px; top: 252px; height: 92px; }
.iphone-shell.compact .hw-btn-left-1 { top: 160px; height: 30px; }
.iphone-shell.compact .hw-btn-left-2 { top: 216px; height: 57px; }
.iphone-shell.compact .hw-btn-left-3 { top: 287px; height: 57px; }
.iphone-shell.compact .hw-btn-right  { top: 239px; height: 87px; }

.iphone-screen {
  width: 100%;
  height: 100%;
  border-radius: 54px;
  overflow: hidden;
  background: #F2F2F7;
  position: relative;
}
.iphone-shell.compact .iphone-screen {
  border-radius: 51px;
}
.iphone-screen.dark { background: #0E0F11; }
.real-shot {
  width: 100%;
  height: 100%;
  display: block;
  object-fit: fill;
}
/* Genuine iOS Status Bar geometry aligned to real 59pt top safe area */
.ios-statusbar-overlay {
  position: absolute;
  top: 0;
  left: 0;
  right: 0;
  height: 58px;
  padding: 14px 18px 0 18px;
  display: flex;
  align-items: center;
  justify-content: space-between;
  font-size: 19px;
  font-weight: 700;
  letter-spacing: -0.02em;
  font-variant-numeric: tabular-nums;
  pointer-events: none;
  z-index: 5;
}
.iphone-shell.compact .ios-statusbar-overlay {
  height: 55px;
  padding: 13px 16px 0 16px;
  font-size: 18px;
}
.sb-ear-left {
  width: 124px;
  display: flex;
  align-items: center;
  justify-content: center;
  line-height: 1;
}
.sb-ear-right {
  width: 124px;
  display: flex;
  align-items: center;
  justify-content: center;
  gap: 7px;
}
.iphone-shell.compact .sb-ear-left,
.iphone-shell.compact .sb-ear-right {
  width: 116px;
}
.iphone-shell.compact .sb-ear-right {
  gap: 6px;
}
.di-pill {
  position: absolute;
  left: 50%;
  transform: translateX(-50%);
  top: 11px;
  width: 124px;
  height: 36px;
  border-radius: 999px;
  background: #000000;
}
.iphone-shell.compact .di-pill {
  top: 10.5px;
  width: 117px;
  height: 34px;
}
.home-indicator {
  position: absolute;
  bottom: 7px;
  left: 50%;
  transform: translateX(-50%);
  width: 132px;
  height: 4.5px;
  border-radius: 999px;
  pointer-events: none;
  z-index: 6;
}

/* Scene Photo Containers */
.photo-stage {
  position: relative;
  margin: 26px 32px 34px 32px;
  flex: 1;
  border-radius: 30px;
  overflow: hidden;
  box-shadow: 0 24px 60px rgba(64, 42, 22, 0.18), inset 0 0 0 1px rgba(255, 255, 255, 0.55);
}
.photo-stage img.bg { width: 100%; height: 100%; object-fit: cover; display: block; }
.photo-vignette {
  position: absolute;
  inset: 0;
  background: linear-gradient(180deg, rgba(35, 24, 15, 0.04) 0%, rgba(35, 24, 15, 0.0) 55%, rgba(35, 24, 15, 0.22) 100%);
  pointer-events: none;
}

/* Horizontal iPhone in Desk Cinema Scene (exact 932:430 landscape aspect -> screen 508x234) */
.iphone-landscape-wrap {
  position: absolute;
  left: 50%;
  bottom: 38px;
  transform: translateX(-50%);
  z-index: 6;
}
.iphone-landscape-shell {
  width: 528px;
  height: 254px;
  border-radius: 40px;
  padding: 7.5px;
  border: 2.5px solid transparent;
  background:
    linear-gradient(#050506, #050506) padding-box,
    linear-gradient(155deg, #8E9196 0%, #3A3C40 30%, #1F2023 55%, #5E6166 80%, #2A2B2E 100%) border-box;
  box-shadow:
    0 24px 44px rgba(26, 16, 8, 0.50),
    0 6px 14px rgba(26, 16, 8, 0.32);
}
.iphone-landscape-screen {
  width: 100%;
  height: 100%;
  border-radius: 30px;
  overflow: hidden;
  background: #000;
  position: relative;
}
.di-side {
  position: absolute;
  inset-inline-start: 9px;
  top: 50%;
  transform: translateY(-50%);
  width: 20px;
  height: 68px;
  border-radius: 999px;
  background: #000000;
  z-index: 4;
}

/* iPad Pro 13" Space Black Layout Rules (exact 4:3 inner screen 992x744) */
.ipad-header {
  position: relative;
  z-index: 4;
  padding: 34px 56px 0 56px;
  display: flex;
  flex-direction: column;
  align-items: center;
  text-align: center;
}
.ipad-header .hero-title { font-size: 58px; margin-bottom: 10px; }
.ipad-header .hero-sub { font-size: 24px; max-width: 1000px; }
.ipad-stage {
  position: relative;
  z-index: 3;
  flex: 1;
  display: flex;
  align-items: center;
  justify-content: center;
  padding: 16px 46px 28px 46px;
}
.ipad-shell {
  width: 968px;
  height: 734px;
  border-radius: 30px;
  padding: 14px;
  border: 2.5px solid transparent;
  background:
    linear-gradient(#060607, #060607) padding-box,
    linear-gradient(145deg, #8E9196 0%, #3A3C40 30%, #1F2023 55%, #5E6166 80%, #2A2B2E 100%) border-box;
  box-shadow:
    0 32px 68px rgba(30, 22, 14, 0.24),
    0 8px 20px rgba(30, 22, 14, 0.14);
  position: relative;
}
.ipad-camera-dot {
  position: absolute;
  top: 6px;
  left: 50%;
  transform: translateX(-50%);
  width: 5px;
  height: 5px;
  border-radius: 50%;
  background: #2C2E35;
  box-shadow: inset 0 0 0 1px rgba(100, 140, 210, 0.35);
  z-index: 6;
}
.ipad-screen {
  width: 100%;
  height: 100%;
  border-radius: 15px;  /* ≈2.2% of the 697px short side */
  background: #F2F2F7;
  overflow: hidden;
  position: relative;
}
.ipad-statusbar-overlay {
  position: absolute;
  top: 0;
  left: 0;
  right: 0;
  height: 24px;
  padding: 0 18px;
  display: flex;
  align-items: center;
  justify-content: space-between;
  font-size: 11px;
  font-weight: 600;
  font-variant-numeric: tabular-nums;
  z-index: 6;
  pointer-events: none;
}
.ipad-dots {
  display: flex;
  align-items: center;
  gap: 3px;
  opacity: 0.28;
}
.ipad-dots span {
  width: 3.2px;
  height: 3.2px;
  border-radius: 50%;
  background: currentColor;
}
.ipad-sb-right {
  display: flex;
  align-items: center;
  gap: 5px;
}

/* Living Room iPad Photo Scene (exact 4:3 iPad inside living room coffee table -> 624x468) */
.ipad-living-stage {
  position: relative;
  width: 1160px;
  height: 718px;
  border-radius: 30px;
  overflow: hidden;
  box-shadow: 0 26px 64px rgba(56, 36, 18, 0.22), inset 0 0 0 1px rgba(255, 255, 255, 0.55);
}
.ipad-living-stage img.bg { width: 100%; height: 100%; object-fit: cover; display: block; }
.ipad-table-wrap {
  position: absolute;
  left: 50%;
  bottom: 18px;
  transform: translateX(-50%);
  z-index: 6;
}
.ipad-table-shell {
  width: 640px;
  height: 484px;
  border-radius: 21px;
  padding: 9.5px;
  border: 2px solid transparent;
  background:
    linear-gradient(#060607, #060607) padding-box,
    linear-gradient(150deg, #8E9196 0%, #3A3C40 30%, #1F2023 55%, #5E6166 80%, #2A2B2E 100%) border-box;
  box-shadow:
    0 26px 52px rgba(24, 14, 6, 0.54),
    0 8px 18px rgba(24, 14, 6, 0.30);
  position: relative;
}
.ipad-table-screen {
  width: 100%;
  height: 100%;
  border-radius: 10px;
  overflow: hidden;
  background: #000;
  position: relative;
}
"""


def shot(device: str, ui_lang: str, filename: str) -> pathlib.Path:
    return RAW_SHOTS / device / ui_lang / filename


def status_overlay(airplane: bool = False, dark: bool = False, ipad: bool = False, compact: bool = False) -> str:
    fg = "#FFFFFF" if dark else "#000000"
    cell_w, cell_h = ("20", "13") if compact else ("21.5", "14")
    cell_svg = (
        f'<svg width="{cell_w}" height="{cell_h}" viewBox="0 0 17 11.5" fill="currentColor" aria-hidden="true">'
        '<rect x="0" y="7.3" width="3" height="4.2" rx="1"/>'
        '<rect x="4.5" y="5.1" width="3" height="6.4" rx="1"/>'
        '<rect x="9" y="2.7" width="3" height="8.8" rx="1"/>'
        '<rect x="13.5" y="0.3" width="3" height="11.2" rx="1"/>'
        '</svg>'
    )
    wifi_w, wifi_h = ("14", "10") if ipad else (("18.5", "13") if compact else ("20", "14"))
    wifi_svg = (
        f'<svg width="{wifi_w}" height="{wifi_h}" viewBox="0 0 16 12" fill="none" aria-hidden="true">'
        '<path d="M8 9.6a1.15 1.15 0 1 0 0 2.3 1.15 1.15 0 0 0 0-2.3Z" fill="currentColor"/>'
        '<path d="M5.1 7.6a4.2 4.2 0 0 1 5.8 0" stroke="currentColor" stroke-width="1.65" stroke-linecap="round"/>'
        '<path d="M2.6 5.0a7.8 7.8 0 0 1 10.8 0" stroke="currentColor" stroke-width="1.65" stroke-linecap="round"/>'
        '<path d="M0.6 2.5a10.9 10.9 0 0 1 14.8 0" stroke="currentColor" stroke-width="1.6" stroke-linecap="round"/>'
        '</svg>'
    )
    plane_sz = "12" if ipad else ("19" if compact else "20.5")
    airplane_svg = (
        f'<svg width="{plane_sz}" height="{plane_sz}" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true">'
        '<path d="M21 16v-2l-8-5V3.5a1.5 1.5 0 0 0-3 0V9l-8 5v2l8-2.5V19l-2 1.5V22l3.5-1 3.5 1v-1.5L13 19v-5.5l8 2.5Z"/>'
        '</svg>'
    )
    bat_w, bat_h = ("23", "11") if ipad else (("30", "14.5") if compact else ("32", "15.5"))
    battery_svg = (
        f'<svg width="{bat_w}" height="{bat_h}" viewBox="0 0 27 13" fill="none" aria-hidden="true">'
        '<rect x="0.7" y="0.9" width="22.5" height="11.2" rx="3.2" stroke="currentColor" stroke-opacity="0.48" stroke-width="1.25"/>'
        '<rect x="2.3" y="2.5" width="18.2" height="8" rx="1.8" fill="currentColor"/>'
        '<path d="M24.6 4.5v4a1.6 1.6 0 0 0 0-4Z" fill="currentColor" fill-opacity="0.48"/>'
        '</svg>'
    )
    if ipad:
        right_icons = f"{airplane_svg}" if airplane else f"{wifi_svg}"
        return f"""
        <div class="ipad-statusbar-overlay" dir="ltr" style="color:{fg};">
          <span>9:41</span>
          <div class="ipad-dots"><span></span><span></span><span></span></div>
          <div class="ipad-sb-right">
            {right_icons}
            <span style="font-size:10px;font-weight:600;">100%</span>
            {battery_svg}
          </div>
        </div>"""

    right_icons = f"{airplane_svg} {battery_svg}" if airplane else f"{cell_svg} {wifi_svg} {battery_svg}"
    return f"""
    <div class="ios-statusbar-overlay" dir="ltr" style="color:{fg};">
      <div class="sb-ear-left">9:41</div>
      <div class="di-pill"></div>
      <div class="sb-ear-right">{right_icons}</div>
    </div>"""


def hw_buttons_html() -> str:
    return (
        '<div class="hw-btn-left-1"></div>'
        '<div class="hw-btn-left-2"></div>'
        '<div class="hw-btn-left-3"></div>'
        '<div class="hw-btn-right"></div>'
    )


def home_indicator_html(dark: bool = False) -> str:
    bg = "rgba(255,255,255,0.42)" if dark else "rgba(0,0,0,0.22)"
    return f'<div class="home-indicator" style="background:{bg};"></div>'


import unicodedata as _ud
from PIL import ImageFont as _ImageFont

try:
    _SF = _ImageFont.truetype("/System/Library/Fonts/SFNS.ttf", 100)
    _SF.set_variation_by_name("Heavy")
except Exception:  # pragma: no cover - font not available
    _SF = None


def _sf_covered(line: str) -> bool:
    # Latin (incl. Vietnamese), Greek, Cyrillic and common punctuation are drawn with SF Pro.
    return all(ord(ch) < 0x0530 or 0x1E00 <= ord(ch) <= 0x1EFF or 0x2000 <= ord(ch) <= 0x206F for ch in line)


def _line_em(line: str) -> float:
    """Rendered width of one headline line in em."""
    if _SF is not None and _sf_covered(line):
        return _SF.getlength(line) / 100.0
    total = 0.0
    for ch in line:
        o = ord(ch)
        if _ud.category(ch) in ("Mn", "Me", "Cf"):
            continue                      # combining marks / joiners take no extra width
        if ch == " ":
            total += 0.27
        elif 0x1100 <= o <= 0x11FF or 0x2E80 <= o <= 0x9FFF or 0xAC00 <= o <= 0xD7AF or 0xF900 <= o <= 0xFAFF or 0xFF00 <= o <= 0xFFEF:
            total += 1.0                  # CJK, kana, Hangul, fullwidth
        else:
            total += 0.56                 # Arabic, Hebrew, Indic, Thai, …
    return total


def fitted_title_size(title: str, is_ipad: bool) -> float:
    """Largest headline size (up to the design size) at which every line fits on one line."""
    base, width = (58.0, 1270.0) if is_ipad else (52.0, 576.0)
    widest = max((_line_em(line) for line in title.split("\n")), default=1.0)
    return round(min(base, width / max(widest, 0.1)), 1)


def hero_header_html(pill: str, title: str, sub: str, chips: list[str] | None = None, is_ipad: bool = False, phone_stage: bool = False) -> str:
    chip_html = ""
    if chips:
        chip_html = '<div class="chip-row">' + "".join(
            f'<span class="warm-chip{" jade" if i == 0 else ""}">{e(c)}</span>' for i, c in enumerate(chips)
        ) + "</div>"
    if is_ipad:
        cls = "ipad-header"
    elif phone_stage:
        cls = "hero-header phone-stage"
    else:
        cls = "hero-header"
    return f"""
    <div class="{cls}">
      <div class="eyebrow-row">
        <img class="eyebrow-icon" src="{uri(ICON_PATH)}">
        <span class="eyebrow-text">{e(pill)}</span>
      </div>
      <h1 class="hero-title" style="font-size:{fitted_title_size(title, is_ipad)}px;">{br(title)}</h1>
      <p class="hero-sub">{e(sub)}</p>
      {chip_html}
    </div>"""


# ==============================================================================
# 6 iPhone Posters (1320 x 2868)
# ==============================================================================

def build_iphone_p1(c: dict, ui_lang: str) -> str:
    return f"""
    {hero_header_html(c["p1_pill"], c["p1_title"], c["p1_sub"])}
    <div class="photo-stage">
      <img class="bg" src="{uri(SCENES / 'scene_iphone_desk_bg.png')}">
      <div class="photo-vignette"></div>
      <div class="iphone-landscape-wrap">
        <div class="iphone-landscape-shell">
          <div class="iphone-landscape-screen">
            <div class="di-side"></div>
            <img class="real-shot" src="{uri(shot('iPhone', ui_lang, 'cinema_landscape.png'))}">
          </div>
        </div>
      </div>
    </div>"""


def build_iphone_p2(c: dict, ui_lang: str) -> str:
    # Watching video on iPhone while the REAL SwiftUI expanded Dynamic Island translates live!
    return f"""
    {hero_header_html(c["p2_pill"], c["p2_title"], c["p2_sub"], phone_stage=True)}
    <div class="stage-center">
      <div class="iphone-shell">
        {hw_buttons_html()}
        <div class="iphone-screen dark" style="display:flex;flex-direction:column;">
          <!-- Expanded Dynamic Island Floating Pill -->
          <div style="padding:12px 10px 8px 10px;background:#0E0F11;flex-shrink:0;">
            <div style="border-radius:35px;overflow:hidden;background:#000000;box-shadow:0 10px 24px rgba(0,0,0,0.48);">
              <img src="{uri(shot('iPhone', ui_lang, 'dynamic_island.png'))}" style="width:100%;height:auto;display:block;transform:scale(1.015);">
            </div>
          </div>

          <!-- Sleek Mobile Video Player -->
          <div style="position:relative;width:100%;aspect-ratio:16/9;background:#000;flex-shrink:0;">
            <img src="{uri(SCENES / 'scene_video_frame.png')}" style="width:100%;height:100%;object-fit:cover;display:block;">
            <div style="position:absolute;left:12px;right:12px;bottom:10px;">
              <div style="height:3.5px;background:rgba(255,255,255,0.28);border-radius:999px;overflow:hidden;margin-bottom:7px;">
                <div style="width:46%;height:100%;background:#FFFFFF;"></div>
              </div>
              <div style="display:flex;justify-content:space-between;font-size:11px;font-weight:700;color:#FFF;">
                <span>⏸ &nbsp; 14:22 / 31:08</span>
                <span>HD · 1.0x</span>
              </div>
            </div>
          </div>

          <!-- Video Details & Localized/Neutral Queue Cards -->
          <div style="flex:1;background:#16171A;padding:16px 18px;display:flex;flex-direction:column;gap:14px;color:#F5F5F7;">
            <div>
              <div style="font-size:16px;font-weight:750;line-height:1.32;margin-bottom:6px;">{e(c["p2_vid_title"])}</div>
              <div style="display:flex;align-items:center;justify-content:space-between;font-size:12px;color:rgba(255,255,255,0.62);">
                <span>{e(c["p2_vid_meta"])}</span>
                <span>31:08</span>
              </div>
            </div>

            <div style="display:flex;gap:8px;">
              <span style="padding:6px 12px;border-radius:999px;background:rgba(5,125,102,0.22);border:1px solid rgba(43,204,161,0.35);color:#2BCCA1;font-size:11.5px;font-weight:700;">🔊 Glose Audio</span>
              <span style="padding:6px 12px;border-radius:999px;background:rgba(255,255,255,0.08);color:rgba(255,255,255,0.85);font-size:11.5px;font-weight:600;">Dynamic Island</span>
            </div>

            <div style="border-top:1px solid rgba(255,255,255,0.08);padding-top:14px;display:flex;flex-direction:column;gap:12px;">
              <div style="display:flex;gap:12px;align-items:center;">
                <img src="{uri(SCENES / 'scene_ipad_livingroom_bg.png')}" style="width:116px;height:66px;object-fit:cover;border-radius:10px;opacity:0.9;">
                <div style="flex:1;display:flex;flex-direction:column;gap:8px;">
                  <div style="width:82%;height:11px;border-radius:6px;background:rgba(255,255,255,0.16);"></div>
                  <div style="width:48%;height:9px;border-radius:5px;background:rgba(255,255,255,0.09);"></div>
                </div>
              </div>
              <div style="display:flex;gap:12px;align-items:center;">
                <img src="{uri(SCENES / 'scene_iphone_desk_bg.png')}" style="width:116px;height:66px;object-fit:cover;border-radius:10px;opacity:0.9;">
                <div style="flex:1;display:flex;flex-direction:column;gap:8px;">
                  <div style="width:74%;height:11px;border-radius:6px;background:rgba(255,255,255,0.16);"></div>
                  <div style="width:42%;height:9px;border-radius:5px;background:rgba(255,255,255,0.09);"></div>
                </div>
              </div>
            </div>
          </div>
          {home_indicator_html(dark=True)}
        </div>
      </div>
    </div>"""


def build_iphone_shot_frame(pill: str, title: str, sub: str, shot_path: pathlib.Path, airplane: bool = False, chips: list[str] | None = None) -> str:
    shell_cls = "iphone-shell compact" if chips else "iphone-shell"
    return f"""
    {hero_header_html(pill, title, sub, chips=chips, phone_stage=True)}
    <div class="stage-center">
      <div class="{shell_cls}">
        {hw_buttons_html()}
        <div class="iphone-screen">
          {status_overlay(airplane=airplane, compact=bool(chips))}
          <img class="real-shot" src="{uri(shot_path)}">
          {home_indicator_html(dark=False)}
        </div>
      </div>
    </div>"""


def build_iphone_p3(c: dict, ui_lang: str) -> str:
    return build_iphone_shot_frame(c["p3_pill"], c["p3_title"], c["p3_sub"], shot("iPhone", ui_lang, "offline_meeting.png"), airplane=True)


def build_iphone_p4(c: dict, ui_lang: str) -> str:
    return build_iphone_shot_frame(c["p4_pill"], c["p4_title"], c["p4_sub"], shot("iPhone", ui_lang, "vision_chat.png"), airplane=True)


def build_iphone_p5(c: dict, ui_lang: str) -> str:
    return build_iphone_shot_frame(c["p5_pill"], c["p5_title"], c["p5_sub"], shot("iPhone", ui_lang, "settings_models.png"), airplane=False, chips=c["p5_chips"])


def build_iphone_p6(c: dict, ui_lang: str) -> str:
    return build_iphone_shot_frame(c["p6_pill"], c["p6_title"], c["p6_sub"], shot("iPhone", ui_lang, "archive_detail.png"), airplane=True, chips=c["p6_chips"])


# ==============================================================================
# iPhone Duo posters (same canvas and copy as iPhone; Duo screenshots in a Duo frame)
# ==============================================================================

def build_duo_frame(pill: str, title: str, sub: str, shot_path: pathlib.Path, outer: bool,
                    chips: list[str] | None = None) -> str:
    from PIL import Image as _I
    w, h = _I.open(shot_path).size
    landscape = w > h  # the unfolded inner screen is landscape, like an iPad
    shell_w = 500 if outer else (940 if landscape else 612)
    if chips and not landscape:
        shell_w -= 20
    screen_w = shell_w - 2 * 9 - 5
    shell_h = round(screen_w * h / w) + 2 * 9 + 5
    extras = ('<div class="duo-camera"></div>' if outer
              else ('<div class="duo-crease"></div>' if w > h else ''))
    if outer:  # button positions from the device chrome (514 px wide composite)
        k = shell_w / 514
        body_parts = (f'<div class="duo-spine"></div>'
                      f'<div class="duo-top-btn" style="left:{236 * k:.0f}px;width:{62 * k:.0f}px;"></div>'
                      f'<div class="duo-top-btn" style="left:{316 * k:.0f}px;width:{62 * k:.0f}px;"></div>'
                      f'<div class="duo-side-btn" style="top:{202 / 706 * 100:.1f}%;height:{90 * k:.0f}px;"></div>')
    else:
        body_parts = '<div class="duo-hinge"></div>'
    header = (hero_header_html(pill, title, sub, is_ipad=True) if landscape
              else hero_header_html(pill, title, sub, chips=chips, phone_stage=True))
    return f"""
    {header}
    <div class="{'ipad-stage' if landscape else 'stage-center'}">
      <div class="duo-shell{' outer' if outer else ''}" style="width:{shell_w}px;height:{shell_h}px;">
        {body_parts}
        <div class="duo-screen">
          <img class="real-shot" src="{uri(shot_path)}">
          {extras}
        </div>
      </div>
    </div>"""


def _duo_specs(folder: str, outer: bool):
    def p3(c, ui):
        return build_duo_frame(c["p3_pill"], c["p3_title"], c["p3_sub"], shot(folder, ui, "offline_meeting.png"), outer)

    def p4(c, ui):
        return build_duo_frame(c["p4_pill"], c["p4_title"], c["p4_sub"], shot(folder, ui, "vision_chat.png"), outer)

    def p5(c, ui):
        return build_duo_frame(c["p5_pill"], c["p5_title"], c["p5_sub"], shot(folder, ui, "settings_models.png"), outer, chips=c["p5_chips"])

    def p6(c, ui):
        return build_duo_frame(c["p6_pill"], c["p6_title"], c["p6_sub"], shot(folder, ui, "archive_detail.png"), outer, chips=c["p6_chips"])

    return [("03_offline_meeting_ai.png", p3), ("04_local_llm_vision.png", p4),
            ("05_ondevice_models.png", p5), ("06_privacy_archive.png", p6)]


DUO_SPECS = _duo_specs("iPhoneDuo", outer=False)
DUO_OUTER_SPECS = _duo_specs("iPhoneDuoOuter", outer=True)
DUO_PORTRAIT_SPECS = _duo_specs("iPhoneDuoPortrait", outer=False)  # unfolded, held in portrait


# ==============================================================================
# 6 iPad Posters (2752 x 2064)
# ==============================================================================

def build_ipad_p1(c: dict, ui_lang: str) -> str:
    return f"""
    {hero_header_html(c["p1_pill"], c["p1_title"], c["p1_sub"], is_ipad=True)}
    <div class="ipad-stage">
      <div class="ipad-living-stage">
        <img class="bg" src="{uri(SCENES / 'scene_ipad_livingroom_bg.png')}">
        <div class="photo-vignette"></div>
        <div class="ipad-table-wrap">
          <div class="ipad-table-shell">
            <div class="ipad-camera-dot"></div>
            <div class="ipad-table-screen">
              <img class="real-shot" src="{uri(shot('iPad', ui_lang, 'cinema_livingroom.png'))}">
            </div>
          </div>
        </div>
      </div>
    </div>"""


def build_ipad_p2(c: dict, ui_lang: str) -> str:
    return f"""
    {hero_header_html(c["p2_pill"], c["p2_title"], c["p2_sub"], is_ipad=True)}
    <div class="ipad-stage">
      <div class="ipad-shell">
        <div class="ipad-camera-dot"></div>
        <div class="ipad-screen" style="background:#0B0C0D;display:flex;flex-direction:column;">
          {status_overlay(dark=True, ipad=True)}
          <div style="flex:1;display:flex;padding:24px 8px 8px 8px;gap:6px;min-height:0;">
            <!-- Left 3/4 Video Player -->
            <div style="flex:3;border-radius:14px;overflow:hidden;position:relative;background:#111;">
              <img src="{uri(SCENES / 'scene_video_frame.png')}" style="width:100%;height:100%;object-fit:cover;display:block;">
              <div style="position:absolute;top:14px;inset-inline-start:16px;">
                <span style="padding:5px 12px;border-radius:999px;background:rgba(5,125,102,0.92);color:#FFF;font-size:11.5px;font-weight:700;">🔊 Glose Audio</span>
              </div>
              <div style="position:absolute;left:16px;right:16px;bottom:14px;padding:11px 16px;border-radius:14px;background:rgba(16,14,12,0.74);backdrop-filter:blur(10px);color:#FFF;">
                <div style="font-size:12.5px;font-weight:700;margin-bottom:7px;">{e(c["p2_vid_title"])}</div>
                <div style="height:4px;background:rgba(255,255,255,0.28);border-radius:999px;overflow:hidden;margin-bottom:8px;">
                  <div style="width:46%;height:100%;background:#FFFFFF;"></div>
                </div>
                <div style="display:flex;justify-content:space-between;font-size:12px;font-weight:650;">
                  <span>⏸ &nbsp; 14:22 / 31:08</span>
                  <span>AirPlay · HD</span>
                </div>
              </div>
            </div>

            <!-- Genuine iPadOS Split View Divider -->
            <div style="width:8px;display:flex;align-items:center;justify-content:center;">
              <div style="width:4px;height:44px;border-radius:999px;background:rgba(255,255,255,0.42);"></div>
            </div>

            <!-- Right 1/4 REAL Glose Cinema Mode Screenshot -->
            <div style="flex:1;border-radius:14px;overflow:hidden;background:#000;">
              <img class="real-shot" src="{uri(shot('iPad', ui_lang, 'cinema_split_quarter.png'))}">
            </div>
          </div>
        </div>
      </div>
    </div>"""


def build_ipad_shot_frame(pill: str, title: str, sub: str, shot_path: pathlib.Path, airplane: bool = False) -> str:
    return f"""
    {hero_header_html(pill, title, sub, is_ipad=True)}
    <div class="ipad-stage">
      <div class="ipad-shell">
        <div class="ipad-camera-dot"></div>
        <div class="ipad-screen">
          {status_overlay(airplane=airplane, ipad=True)}
          <img class="real-shot" src="{uri(shot_path)}">
        </div>
      </div>
    </div>"""


def build_ipad_p3(c: dict, ui_lang: str) -> str:
    return build_ipad_shot_frame(c["p3_pill"], c["p3_title"], c["p3_sub"], shot("iPad", ui_lang, "offline_meeting.png"), airplane=True)


def build_ipad_p4(c: dict, ui_lang: str) -> str:
    return build_ipad_shot_frame(c["p4_pill"], c["p4_title"], c["p4_sub"], shot("iPad", ui_lang, "vision_chat.png"), airplane=True)


def build_ipad_p5(c: dict, ui_lang: str) -> str:
    return build_ipad_shot_frame(c["p5_pill"], c["p5_title"], c["p5_sub"], shot("iPad", ui_lang, "settings_models.png"), airplane=False)


def build_ipad_p6(c: dict, ui_lang: str) -> str:
    return build_ipad_shot_frame(c["p6_pill"], c["p6_title"], c["p6_sub"], shot("iPad", ui_lang, "archive_library.png"), airplane=True)


IPHONE_SPECS = [
    ("01_cinema_desk.png", build_iphone_p1),
    ("02_video_dynamic_island.png", build_iphone_p2),
    ("03_offline_meeting_ai.png", build_iphone_p3),
    ("04_local_llm_vision.png", build_iphone_p4),
    ("05_ondevice_models.png", build_iphone_p5),
    ("06_privacy_archive.png", build_iphone_p6),
]

IPAD_SPECS = [
    ("01_cinema_livingroom.png", build_ipad_p1),
    ("02_ipad_splitview.png", build_ipad_p2),
    ("03_offline_meeting_ipad.png", build_ipad_p3),
    ("04_vision_chat_ipad.png", build_ipad_p4),
    ("05_ondevice_models_ipad.png", build_ipad_p5),
    ("06_privacy_archive_ipad.png", build_ipad_p6),
]


# Fonts are system-ui first: headless Chrome does not resolve -apple-system / "SF Pro Display" and its
# default sans-serif cannot stack diacritics (ữ, ή, ș, ř …). Per-language CSS overrides go here.
LANG_CSS: dict[str, str] = {}

# Measure each headline line as actually rendered and shrink the title only when a line would wrap.
FIT_TITLES_JS = """
document.querySelectorAll('.hero-title').forEach(function (h) {
  var ps = getComputedStyle(h.parentElement);
  var box = h.parentElement.clientWidth - parseFloat(ps.paddingLeft) - parseFloat(ps.paddingRight);
  var probe = h.cloneNode(true);
  probe.style.cssText += ';position:absolute;visibility:hidden;white-space:nowrap;width:auto;max-width:none;left:0;top:0';
  h.parentElement.appendChild(probe);
  var size = parseFloat(getComputedStyle(h).fontSize);
  for (var i = 0; i < 40 && probe.scrollWidth > box - 8; i++) {
    size -= 1; probe.style.fontSize = size + 'px';
  }
  h.style.fontSize = size + 'px';
  probe.remove();
});
"""


def wrap_html(body: str, is_rtl: bool, lang_code: str) -> str:
    direction = "rtl" if is_rtl else "ltr"
    return f"""<!doctype html>
<html lang="{e(lang_code)}" dir="{direction}">
<head>
<meta charset="utf-8">
<style>{COMMON_CSS}{LANG_CSS.get(lang_code, "")}</style>
</head>
<body>
  <div class="poster" dir="{direction}">
    <div class="glow-a"></div>
    <div class="glow-b"></div>
    {body}
  </div>
  <script>{FIT_TITLES_JS}</script>
</body>
</html>"""


def render_one(task: tuple[str, str, str, pathlib.Path, int, int]) -> tuple[pathlib.Path, tuple[int, int], str]:
    lang, family, filename, out_path, css_w, css_h = task
    ui_lang = UI_LANG_FOR_POSTER[lang]
    c = POSTER_COPY[lang]["iphone" if family.startswith("duo") else family]
    specs = {"iphone": IPHONE_SPECS, "ipad": IPAD_SPECS, "duo": DUO_SPECS, "duo_outer": DUO_OUTER_SPECS,
             "duo_portrait": DUO_PORTRAIT_SPECS}[family]
    builder = dict(specs)[filename]
    html_str = wrap_html(builder(c, ui_lang), is_rtl=(lang in RTL_LANGS), lang_code=lang)

    out_path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        tmp_dir = pathlib.Path(tmp)
        html_path = tmp_dir / "poster.html"
        raw_png = tmp_dir / "raw.png"
        html_path.write_text(html_str, encoding="utf-8")

        cmd = [
            CHROME_BIN,
            "--headless=new",
            "--disable-gpu",
            "--hide-scrollbars",
            "--no-first-run",
            "--no-default-browser-check",
            f"--user-data-dir={tmp_dir / 'profile'}",
            "--force-device-scale-factor=2",
            f"--window-size={css_w},{css_h}",
            f"--screenshot={raw_png}",
            html_path.as_uri(),
        ]
        res = subprocess.run(cmd, capture_output=True, text=True, timeout=30)
        if res.returncode != 0 or not raw_png.exists():
            raise RuntimeError(f"Chrome failed for {lang}/{family}/{filename}: {res.stderr}")

        im = Image.open(raw_png).convert("RGB")
        expected = (css_w * 2, css_h * 2)
        if im.size != expected:
            raise RuntimeError(f"Unexpected size {im.size} != {expected} for {out_path}")
        im.save(out_path, "PNG", optimize=True)
        return out_path, im.size, im.mode


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--langs", nargs="*", default=POSTER_LANGS)
    parser.add_argument("--only", nargs="*", default=None)
    parser.add_argument("--workers", type=int, default=6)
    parser.add_argument("--families", nargs="*", default=["iphone", "ipad"],
                        help="iphone ipad duo duo_outer duo_portrait (duo = iPhone Duo inner screen, landscape)")
    args = parser.parse_args()

    tasks = []
    fams = {"iphone": (IPHONE_SPECS, "iPhone", 660, 1434), "ipad": (IPAD_SPECS, "iPad", 1376, 1032),
            "duo": (DUO_SPECS, "iPhoneDuo", 1376, 1032), "duo_outer": (DUO_OUTER_SPECS, "iPhoneDuoOuter", 660, 1434),
            "duo_portrait": (DUO_PORTRAIT_SPECS, "iPhoneDuoPortrait", 660, 1434)}
    for lang in args.langs:
        for fam in args.families:
            specs, folder, w, h = fams[fam]
            for fn, _ in specs:
                if args.only and fn not in args.only:
                    continue
                tasks.append((lang, fam, fn, OUT_ROOT / lang / folder / fn, w, h))

    print(f"Compositing {len(tasks)} real-device App Store posters with {args.workers} workers...")
    done = 0
    with ThreadPoolExecutor(max_workers=args.workers) as pool:
        futures = [pool.submit(render_one, t) for t in tasks]
        for fut in as_completed(futures):
            path, size, mode = fut.result()
            done += 1
            if done % 12 == 0 or done == len(tasks):
                print(f"[{done}/{len(tasks)}] {path.relative_to(ROOT)} ({size[0]}x{size[1]} {mode})")


if __name__ == "__main__":
    main()
