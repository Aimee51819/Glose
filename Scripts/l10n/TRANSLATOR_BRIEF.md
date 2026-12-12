# Glose UI translation brief

Glose is an iOS/iPadOS app for on-device live transcription, bilingual subtitles, an offline meeting
AI assistant, and a local LLM chat with photo OCR. These strings are its UI: tab names, buttons,
settings rows, status messages, errors, and short help text.

## Files

- Source: `Scripts/l10n/catalog.json` — a list of `{id, zh, en, where}`. `en` is the primary source,
  `zh` (Simplified Chinese) is the original authoring language: use it to resolve ambiguity.
  `where` is the Swift file:line it comes from (context: e.g. `SettingsView` = settings row,
  `LiveControlBar` = button on a floating dock, `CinemaSubtitleView` = full-screen subtitle overlay).
- Output: `Scripts/l10n/translations/<code>.json` — a JSON object `{ "<id>": "<translation>" }`.
  If the file already exists, keep good existing entries and only add missing ids / fix errors.
- Validate: `python3 Scripts/l10n/build.py --check <code>` must print `OK`.

## Rules

1. **Never translate** brand, product and model names: Glose, Glose Audio, Apple, NVIDIA, Nemotron,
   Nemotron 3.5, Hy-MT, Hy-MT3, Qwen, Qwen3.5, Core ML, ANE, Metal, GPU, OpenAI, Anthropic, Gemini,
   DeepSeek, Groq, OpenRouter, Ollama, Hugging Face, HF-Mirror, GitHub, ReplayKit, App Group,
   Meeting Me, Tencent Hunyuan, Alibaba Qwen, iPhone, iPad, macOS. Keep technical tokens as-is:
   API, API Key, URL, LAN, LLM, ASR, DSP, OCR, MB, GB, MP3/M4A/WAV/MP4, `.wav`, Wi-Fi, Markdown,
   model sizes like `1.8B`, `2B`, `0.8B`.
2. Keep placeholders `{0}`, `{1}` … exactly (they may move inside the sentence). Keep the same
   number of line breaks (`\n`). Keep symbols `→ · … • —`, emoji, quotes style may follow the
   locale. Keep Markdown links `[text](url)` (translate only `text`).
3. Use **Apple's official iOS terminology for that locale** for system concepts: Settings,
   Dynamic Island, Live Activities, Lock Screen, Voice Memos, Split View, Stage Manager,
   Share Sheet, Screen Recording/Broadcast, Files, Photos, Camera, Microphone, Speech Recognition,
   Local Network. Match the register Apple uses in that language (e.g. German "du", French "vous").
4. Be **concise**: these are UI labels. Short labels (tabs, buttons, chips, ≤ 3 words in English)
   should stay short — aim for at most ~1.4× the English length. Do not add explanations.
5. Translate meaning, not word-for-word. "Library" = the app's recordings archive; "Live" = live
   transcription tab; "Cinema" = full-screen large subtitle display mode; "Original" = source
   transcript; "Transcribe" = speech-to-text.
6. Language names inside strings (e.g. "English (US)") are translated normally.
7. Output must be valid UTF-8 JSON. Escape `"` and `\` properly; write real newlines as `\n`.

## Model descriptions (separate list)

Model blurbs (e.g. "102-language translation specialist (Metal GPU, ~1.35 GB)") live in
`Scripts/l10n/models_catalog.json` (`{key, zh, en}`) and are translated into
`Scripts/l10n/model_translations/<code>.json` as `{ "<key>": "<translation>" }`.
Keep sizes and hardware tokens (Metal GPU, ANE, Core ML, MB/GB) verbatim.

License / legal text is intentionally **not** translated (Chinese or English only, via `trLegal`).
