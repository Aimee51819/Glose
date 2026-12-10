# Support — Glose: Transcribe & Translate

Thank you for using **Glose: Transcribe & Translate** — open-source on-device speech transcription, bilingual live subtitles, Cinema Subtitle Mode, and offline AI assistant for iPhone & iPad.

- **GitHub Repository & Issues:** https://github.com/Zonghang-FU/Glose
- **macOS Sister Project (Meeting Me):** https://github.com/Zonghang-FU/Meeting-Me
- **Developer Contact:** infra-13paper@icloud.com

---

## Quick Start & Core Workflows

### 1. Zero-Setup Live Subtitles (Works Offline)
- Out of the box, Glose uses **Apple Speech** and **Apple Translate** — no account, no API key, and no download required.
- Tap the microphone button on the **Live** tab to start. If Apple Translate requests an offline language pack, tap **Download Pack** directly inside the translation pane (Apple's server may take 1–2 minutes).

### 2. Physical Subtitle Board — Cinema Subtitle Mode
- While live transcription is active, tap **Cinema** next to the translator selector pill.
- **iPhone Desk Setup:** Rotate your iPhone sideways and stand it beneath your Mac or PC monitor for a physical external bilingual subtitle bar.
- **iPad Coffee Table & Split View:** Rest your iPad horizontally in front of a TV, or drag Glose into **iPadOS Split View** (e.g., 3/4 Video Player + 1/4 Glose Cinema Mode) with **System Audio (`Glose Audio`)** enabled.
- Switch Light/Dark contrast, scale `A- / A+` font size, or toggle showing the original transcript in one tap.

### 3. System Audio Capture (`Glose Audio`)
1. Tap **System Audio** in the Live top bar.
2. When prompted, pick **Glose Audio** and tap **Start Broadcast** to capture audio from videos, podcasts, or meetings.
3. Video frames are discarded immediately; stopping Glose automatically stops system broadcast.

### 4. On-Device AI Models & Vision Photo OCR
- Open **Settings → Local Models** to optionally download **NVIDIA Nemotron**, **Hy-MT**, or **Qwen** models for offline multilingual transcription, translation, and AI assistance.
- Select a Vision-capable **Qwen** model and tap the camera or photo icon in **AI Assistant** to recognize and translate menus, slides, or documents offline.
- Devices with **8 GB+ RAM** (e.g., iPhone 15 Pro / 16 series, M-series iPads) are recommended for larger local AI models; lightweight Qwen or Apple Translate run smoothly on smaller-memory devices.

### 5. Offline Meeting Assistant & Local AI Chat
- During any live session, switch to **AI Assistant** to summarize discussions or ask follow-up questions completely offline.
- Outside live sessions, **AI Assistant** works as a full standalone offline AI chat box with photo OCR support.
- Optionally add custom keys (OpenAI, Anthropic, Gemini, DeepSeek, Groq, OpenRouter, Ollama) in **Settings → AI Q&A Model**.

### 6. Library, Favorites & Exports
- Import audio/video files directly or via iOS **Share Sheet**.
- Star important sessions, rename inline, re-transcribe or translate later with any engine, and export audio or subtitle files.

---

## Bug Reports & Feedback

Please report bugs or feature ideas via **GitHub Issues** at https://github.com/Zonghang-FU/Glose/issues or email **infra-13paper@icloud.com** with your device model, iOS/iPadOS version, and active engines.
