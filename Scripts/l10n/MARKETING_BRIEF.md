# Glose marketing content brief (screenshot scenarios + poster copy)

Read TRANSLATOR_BRIEF.md first — the same rules apply (brand/model names untouched, Apple terminology).

## 1. Screenshot scenario — `Scripts/l10n/scenarios/<code>.json`
Demo content shown inside real App Store screenshots for UI language <code>. Template:
`Scripts/l10n/scenarios/zh-Hans.json` (Chinese) — produce the same JSON structure, same array
lengths, same keys, with every value written natively in the target language. Set "targetLang" to
the code. English source sentences these translate are in `_english_source.json` and in
`sharedMeetOrig` (meeting transcript, see zh-Hans meetTrans for meaning).
- Keep numbers, dates, names (Lucas, Claire, Paris, Milan, Zurich, Le Marais, FSC, Q4, €180,000),
  Markdown (**bold**, *italic*, bullets "• ", "\n") exactly in place, localized naturally.
- visionQAs: a French café menu is photographed; answers explain it in the target language and keep
  the French dish names/quotes in French (as the template does).
- archiveTitles: 11 short meeting/recording titles, natural for the locale (≤ 32 characters).
- Subtitles (cinemaTrans, splitTrans, islandTrans) should sound like natural film/talk subtitles.

## 2. Poster copy — `Scripts/l10n/posters/<code>.json`
Template: `Scripts/l10n/posters/en.json` (also see zh-Hans.json). Same keys. Marketing headlines:
punchy, consumer-friendly, no jargon. Line breaks "\n" in *_title split the headline into two
balanced lines (keep exactly one "\n" in every *_title). Keep *_title lines short (≤ 18 CJK chars or
≤ 26 Latin chars per line); *_sub ≤ 110 characters; pills ≤ 32 characters; chips 1–3 words.
"creative": header_sub ≤ 40 chars, search_title two short lines with one "\n", search_desc ≤ 140.

Validate: `python3 Scripts/l10n/check_marketing.py <code>` must print OK.
