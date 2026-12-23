# Privacy Policy — Glose: Transcribe & Translate

**Effective Date:** December 10, 2026  
**Developer:** Zonghang Fu  
**Contact:** infra-13paper@icloud.com  
**Source Code:** https://github.com/Zonghang-FU/Glose

## Overview

**Glose: Transcribe & Translate** ("Glose") is an open-source, privacy-first, on-device speech transcription, bilingual subtitle, and local AI assistant app for iPhone, iPad, and Apple Silicon Mac. **We do not collect, store, track, sell, or share any personal data, audio recordings, transcripts, images, or translations.**

Glose requires **no user account**, operates **no developer backend servers**, embeds **no analytics or advertising SDKs**, and functions completely **offline**.

## On-Device Processing & Storage

- **Microphone & System Audio (`Glose Audio`):** Audio captured from your microphone or via system audio broadcast is processed exclusively in memory on your device. Video frames during system audio capture are ignored and never stored or transmitted.
- **Apple Speech & Apple Translation:** When using Apple's built-in frameworks, speech recognition and translation occur via Apple's system services and downloaded offline language packs.
- **Optional On-Device AI Models:** You may optionally download open-source ML models from Hugging Face (or HF-Mirror if selected):
  - **NVIDIA Nemotron** for multilingual speech recognition
  - **Tencent Hy-MT** for multilingual offline translation
  - **Alibaba Qwen** for offline translation, Q&A, and multimodal image/OCR understanding
  Model weights run strictly locally on your device. Glose never sends your audio, transcripts, or photos to Hugging Face.
- **Speaker Detection (optional):** Voices are compared on your device. Voice embeddings are kept in memory only, are never saved or transmitted, and are deleted when a session ends (or when the app closes, if you choose to keep them for the next session). Names and colors you assign are saved with the transcript.
- **Local Storage Privacy:** All recordings, transcripts, translations, preferences, and optional API keys are stored privately on your device. API keys are secured in Apple Keychain.

## Camera & Photo Library (Multimodal Vision)

- Camera and Photo Library permissions are used **only** when you capture or select an image in AI Assistant to run Vision OCR, translation, or visual Q&A.
- When a local **Qwen** Vision model is selected, the image is processed 100% locally on your device and is never uploaded anywhere.

## Optional User-Configured AI Providers (BYOK / LAN)

If you explicitly enter your own API key or local network server address (OpenAI, Anthropic, Google Gemini, DeepSeek, Groq, OpenRouter, Ollama, or a custom OpenAI-compatible server):

- Your credentials remain stored locally in Apple Keychain on your device.
- Text or images are transmitted **only** when you actively trigger Online AI Translation or submit a prompt in AI Assistant, directly from your device to the provider you chose.
- With speaker detection or a glossary on, Online AI Translation also sends the last few sentences as context, neutral speaker tags such as "S1", and the glossary entries found in the sentence. It never sends the whole glossary, speaker names or voice data.
- Requests to external providers are governed by that provider's own privacy policy.
- **Local Network Access:** Used solely to reach self-hosted servers (such as Ollama on your LAN) when configured by you.

## Tracking & Required Declarations

- `NSPrivacyTracking = false` — No cross-app or cross-site tracking.
- `NSPrivacyCollectedDataTypes = []` — Zero developer data collection.
- `ITSAppUsesNonExemptEncryption = NO`.

## Contact

For privacy questions or security reports, contact **Zonghang Fu** at **infra-13paper@icloud.com** or open an issue at https://github.com/Zonghang-FU/Glose/issues.
