# App Store metadata translation brief (Glose 2.0)

Source: `metadata/en-US.json` (English) — also look at `metadata/zh-Hans.json` for intent.
Write ONE file per locale: `metadata/<locale>.json` with exactly these keys:
name, subtitle, description, keywords, promotionalText, whatsNew, supportUrl, marketingUrl.

Rules
- Write natively, as a top App Store marketer for that market would — not a literal translation.
- Never translate: Glose, Apple, iPhone, iPad, Dynamic Island, NVIDIA, Nemotron, Hy-MT, Qwen, OpenAI,
  Anthropic, Gemini, DeepSeek, Groq, OpenRouter, Ollama, Vision OCR, Split View, API.
- name: must start with "Glose: " and be ≤ 30 characters total (e.g. "Glose: <short 'transcribe & translate'>").
- subtitle: ≤ 30 characters.
- promotionalText: ≤ 170 characters.
- description: ≤ 4000 characters; keep the same sections, bullets ("• ") and line breaks as the source,
  but remove the two-space indentation at line starts. Section headings in UPPERCASE where the script has case.
- keywords: ≤ 100 characters (count characters, not bytes), comma-separated with NO spaces after commas,
  local search terms people actually type; do not repeat words from the name/subtitle; no brand names of
  competitors.
- whatsNew: three bullet lines like the source (new UI; app in 80+ languages; localized for every App Store
  language/region).
- supportUrl / marketingUrl: copy unchanged from the source.
- Valid JSON, UTF-8, "\n" for line breaks.

For locales that ALREADY have a file (existing copy is live and must not change): only set "whatsNew";
leave every other field byte-for-byte unchanged.

Validate with: `python3 check_metadata.py <locale> ...` (must print OK for each).
