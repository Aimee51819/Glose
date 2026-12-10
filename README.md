<div align="center">

<img src="docs/screenshots/app_icon.png" width="116" height="116" alt="Glose App Icon" />

# Glose: Transcribe & Translate

### On-Device Live Bilingual Subtitles, Cinema Mode & Offline AI Assistant for iPhone and iPad

<p>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-057D66.svg?style=flat-square" alt="MIT License" /></a>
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

**Glose** turns your iPhone and iPad into a real-time local speech transcriber, dual-language subtitle board, and completely offline AI workspace—no sign-ups, no subscriptions, no trackers, and no cloud uploads required.

Whether you are watching foreign films, listening to international lectures through system audio, summarizing confidential meetings offline, or snapping a menu with your camera for instant local OCR translation, **Glose** keeps every word and pixel right inside your own device.

> **Looking for macOS?** Check out our desktop sister project [**Meeting Me**](https://github.com/Zonghang-FU/Meeting-Me) for native macOS live translation, local knowledge bases (RAG), and meeting assistance.

---

## Why Glose?

- **Real-Time Speech & System Audio Capture** — Transcribe live microphone speech or internal playback audio (`Glose Audio` broadcast extension) from videos, livestreams, podcasts, and calls.
- **Physical External Subtitle Display (Cinema Mode)** — Rotate your iPhone sideways beneath a laptop monitor, stand an iPad on your coffee table in front of a TV, or snap Glose into **iPadOS Split View** (3/4 video + 1/4 Cinema subtitles) with adjustable typography and black/white contrast.
- **Dynamic Island Live Translation** — Keep reading live translated captions directly in the **Dynamic Island** and on the Lock Screen while watching videos or switching between apps.
- **Offline Meeting AI & Standalone Local AI with Vision** — Summarize ongoing meetings completely offline. Outside live sessions, unlock the full chat box for offline conversations and **camera/photo OCR translation** via **Qwen** Vision.
- **Apple Native + Open-Source On-Device AI** — Works immediately with **Apple Speech** and **Apple Translate**, or download on-demand **NVIDIA Nemotron**, **Tencent Hy-MT**, and **Alibaba Qwen** models to run right on Apple Silicon.
- **100% Privacy & Zero Accounts** — Everything stays locally on your device. No analytics SDKs, no developer backend servers. Only optionally connect your own API key (OpenAI, Anthropic, Gemini, DeepSeek, Groq, OpenRouter, Ollama, or custom server) stored securely in Apple Keychain.

---

## Screenshots (Native iOS & iPadOS)

### Cinema Subtitle Mode & Real-Time Bilingual Workspace
Rest your iPhone horizontally in front of any screen for giant high-contrast subtitles, or run Glose side-by-side on iPad for meetings and classes.

<p align="center">
  <img src="docs/screenshots/en/iphone_cinema.png" width="760" alt="iPhone Cinema Subtitle Mode" />
</p>

<table>
  <tr>
    <th width="25%">Offline Meeting & Qwen Summary</th>
    <th width="25%">Standalone AI & Vision OCR</th>
    <th width="25%">Apple + On-Device Models</th>
    <th width="25%">Starred Library & Re-Translate</th>
  </tr>
  <tr>
    <td><img src="docs/screenshots/en/iphone_meeting.png" width="100%" alt="Offline Meeting AI on iPhone" /></td>
    <td><img src="docs/screenshots/en/iphone_vision.png" width="100%" alt="Vision OCR Translation on iPhone" /></td>
    <td><img src="docs/screenshots/en/iphone_models.png" width="100%" alt="Local Models on iPhone" /></td>
    <td><img src="docs/screenshots/en/iphone_archive.png" width="100%" alt="Record Detail on iPhone" /></td>
  </tr>
</table>

### Built for iPad Multitasking & Large Displays
Genuine 3-pane adaptive layout on iPad with resizable live transcription, bilingual translation, offline AI summary, and smart archive management.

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

Glose and [**Meeting Me**](https://github.com/Zonghang-FU/Meeting-Me) share the same clause-aware streaming transcription & low-latency translation engine, tailored cleanly for each platform:

| Feature | Glose (iOS / iPadOS) | Meeting Me (macOS) |
| --- | --- | --- |
| Target Devices | iPhone (15 Pro Max+ recommended for local LLMs) & iPad | Apple Silicon Mac |
| Speech Recognition | Apple Speech · **NVIDIA Nemotron** | Apple Speech · **NVIDIA Nemotron** · Qwen ASR |
| Local & Cloud Translation | Apple Translate · **Tencent Hy-MT** · **Alibaba Qwen** · BYOK APIs | Apple Translate · **Hy-MT** · Ollama / llama-server · Cloud APIs |
| Signature Experience | **Cinema Mode**, **iPad Split View**, **Dynamic Island**, **Vision Photo OCR** | **Stealth Window**, **Local RAG Knowledge Base**, Floating Caption Bar |
| License | MIT License | Open Source on GitHub |

---

## Architecture & Tech Stack

```
Translate_Me/
├── Packages/TranslateCore/        # Shared Swift package: clause stitcher, memory guard,
│                                  # download manager, Apple Speech/Translation & llama.cpp bridge
├── TranslateMeApp/                # SwiftUI iOS / iPadOS app (Live, Cinema, AI Assistant, Library, Settings)
├── TranslateMeBroadcast/          # ReplayKit Upload Extension ("Glose Audio") for system audio capture
├── TranslateMeLiveActivity/       # ActivityKit & WidgetKit extension for Dynamic Island & Lock Screen
├── Scripts/                       # App Store poster composer & multi-language copy generator
└── docs/                          # Multi-language READMEs & native iOS/iPadOS screenshots
```

- **Local Inference Engines:** Apple Neural Engine via [FluidAudio](https://github.com/FluidInference/FluidAudio) (`NVIDIA Nemotron`) + Metal GPU in-process GGUF & multimodal vision via [llama.cpp](https://github.com/ggml-org/llama.cpp) (`Tencent Hy-MT` & `Alibaba Qwen`).
- **System Frameworks:** Apple `Speech`, `Translation`, `NaturalLanguage`, `AVFoundation`, `ReplayKit`, `ActivityKit`, and `WidgetKit`.
- **Supported Interface Languages (11):** English, Simplified Chinese, Traditional Chinese, French, Arabic (full RTL), Japanese, Korean, German, Spanish, Italian, and Portuguese.

---

## Building from Source

1. Clone the repository:
   ```bash
   git clone https://github.com/Zonghang-FU/Glose.git
   cd Glose
   ```
2. Open `TranslateMe.xcodeproj` in **Xcode 16+** (iOS 18+ / iPadOS 18+ SDK).
3. Select your Apple Development Team under **Signing & Capabilities** for `TranslateMe`, `TranslateMeBroadcast`, and `TranslateMeLiveActivity`.
4. Run unit tests:
   ```bash
   swift test --package-path Packages/TranslateCore
   ```
5. Build and run on a physical iPhone or iPad (recommended **8 GB+ RAM** when running optional downloadable local AI models; Apple native Speech & Translation work smoothly on all supported devices).

> **Note:** Zero ML model weights are bundled inside the repository or app binary. Users optionally download weights on demand inside **Settings → Local Models** from Hugging Face (or HF-Mirror).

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
- **License:** Released under the [**MIT License**](LICENSE). Third-party open-source components and downloadable model weights retain their respective licenses (Apache 2.0, MIT, NVIDIA Open Model License).
