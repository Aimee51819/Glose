<div align="center">

<img src="docs/screenshots/app_icon.png" width="116" height="116" alt="Glose App Icon" />

# Glose: Transcribe & Translate

### 100% On-Device Live Bilingual Subtitles, Cinema Mode & Offline Local LLM Assistant for iPhone and iPad

<p>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-GPL--3.0-057D66.svg?style=flat-square" alt="GPL-3.0 License" /></a>
  <img src="https://img.shields.io/badge/Version-2.1-057D66.svg?style=flat-square" alt="Version 2.1" />
  <img src="https://img.shields.io/badge/Platform-iOS%2018%2B%20%7C%20iPadOS%2018%2B-1C1C1E.svg?style=flat-square" alt="Platform" />
  <img src="https://img.shields.io/badge/Privacy-100%25%20On--Device%20%C2%B7%20Zero%20Accounts-057D66.svg?style=flat-square" alt="Privacy" />
  <img src="https://img.shields.io/badge/Price-100%25%20Free-8F4F24.svg?style=flat-square" alt="Free" />
  <a href="https://github.com/Zonghang-FU/Meeting-Me"><img src="https://img.shields.io/badge/macOS%20Sister%20App-Meeting%20Me-2F6FEB.svg?style=flat-square" alt="Meeting Me" /></a>
</p>

**English** ·
[简体中文](docs/README.zh-Hans.md) ·
[Français](docs/README.fr.md) ·
[Español](docs/README.es.md) ·
[العربية](docs/README.ar.md)

</div>

---

**Glose** turns your iPhone and iPad into a low-latency local speech transcriber, bilingual subtitle board, and completely offline local LLM workspace—no accounts, no subscriptions, no analytics, and zero unrequested cloud traffic.

Built to make Apple Silicon iPhones and iPads feel like dedicated real-time translation & meeting hardware, **Glose** pairs native **Apple Speech / Apple Translate** with tuned open-source models (**NVIDIA Nemotron**, **Tencent Hy-MT**, and **Alibaba Qwen**), engineered specifically for mobile latency, sentence-boundary stability, and iOS memory limits.

> **Looking for macOS?** Check out our desktop sister project [**Meeting Me**](https://github.com/Zonghang-FU/Meeting-Me) for native macOS live translation, stealth floating windows, local RAG knowledge bases, and desktop meeting assistance.

---

## What's New in 2.1

- Apple Intelligence support: AI translation, Q&A and summaries with no model download (on supported devices)
- New Cohere Transcribe 2.0 and Nano speech models, with an optional clean transcript
- New Hybrid Mode: Apple Speech writes live text, Cohere re-recognizes each sentence — far lower system load
- Smarter live sentence breaks (long sentences stay whole) and more reliable audio file transcription
- Auto language detection picks the downloaded model with the lightest system load
- Temperature monitor and performance records; memory checks before downloading and loading models

## What's New in 2.0

- **All-new "Aurora" interface** for iPhone and iPad, with switchable green, blue and gold themes (the app icon follows the theme).
- **Guided first launch:** pick speech and translation languages, get model recommendations, and download them in the background.
- **83 interface languages**, plus localized App Store pages for every App Store language and region.
- **Apple language-pack management:** see whether Apple speech and translation packs are installed, download them in place, or switch to on-device AI translation with one tap.

## Key Features

### 1. Real-Time Speech & Internal System Audio Capture
- **Dual Audio Sources:** Transcribe live conversations around you via Voice-Isolated microphone capture, or capture internal audio directly from videos, courses, livestreams, podcasts, and online meetings using the **`Glose Audio` ReplayKit Broadcast Extension**.
- **Voice-to-Text Everywhere:** Dedicated voice input is available inside Live Captions, the standalone Text Translator, and the AI Assistant composer.
- **11 Full Interface Languages:** Localized across English, Simplified Chinese, Traditional Chinese, French, Arabic (full RTL mirroring), Japanese, Korean, German, Spanish, Italian, and Portuguese.

### 2. Cinema Subtitle Mode & iPad Multitasking
- **Physical External Subtitle Board:** Turn an iPhone sideways beneath a laptop monitor or stand an iPad on a coffee table in front of a TV to act as a clean physical subtitle board with switchable high-contrast dark/light themes, adjustable font sizes, optional original-text hiding, and orientation lock or gyroscope auto-rotation.
- **iPad 3/4 + 1/4 Split View:** Keep a video player or video call on 3/4 of your iPad screen while Glose streams synchronized bilingual subtitles in the remaining 1/4 strip.
- **Adaptive 3-Pane iPad Workspace:** Full-size iPad displays use a compact sidebar alongside a bounded, draggable side-by-side Live Transcript + AI Assistant view that automatically adapts when resized in Stage Manager or Split View.

### 3. Offline Meeting AI & Standalone Local LLM Assistant
- **Context-Aware Offline Meeting AI:** Ask follow-up questions, summarize key decisions, extract action items, clarify concepts, or draft replies using your live meeting transcript completely offline with **Alibaba Qwen** or **Hy-MT**.
- **Standalone Local LLM & Multimodal Vision:** Outside live sessions, the AI tab becomes a clean standalone chat workspace supporting local offline **Qwen** models with camera/photo attachment support (when a vision-capable model is selected).
- **Optional BYOK Cloud & LAN Models:** Prefer your own endpoint? Bring your own API key (stored strictly in Apple Keychain) for **OpenAI**, **Anthropic**, **Gemini**, **DeepSeek**, **Groq**, **OpenRouter**, local **Ollama**, or any OpenAI-compatible server—complete with model verification, custom reasoning presets, and temperature/JSON options.

### Speakers & Glossary (this fork)
- **Who said what:** On-device speaker detection for up to 12 people, with a configurable expected count (7 by default), colored bilingual rows, optional voice registration, renaming, merging and tap-to-correct. Uncertain lines show Unknown.
- **Fixed terminology:** Import a JSON glossary so names, places and game terms are translated the same way every time with DeepSeek or another online model. Only the entries found in a sentence are sent.
- **Glossary format:** `[{"zh": "雾灯镇", "en": "Fogmere", "aliases": ["误灯镇"], "type": "place"}]`. Import it under Settings → Glossary. Add common mishearings as aliases.
- **Install on your iPhone:** `Scripts/install_iphone.sh [glossary.json]` signs with your own Apple ID and can build a glossary in.
- **Limits:** Similar voices can be mixed up, and overlapping speech may stay Unknown. Live DeepSeek requests, Chinese live sessions and physical iPhones have not been tested yet.
- **Changes:** Modified from [Zonghang-FU/Glose](https://github.com/Zonghang-FU/Glose) in December 2026, under the same GPL-3.0 license.

### 4. Smart Recording Library & Re-Processing
- **Synced Transcript Playback:** Transcripts and translations scroll with the audio like lyrics; tap any segment to jump there, long-press to copy or multi-select.
- **Import & Share Sheet Support:** Open or share audio/video files (`MP3`, `M4A`, `WAV`, `MP4`, Voice Memos) from anywhere in iOS directly into Glose for private on-device transcription.
- **Organize & Re-Run Anytime:** Grouped by date with search, starring, inline title renaming, batch delete, clean audio/transcript/subtitle export, and one-tap **model switching** to re-transcribe or re-translate archived sessions.

---

## Under the Hood: Speech & Local LLM Optimizations

Running streaming ASR and multi-billion-parameter LLMs simultaneously on iOS without stuttering or hitting Jetsam termination requires dedicated mobile engineering:

### Speech Pipeline & Clause-Aware Stitching
- **Hybrid ANE + Native ASR:** Runs **NVIDIA Nemotron** on the Apple Neural Engine via [FluidAudio](https://github.com/FluidInference/FluidAudio) alongside streaming **Apple Speech** fallback. Selecting Nemotron triggers smart background preloading with live progress feedback (`Ready` / loading timer + instant 1-tap switch to Apple Speech if you don't want to wait).
- **Voice Processing & Silence Finalization:** Microphone capture supports iOS Voice Processing (`AVAudioSession.Mode.voiceChat`) to suppress room echo, plus configurable silence-timeout finalization so paused utterances commit cleanly instead of stalling mid-thought.
- **Clause Stitching (`NLTokenizer` + Heuristics):** Streaming ASR often breaks sentences prematurely or runs on without punctuation. Glose combines Apple's `NaturalLanguage.NLTokenizer(unit: .sentence)` with English/French abbreviation guards, short-fragment merging (`< 20` characters), and a configurable long-unpunctuated clause threshold (splitting gently at commas/semicolons instead of chopping mid-word).
- **Zero-Jump Monotonic Subtitles:** Committed translations lock permanently in place so completed lines never re-translate or flicker. Pending untranslated speech is subtly previewed (and compactly condensed to the latest words when Original Text is visible) while monotonic height locking prevents subtitle lines from jumping backward.

### On-Device LLM & iOS Memory Engineering
- **In-Process Metal GPU Inference (`llama.cpp`):** Runs **Tencent Hy-MT3 1.8B** (102-language specialized translation) and **Alibaba Qwen3.5-2B / 0.8B** (translation, Q&A, and multimodal vision) in-process on Apple Metal GPU via `LlamaBridge`.
- **Two Latency Modes for AI Translation:** Choose between real-time updates or **Translate Committed Sentences Only** (waiting until clause boundaries stabilize to eliminate GPU thrashing and cut battery/thermal load).
- **Active iOS Memory Guard:** Monitors app memory footprint pressure in real time, unloads local LLM weights automatically when entering background (handing live background translation cleanly to Apple Translate so iOS won't terminate long-running sessions), and locks the AI Assistant to the active local translation model during live recording so two multi-GB LLMs never compete for RAM.
- **Resumable Hugging Face / HF-Mirror Downloads:** Supports HTTP `Range` resume, pause/clean removal of partial files, and full **SHA-256** verification for GGUF weights and multimodal projectors (`mmproj`), with optional automatic region-aware mirror selection.

---

## Screenshots (Native iOS & iPadOS)

### Cinema Subtitle Mode & Real-Time Bilingual Workspace
Rest your iPhone horizontally in front of any screen for crisp high-contrast subtitles, or run Glose side-by-side on iPad for meetings and lectures.

<p align="center">
  <img src="docs/screenshots/en/iphone_cinema.png" width="760" alt="iPhone Cinema Subtitle Mode" />
</p>

<table>
  <tr>
    <th width="25%">Offline Meeting & Qwen Summary</th>
    <th width="25%">Standalone AI & Vision</th>
    <th width="25%">Apple + On-Device Models</th>
    <th width="25%">Starred Library & Re-Translate</th>
  </tr>
  <tr>
    <td><img src="docs/screenshots/en/iphone_meeting.png" width="100%" alt="Offline Meeting AI on iPhone" /></td>
    <td><img src="docs/screenshots/en/iphone_vision.png" width="100%" alt="Vision Q&A on iPhone" /></td>
    <td><img src="docs/screenshots/en/iphone_models.png" width="100%" alt="Local Models on iPhone" /></td>
    <td><img src="docs/screenshots/en/iphone_archive.png" width="100%" alt="Record Detail on iPhone" /></td>
  </tr>
</table>

### Built for iPad Multitasking & Large Displays
Adaptive 3-pane workspace on iPad with bounded draggable splits, bilingual streams, offline AI summaries, and organized archive management.

<table>
  <tr>
    <th width="50%">iPad Side-by-Side Meeting & Offline AI</th>
    <th width="50%">iPad Library, Import & Starred Records</th>
  </tr>
  <tr>
    <td><img src="docs/screenshots/en/ipad_meeting.png" width="100%" alt="iPad Side-by-Side Meeting AI" /></td>
    <td><img src="docs/screenshots/en/ipad_archive.png" width="100%" alt="iPad Library & Import" /></td>
  </tr>
</table>

---

## Sister Project: Meeting Me (macOS)

Glose and [**Meeting Me**](https://github.com/Zonghang-FU/Meeting-Me) share the same clause-aware streaming transcription & low-latency translation architecture, tailored specifically for mobile vs desktop workflows:

| Feature | Glose (iOS / iPadOS) | Meeting Me (macOS) |
| --- | --- | --- |
| Target Devices | iPhone (8 GB+ RAM recommended for local LLMs) & iPad | Apple Silicon Mac |
| Speech Recognition | Apple Speech · **NVIDIA Nemotron** | Apple Speech · **NVIDIA Nemotron** · Qwen ASR |
| Local & Cloud Translation | Apple Translate · **Tencent Hy-MT** · **Alibaba Qwen** · BYOK APIs | Apple Translate · **Hy-MT** · Ollama / llama-server · Cloud APIs |
| Signature Experience | **Cinema Mode**, **iPad Split View**, **Qwen Vision** | **Stealth Window**, **Local RAG Knowledge Base**, Floating Caption Bar |
| License | GPL-3.0 License | Open Source on GitHub |

---

## Architecture & Tech Stack

```
Translate_Me/
├── Packages/TranslateCore/        # Shared Swift package: clause stitcher, memory guard,
│                                  # resumable downloader, Apple Speech/Translation & LlamaBridge
├── TranslateMeApp/                # SwiftUI iOS / iPadOS app (Live, Cinema, AI Assistant, Library, Settings)
├── TranslateMeBroadcast/          # ReplayKit Upload Extension ("Glose Audio") for system audio capture
├── Scripts/                       # Poster & creative generators, screenshot capture, l10n tooling,
│                                  # asc/ App Store Connect metadata & asset sync (API key via env vars)
└── docs/                          # Multi-language READMEs & native iOS/iPadOS screenshots
```

- **Local Inference Engines:** Apple Neural Engine via [FluidAudio](https://github.com/FluidInference/FluidAudio) (`NVIDIA Nemotron`) + Metal GPU in-process GGUF & multimodal vision via [llama.cpp](https://github.com/ggml-org/llama.cpp) (`Tencent Hy-MT` & `Alibaba Qwen`).
- **System Frameworks:** Apple `Speech`, `Translation`, `NaturalLanguage`, `AVFoundation`, and `ReplayKit`.
- **Supported Interface Languages (83):** every major European, Middle Eastern, South Asian and East/Southeast Asian language, including full RTL for Arabic, Hebrew, Persian, Urdu and Uyghur. All of them are declared to iOS, so each one can also be picked per app under **Settings → Glose → Language**.

---

## Building from Source

1. Clone the repository:
   ```bash
   git clone https://github.com/Zonghang-FU/Glose.git
   cd Glose
   ```
2. Open `TranslateMe.xcodeproj` in **Xcode 16+** (iOS 18+ / iPadOS 18+ SDK).
3. Select your Apple Development Team under **Signing & Capabilities** for `TranslateMe` and `TranslateMeBroadcast`.
4. Run unit tests:
   ```bash
   swift test --package-path Packages/TranslateCore
   ```
5. Build and run on a physical iPhone or iPad (**8 GB+ RAM recommended** for optional downloadable local LLMs; Apple native Speech & Translation work smoothly on all supported devices).

> **Zero Bundled Weights:** No model weights or personal credentials are stored in the repository or app binary. Users optionally download weights on demand inside **Settings → Local Models** from Hugging Face (or HF-Mirror).

---

## Acknowledgments

**Zonghang FU · Made with love in Paris ❤️**

- Dedicated to the open-source spirit—heartfelt thanks to **NVIDIA**, **Hugging Face**, the **Alibaba Qwen** team, the **Tencent Hunyuan** open-source team, **[llama.cpp](https://github.com/ggml-org/llama.cpp)**, and **[FluidAudio](https://github.com/FluidInference/FluidAudio)** for making on-device intelligence possible.
- **Special thanks to Xirui ZHANG:** thank you for not unplugging the power while I stayed up late fixing bugs.
- **Thanks to Ziyu WANG** for sponsoring life-saving tokens, and to **Li FU** for contributing localization requirements.
- ***Stand with Jensen.***

---

## Privacy, Support & License

- **Privacy Policy:** [PRIVACY.md](PRIVACY.md) — Zero developer servers, zero analytics, API keys stored strictly in Apple Keychain.
- **Support & Feedback:** [SUPPORT.md](SUPPORT.md) · [GitHub Issues](https://github.com/Zonghang-FU/Glose/issues) · Email: `infra-13paper@icloud.com`
- **License:** Released under the [**GPL-3.0 License**](LICENSE). Third-party open-source components and downloadable model weights retain their respective licenses (Apache 2.0, MIT, NVIDIA Open Model License).
