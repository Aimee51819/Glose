#!/usr/bin/env python3
"""
Generate Apple App Store Connect "Header and Search Results" Creative Assets across
ALL 11 supported languages (33 flat RGB PNGs total, zero alpha):
  - 01_ProductPageHeader_3840x1646.png         (21:9, Art Safe Area 1646x661 @ x=1097, y=493)
  - 02_SearchResults_3840x2560.png             (3:2,  Art Safe Area 2168x1030 @ x=836, y=765)
  - 03_Universal_HeaderAndSearch_5244x2950.png (16:9, Art Safe Area 1402x962 @ x=1921, y=660)

Strictly follows Apple's App Store Asset Best Practices:
  - 01 Product Page Header: Clean, uncluttered Glose brand emblem + wordmark + concise
    single-line value promise on layered emerald acoustic curves (zero duplicate square
    icon, zero device collages, zero pricing/free tags, crisp under < and Share buttons).
  - 02 Search Results: High-impact 2-line headline + supporting caption paired with ONE
    giant upright Titanium iPhone showcasing real live bilingual UI.
  - 03 Universal: Centered brand lockup strictly within the 1402x962 safe region so it
    reads clearly across both Header and Search Result crops.
"""

from __future__ import annotations

import argparse
import html as htmllib
import pathlib
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor, as_completed
from PIL import Image, ImageDraw, ImageFont

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from poster_i18n import CREATIVE_COPY_EXTRA, POSTER_LANGS, RTL_LANGS, UI_LANG_FOR_POSTER  # noqa: E402

ROOT = pathlib.Path(__file__).resolve().parent.parent
RAW_SHOTS = ROOT / "AppStoreAssets/RawScreenshots"
ICON_PATH = ROOT / "TranslateMeApp/Assets.xcassets/AppIcon.appiconset/AppIcon.png"
GLYPH_PATH = ROOT / "AppStoreAssets/RawScenes/glose_glyph_white.png"
OUT_ROOT = ROOT / "AppStoreAssets/CreativeAssets"
CHROME_BIN = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"

CREATIVE_COPY = {
    "en": {
        "header_sub": "Live Bilingual Subtitles · Local AI",
        "search_title": "Live Bilingual\nSubtitles & AI",
        "search_desc": "On-device transcription, cinema\nsubtitles & offline local AI.",
    },
    "zh-Hans": {
        "header_sub": "端侧实时双语字幕 · 本地离线 AI",
        "search_title": "实时双语字幕\n端侧本地 AI",
        "search_desc": "离线语音转录翻译、电影字幕模式\n与完全私密的本地 AI 助手。",
    },
    "zh-Hant": {
        "header_sub": "端側即時雙語字幕 · 本機離線 AI",
        "search_title": "即時雙語字幕\n端側本機 AI",
        "search_desc": "離線語音轉錄翻譯、電影字幕模式\n與完全私密的本機 AI 助手。",
    },
    "fr": {
        "header_sub": "Sous-titres en direct · IA locale",
        "search_title": "Sous-titres live\net IA locale",
        "search_desc": "Transcription sur appareil, mode\ncinéma et assistant IA hors ligne.",
    },
    "ar": {
        "header_sub": "ترجمة ثنائية فورية · ذكاء محلي",
        "search_title": "ترجمة فورية\nوذكاء محلي",
        "search_desc": "نسخ وترجمة فورية على الجهاز\nووضع السينما وذكاء اصطناعي بلا نت.",
    },
    "ja": {
        "header_sub": "リアルタイム二言語字幕 · ローカル AI",
        "search_title": "リアルタイム\n二言語字幕 AI",
        "search_desc": "端末内で完結する文字起こし・翻訳\nシネマ字幕とオフライン AI。",
    },
    "ko": {
        "header_sub": "실시간 이중 자막 · 온디바이스 AI",
        "search_title": "실시간 이중 자막\n온디바이스 AI",
        "search_desc": "기기 내 실시간 받아쓰기와 번역,\n시네마 자막 및 오프라인 AI.",
    },
    "de": {
        "header_sub": "Live-Untertitel · Lokale KI",
        "search_title": "Live-Untertitel\n& Lokale KI",
        "search_desc": "Direkte Transkription auf dem Gerät,\nKinomodus & Offline-KI.",
    },
    "es": {
        "header_sub": "Subtítulos en vivo · IA local",
        "search_title": "Subtítulos live\ne IA local",
        "search_desc": "Transcripción en tu dispositivo,\nmodo cine e IA sin conexión.",
    },
    "it": {
        "header_sub": "Sottotitoli live · IA locale",
        "search_title": "Sottotitoli live\ne IA locale",
        "search_desc": "Trascrizione sul dispositivo,\nmodalità cinema e IA offline.",
    },
    "pt": {
        "header_sub": "Legendas ao vivo · IA local",
        "search_title": "Legendas live\ne IA local",
        "search_desc": "Transcrição no dispositivo,\nmodo cinema e IA offline.",
    },
}

CJK_LANGS = {"zh-Hans", "zh-Hant", "ja", "ko"}

# Exact Apple Official Specs (full_w, full_h, safe_x, safe_y, safe_w, safe_h)
FORMATS = {
    "01_ProductPageHeader_3840x1646.png": (3840, 1646, 1097, 493, 1646, 661),
    "02_SearchResults_3840x2560.png": (3840, 2560, 836, 765, 2168, 1030),
    "03_Universal_HeaderAndSearch_5244x2950.png": (5244, 2950, 1921, 660, 1402, 962),
}


def ensure_white_glyph() -> pathlib.Path:
    """Extract pure-white soundwave+quill glyph with smooth alpha from AppIcon.png."""
    if GLYPH_PATH.exists():
        return GLYPH_PATH
    im = Image.open(ICON_PATH).convert("RGB")
    w, h = im.size
    px = im.load()
    out = Image.new("RGBA", (w, h), (255, 255, 255, 0))
    opx = out.load()
    for y in range(h):
        for x in range(w):
            r, _, _ = px[x, y]
            t = (r - 100.0) / (242.0 - 100.0)
            a = 0 if t <= 0.0 else (255 if t >= 1.0 else int(round(t * 255)))
            opx[x, y] = (255, 255, 255, a)
    bbox = out.getbbox()
    if not bbox:
        raise RuntimeError(f"Failed to extract white glyph from {ICON_PATH}")
    x0, y0, x1, y1 = bbox
    pad = 16
    crop = Image.new("RGBA", (x1 - x0 + pad * 2, y1 - y0 + pad * 2), (255, 255, 255, 0))
    crop.paste(out.crop(bbox), (pad, pad))
    GLYPH_PATH.parent.mkdir(parents=True, exist_ok=True)
    crop.save(GLYPH_PATH, "PNG")
    return GLYPH_PATH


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
  background: #042E26;
  color: #FFFFFF;
}
.canvas {
  position: relative;
  width: 100%;
  height: 100%;
  overflow: hidden;
  background:
    radial-gradient(ellipse 72% 62% at 50% 24%, rgba(24, 201, 155, 0.42) 0%, rgba(14, 159, 125, 0.14) 46%, rgba(4, 46, 38, 0) 76%),
    linear-gradient(155deg, #0E9F7D 0%, #076A54 44%, #042E26 100%);
}
.bg-waves {
  position: absolute;
  inset: 0;
  width: 100%;
  height: 100%;
  pointer-events: none;
  z-index: 1;
}
.safe-stage {
  position: absolute;
  z-index: 4;
  display: flex;
  align-items: center;
  justify-content: center;
}
.glose-emblem {
  display: block;
  width: auto;
  filter: drop-shadow(0 10px 26px rgba(2, 28, 22, 0.34));
  flex-shrink: 0;
}
.glose-wordmark {
  font-weight: 800;
  letter-spacing: 0.16em;
  color: #FFFFFF;
  line-height: 1.0;
  text-shadow: 0 8px 26px rgba(2, 28, 22, 0.30);
}
.upright-phone {
  position: absolute;
  border-radius: 76px;
  padding: 14px;
  background: linear-gradient(155deg, #4B4742 0%, #1F1D1B 48%, #34302D 100%);
  box-shadow:
    0 36px 80px rgba(1, 22, 17, 0.50),
    0 12px 28px rgba(1, 22, 17, 0.28),
    inset 0 0 0 2px rgba(255, 255, 255, 0.26);
  z-index: 3;
  pointer-events: none;
}
.upright-phone-screen {
  width: 100%;
  height: 100%;
  border-radius: 62px;
  overflow: hidden;
  background: #F2F2F7;
  position: relative;
}
.upright-phone-screen img {
  width: 100%;
  height: 100%;
  display: block;
  object-fit: fill;
}
.upright-di {
  position: absolute;
  left: 50%;
  transform: translateX(-50%);
  top: 18px;
  width: 146px;
  height: 40px;
  border-radius: 999px;
  background: #000000;
  z-index: 5;
}
"""


def acoustic_waves_svg(w: int, h: int, focal_cx: float, focal_cy: float) -> str:
    """Layered Glose emerald-jade acoustic silhouettes & soft concentric sound arcs."""
    r1 = round(h * 0.42)
    r2 = round(h * 0.64)
    r3 = round(h * 0.88)
    y_hi = round(h * 0.58)
    y_mid = round(h * 0.68)
    y_low = round(h * 0.80)
    return f"""
    <svg class="bg-waves" viewBox="0 0 {w} {h}" preserveAspectRatio="none" xmlns="http://www.w3.org/2000/svg">
      <defs>
        <radialGradient id="topGlow" cx="{focal_cx / w:.3f}" cy="{focal_cy / h:.3f}" r="0.62">
          <stop offset="0%" stop-color="#22DFB0" stop-opacity="0.26"/>
          <stop offset="55%" stop-color="#0E9F7D" stop-opacity="0.08"/>
          <stop offset="100%" stop-color="#042E26" stop-opacity="0"/>
        </radialGradient>
        <linearGradient id="waveBack" x1="0" y1="0" x2="1" y2="1">
          <stop offset="0%" stop-color="#086953" stop-opacity="0.52"/>
          <stop offset="100%" stop-color="#054437" stop-opacity="0.68"/>
        </linearGradient>
        <linearGradient id="waveMid" x1="0" y1="0" x2="1" y2="0.6">
          <stop offset="0%" stop-color="#065342" stop-opacity="0.72"/>
          <stop offset="100%" stop-color="#033228" stop-opacity="0.82"/>
        </linearGradient>
        <linearGradient id="waveFront" x1="0" y1="0" x2="1" y2="1">
          <stop offset="0%" stop-color="#04352B" stop-opacity="0.92"/>
          <stop offset="100%" stop-color="#02211A" stop-opacity="0.96"/>
        </linearGradient>
      </defs>
      <rect width="{w}" height="{h}" fill="url(#topGlow)"/>
      <circle cx="{focal_cx}" cy="{focal_cy}" r="{r1}" fill="none" stroke="#8CF7D6" stroke-opacity="0.08" stroke-width="2.5"/>
      <circle cx="{focal_cx}" cy="{focal_cy}" r="{r2}" fill="none" stroke="#8CF7D6" stroke-opacity="0.06" stroke-width="2"/>
      <circle cx="{focal_cx}" cy="{focal_cy}" r="{r3}" fill="none" stroke="#8CF7D6" stroke-opacity="0.045" stroke-width="2"/>
      <path d="M 0 {y_hi + round(h * 0.06)} C {w * 0.24:.1f} {y_hi - h * 0.14:.1f}, {w * 0.56:.1f} {y_hi + h * 0.18:.1f}, {w} {y_hi - h * 0.04:.1f} L {w} {h} L 0 {h} Z" fill="url(#waveBack)"/>
      <path d="M 0 {y_hi + round(h * 0.06)} C {w * 0.24:.1f} {y_hi - h * 0.14:.1f}, {w * 0.56:.1f} {y_hi + h * 0.18:.1f}, {w} {y_hi - h * 0.04:.1f}" fill="none" stroke="rgba(110, 245, 206, 0.22)" stroke-width="2.5"/>
      <path d="M 0 {y_mid - round(h * 0.02)} C {w * 0.30:.1f} {y_mid + h * 0.15:.1f}, {w * 0.68:.1f} {y_mid - h * 0.12:.1f}, {w} {y_mid + h * 0.08:.1f} L {w} {h} L 0 {h} Z" fill="url(#waveMid)"/>
      <path d="M 0 {y_low + round(h * 0.05)} C {w * 0.28:.1f} {y_low - h * 0.09:.1f}, {w * 0.64:.1f} {y_low + h * 0.10:.1f}, {w} {y_low - h * 0.03:.1f} L {w} {h} L 0 {h} Z" fill="url(#waveFront)"/>
    </svg>"""


def build_header_21x9(lang: str, c: dict, ui_lang: str) -> str:
    # Canvas @1x CSS: 1920 x 823 | Safe Area: left=548.5, top=246.5, width=823, height=330.5
    sub_size = 31 if lang in CJK_LANGS else 27
    return f"""
    {acoustic_waves_svg(1920, 823, 960, 390)}
    <div class="safe-stage" style="left:548.5px;top:246.5px;width:823px;height:330.5px;">
      <div style="width:100%;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:14px;text-align:center;">
        <img class="glose-emblem" src="{uri(GLYPH_PATH)}" style="height:112px;">
        <div class="glose-wordmark" style="font-size:90px;">GLOSE</div>
        <div style="font-size:{sub_size}px;line-height:1.2;font-weight:600;color:rgba(235, 255, 248, 0.94);white-space:nowrap;text-shadow:0 4px 14px rgba(2,28,22,0.26);">
          {e(c["header_sub"])}
        </div>
      </div>
    </div>"""


def build_search_3x2(lang: str, c: dict, ui_lang: str) -> str:
    # Canvas @1x CSS: 1920 x 1280 | Safe Area: left=418, top=382.5, width=1084, height=515
    is_cjk = lang in CJK_LANGS
    is_rtl = lang in RTL_LANGS
    title_size = 112 if is_cjk else 98
    desc_size = 38 if is_cjk else 34
    align = "right" if is_rtl else "left"
    meet_phone = RAW_SHOTS / "iPhone" / ui_lang / "offline_meeting.png"
    wave_focal_x = 1380 if is_rtl else 540
    return f"""
    {acoustic_waves_svg(1920, 1280, wave_focal_x, 420)}
    <div style="position:absolute;inset-inline-start:148px;top:230px;width:920px;height:830px;display:flex;flex-direction:column;justify-content:space-between;align-items:flex-start;text-align:{align};z-index:4;">
      <h1 style="font-size:{title_size}px;line-height:1.12;font-weight:800;letter-spacing:-0.02em;color:#FFFFFF;text-shadow:0 8px 28px rgba(3, 38, 30, 0.28);width:100%;">
        {br(c["search_title"])}
      </h1>
      <p style="font-size:{desc_size}px;line-height:1.4;font-weight:500;color:rgba(236, 255, 249, 0.90);text-shadow:0 4px 16px rgba(2, 28, 22, 0.25);width:100%;">
        {br(c["search_desc"])}
      </p>
    </div>

    <div class="upright-phone" style="inset-inline-end:132px;top:108px;width:556px;height:1188px;border-radius:76px;padding:14px;">
      <div class="upright-phone-screen" style="border-radius:62px;">
        <div class="upright-di"></div>
        <img src="{uri(meet_phone)}">
      </div>
    </div>"""


def build_universal_16x9(lang: str, c: dict, ui_lang: str) -> str:
    # Canvas @1x CSS: 2622 x 1475 | Safe Area: left=960.5, top=330, width=701, height=481
    title_size = 58 if lang in CJK_LANGS else 50
    return f"""
    {acoustic_waves_svg(2622, 1475, 1311, 560)}
    <div class="safe-stage" style="left:960.5px;top:330px;width:701px;height:481px;">
      <div style="width:100%;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:18px;text-align:center;">
        <img class="glose-emblem" src="{uri(GLYPH_PATH)}" style="height:150px;">
        <div class="glose-wordmark" style="font-size:120px;">GLOSE</div>
        <div style="font-size:{title_size}px;line-height:1.2;font-weight:700;color:rgba(236, 255, 249, 0.94);text-shadow:0 4px 18px rgba(2,28,22,0.28);">
          {br(c["search_title"])}
        </div>
      </div>
    </div>"""


BUILDERS = {
    "01_ProductPageHeader_3840x1646.png": build_header_21x9,
    "02_SearchResults_3840x2560.png": build_search_3x2,
    "03_Universal_HeaderAndSearch_5244x2950.png": build_universal_16x9,
}


def wrap_html(body: str, lang: str) -> str:
    direction = "rtl" if lang in RTL_LANGS else "ltr"
    return f"""<!doctype html>
<html lang="{e(lang)}" dir="{direction}">
<head>
<meta charset="utf-8">
<style>{COMMON_CSS}</style>
</head>
<body>
  <div class="canvas" dir="{direction}">
    {body}
  </div>
</body>
</html>"""


def render_one(task: tuple[str, str]) -> tuple[pathlib.Path, tuple[int, int], str]:
    lang, filename = task
    ui_lang = UI_LANG_FOR_POSTER[lang]
    c = CREATIVE_COPY.get(lang) or CREATIVE_COPY_EXTRA[lang]
    full_w, full_h, *_ = FORMATS[filename]
    css_w, css_h = full_w // 2, full_h // 2

    html_str = wrap_html(BUILDERS[filename](lang, c, ui_lang), lang)
    out_path = OUT_ROOT / lang / filename
    out_path.parent.mkdir(parents=True, exist_ok=True)

    with tempfile.TemporaryDirectory() as tmp:
        tmp_dir = pathlib.Path(tmp)
        html_path = tmp_dir / "creative.html"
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
        res = subprocess.run(cmd, capture_output=True, text=True, timeout=60)
        if res.returncode != 0 or not raw_png.exists():
            raise RuntimeError(f"Chrome failed for {lang}/{filename}: {res.stderr}")

        im = Image.open(raw_png).convert("RGB")
        if im.size != (full_w, full_h):
            raise RuntimeError(f"Unexpected size {im.size} != {(full_w, full_h)} for {out_path}")
        im.save(out_path, "PNG", compress_level=4)
        return out_path, im.size, im.mode


def write_safe_zone_sheet(lang: str, dest: pathlib.Path) -> None:
    panels = []
    target_w = 1200
    for fn, (fw, fh, sx, sy, sw, sh) in FORMATS.items():
        p = OUT_ROOT / lang / fn
        if not p.exists():
            continue
        with Image.open(p) as im:
            vis = im.convert("RGB")
            draw = ImageDraw.Draw(vis)
            for inset in range(6):
                draw.rectangle(
                    [sx + inset, sy + inset, sx + sw - inset, sy + sh - inset],
                    outline=(0, 230, 110),
                )
            nh = round(fh * (target_w / fw))
            panels.append(vis.resize((target_w, nh), Image.Resampling.LANCZOS))
    if not panels:
        return
    gap = 20
    total_h = sum(p.height for p in panels) + gap * (len(panels) - 1)
    sheet = Image.new("RGB", (target_w, total_h), (28, 28, 30))
    y = 0
    for p in panels:
        sheet.paste(p, (0, y))
        y += p.height + gap
    dest.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(dest, "PNG", optimize=True)


def write_iphone_appstore_preview(lang: str, dest: pathlib.Path) -> None:
    """Render side-by-side realistic iPhone App Store Product Page Header + Search Card preview."""
    header_p = OUT_ROOT / lang / "01_ProductPageHeader_3840x1646.png"
    search_p = OUT_ROOT / lang / "02_SearchResults_3840x2560.png"
    if not header_p.exists() or not search_p.exists():
        return

    with tempfile.TemporaryDirectory() as tmp:
        tmp_dir = pathlib.Path(tmp)
        html_path = tmp_dir / "preview.html"
        raw_png = tmp_dir / "preview.png"
        html_str = f"""<!doctype html>
<html>
<head>
<meta charset="utf-8">
<style>
* {{ box-sizing: border-box; margin: 0; padding: 0; }}
body {{
  width: 980px;
  height: 920px;
  background: #F4F5F7;
  font-family: system-ui, -apple-system, "SF Pro Display", "PingFang SC", sans-serif;
  display: flex;
  align-items: center;
  justify-content: center;
  gap: 44px;
  color: #111;
}}
.phone {{
  width: 410px;
  height: 850px;
  border-radius: 56px;
  padding: 12px;
  background: #1C1C1E;
  box-shadow: 0 28px 60px rgba(0,0,0,0.22);
}}
.screen {{
  width: 100%;
  height: 100%;
  border-radius: 45px;
  overflow: hidden;
  background: #FFFFFF;
  position: relative;
  display: flex;
  flex-direction: column;
}}
.status {{
  position: absolute;
  top: 0; left: 0; right: 0;
  height: 54px;
  padding: 14px 26px 0;
  display: flex;
  align-items: center;
  justify-content: space-between;
  font-size: 15px;
  font-weight: 700;
  z-index: 6;
}}
.di {{
  position: absolute;
  left: 50%; transform: translateX(-50%);
  top: 11px;
  width: 114px; height: 31px;
  border-radius: 999px;
  background: #000;
}}
.nav-row {{
  position: absolute;
  top: 52px; left: 16px; right: 16px;
  display: flex;
  justify-content: space-between;
  z-index: 6;
}}
.nav-btn {{
  width: 38px; height: 38px;
  border-radius: 50%;
  background: rgba(255,255,255,0.72);
  backdrop-filter: blur(12px);
  display: flex;
  align-items: center;
  justify-content: center;
  font-size: 18px;
  font-weight: 700;
  color: #111;
}}
.header-crop {{
  width: 100%;
  height: 274px;
  position: relative;
  overflow: hidden;
  background: #042E26;
}}
.header-crop img {{
  position: absolute;
  left: 50%; top: 50%;
  transform: translate(-50%, -46%);
  height: 100%;
  width: auto;
  min-width: 100%;
  object-fit: cover;
}}
.app-meta {{
  padding: 18px 20px;
  display: flex;
  align-items: center;
  gap: 16px;
}}
.app-meta img {{
  width: 96px; height: 96px;
  border-radius: 22px;
  box-shadow: 0 4px 12px rgba(0,0,0,0.12);
}}
.get-btn {{
  margin-top: 10px;
  display: inline-block;
  padding: 6px 24px;
  border-radius: 999px;
  background: #007AFF;
  color: #fff;
  font-size: 15px;
  font-weight: 700;
}}
.search-bar {{
  margin: 62px 18px 14px;
  padding: 10px 16px;
  border-radius: 999px;
  background: #EFEFF4;
  font-size: 16px;
  color: #3C3C43;
  font-weight: 500;
}}
.search-row {{
  padding: 10px 18px 14px;
  display: flex;
  align-items: center;
  gap: 12px;
}}
.search-row img {{
  width: 58px; height: 58px;
  border-radius: 14px;
}}
.search-card {{
  margin: 4px 18px;
  border-radius: 18px;
  overflow: hidden;
  box-shadow: 0 8px 24px rgba(0,0,0,0.10);
}}
.search-card img {{
  width: 100%;
  display: block;
}}
</style>
</head>
<body>
  <div class="phone">
    <div class="screen">
      <div class="status" style="color:#fff;"><span>9:41</span><div class="di"></div><span>5G</span></div>
      <div class="nav-row"><div class="nav-btn">&lsaquo;</div><div class="nav-btn">&uarr;</div></div>
      <div class="header-crop"><img src="{uri(header_p)}"></div>
      <div class="app-meta">
        <img src="{uri(ICON_PATH)}">
        <div>
          <div style="font-size:21px;font-weight:700;line-height:1.15;">Glose: Transcribe &amp; Translate</div>
          <div style="font-size:13px;color:#666;margin-top:3px;">Local AI Live Translator</div>
          <div class="get-btn">Get</div>
        </div>
      </div>
      <div style="margin:6px 20px;border-top:1px solid #ECECEE;padding-top:12px;display:flex;justify-content:space-between;font-size:11px;color:#8E8E93;text-align:center;">
        <div>AGE<br><strong style="font-size:16px;color:#636366;">4+</strong></div>
        <div>CHART<br><strong style="font-size:16px;color:#636366;">Utilities</strong></div>
        <div>DEVELOPER<br><strong style="font-size:14px;color:#636366;">Zonghang Fu</strong></div>
        <div>LANGUAGES<br><strong style="font-size:16px;color:#636366;">11</strong></div>
      </div>
    </div>
  </div>

  <div class="phone">
    <div class="screen">
      <div class="status" style="color:#111;"><span>9:41</span><div class="di"></div><span>5G</span></div>
      <div class="search-bar">Q &nbsp;Glose</div>
      <div class="search-row">
        <img src="{uri(ICON_PATH)}">
        <div style="flex:1;">
          <div style="font-size:17px;font-weight:700;">Glose: Transcribe &amp; Translate</div>
          <div style="font-size:13px;color:#666;">Local AI Live Translator</div>
        </div>
        <div class="get-btn" style="margin:0;background:#EFEFF4;color:#007AFF;">Get</div>
      </div>
      <div class="search-card">
        <img src="{uri(search_p)}">
      </div>
    </div>
  </div>
</body>
</html>"""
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
            "--window-size=980,920",
            f"--screenshot={raw_png}",
            html_path.as_uri(),
        ]
        res = subprocess.run(cmd, capture_output=True, text=True, timeout=60)
        if res.returncode != 0 or not raw_png.exists():
            raise RuntimeError(f"Preview Chrome failed: {res.stderr}")
        im = Image.open(raw_png).convert("RGB")
        dest.parent.mkdir(parents=True, exist_ok=True)
        im.save(dest, "PNG", compress_level=4)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--langs", nargs="*", default=POSTER_LANGS)
    parser.add_argument("--workers", type=int, default=6)
    parser.add_argument("--safe-check-dir", default=None)
    args = parser.parse_args()

    ensure_white_glyph()
    tasks = [(lang, fn) for lang in args.langs for fn in FORMATS]
    print(f"Rendering {len(tasks)} Creative Assets across {len(args.langs)} languages...")
    done = 0
    with ThreadPoolExecutor(max_workers=args.workers) as pool:
        futs = [pool.submit(render_one, t) for t in tasks]
        for fut in as_completed(futs):
            path, size, mode = fut.result()
            done += 1
            print(f"[{done}/{len(tasks)}] {path.relative_to(ROOT)} ({size[0]}x{size[1]} {mode})")

    if args.safe_check_dir:
        check_dir = pathlib.Path(args.safe_check_dir)
        for lang in args.langs:
            write_safe_zone_sheet(lang, check_dir / f"creative_safe_zones_{lang}.png")
        for lang in [l for l in ("zh-Hans", "en") if l in args.langs]:
            write_iphone_appstore_preview(lang, check_dir / f"iphone_appstore_preview_{lang}.png")


if __name__ == "__main__":
    main()
