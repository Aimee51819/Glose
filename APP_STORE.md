# App Store Connect Submission Checklist — Glose: Transcribe & Translate

Ready-to-use metadata, localized App Store copy (11 languages), privacy audit, and review notes for **Glose: Transcribe & Translate** (`com.zonghangfu.translateme`, Contact `infra-13paper@icloud.com`).

---

## 1. App Information

- **App Name (≤ 30 chars):** `Glose: Transcribe & Translate` *(29 chars)*
- **Subtitle (≤ 30 chars):** `Local AI Live Translator` *(24 chars)*
- **Home Screen Display Name (`CFBundleDisplayName`):** `Glose`
- **Primary Language:** `English (U.S.)`
- **Bundle ID:** `com.zonghangfu.translateme`
- **Extensions:**
  - Broadcast Upload (`Glose Audio`): `com.zonghangfu.translateme.broadcast`
  - App Group: `group.com.zonghangfu.translateme.shared`
- **SKU:** `com.zonghangfu.translateme.ios`
- **Version / Build:** `2.0` (`MARKETING_VERSION = 2.0`, `CURRENT_PROJECT_VERSION = 3`)
- **Primary Category:** `Utilities` *(or `Productivity`)*
- **Secondary Category:** `Productivity` *(or `Reference`)*
- **Pricing:** `Free ($0.00)` — 100% free, zero subscriptions, zero in-app purchases
- **Availability:** All countries/regions **except China mainland** *(Pricing and Availability → Availability → Edit → uncheck China mainland)*
- **Mac (Apple Silicon) Availability:** Enable **"Make this app available on Mac with Apple silicon"** (`SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD = YES`)

---

## 2. Core Selling Points

1. **On-Device Live Transcription & Bilingual Subtitles (Mic & System Audio)**
   Real-time subtitles for videos, lectures, podcasts, and meetings. Works out of the box with Apple native speech & translation, or run tuned on-device **NVIDIA Nemotron**, **Hy-MT**, and **Qwen** models privately on your device.
2. **Cinema Subtitle Mode — A Physical External Subtitle Board**
   Rest your iPhone horizontally in front of a laptop/monitor, set your iPad on a coffee table in front of a TV, or snap Glose into iPad Split View (3/4 video + 1/4 Cinema Mode) for giant, high-contrast bilingual subtitles anywhere.
3. **Offline Meeting AI Assistant & Full Local AI with Vision**
   Transcribe and summarize meetings completely offline—zero internet required. When not recording, unlock the full power of local AI models for private offline chat and **camera/photo OCR translation** (menus, slides, notes) via **Qwen** Vision, or connect your own API key if desired.
4. **Absolute Privacy & Smart Archive**
   Zero accounts, zero ads, zero tracking, and zero network requests unless you download models or add your own API key. Organize starred recordings, re-transcribe or translate later with any model, and export audio or subtitles. Free & open source ([github.com/Zonghang-FU/Glose](https://github.com/Zonghang-FU/Glose)), mobile sister project to macOS [Meeting Me](https://github.com/Zonghang-FU/Meeting-Me).

---

## 3. Localized Store Listing Copy (All 11 Supported Languages)

> All 11 locales below have full, equivalent Descriptions and strictly respect App Store Connect limits: **Name ≤ 30 chars**, **Subtitle ≤ 30 chars**, **Promotional Text ≤ 170 chars**, **Keywords ≤ 100 chars**. Additional regional App Store Connect locales (`fr-CA` reusing `fr-FR`, `pt-PT` reusing `pt-BR`, and `es-MX` reusing `es-ES` — 14 ASC locales total) inherit the exact same localized copy and poster assets.

### 3.1 English (U.S.) — `en-US` *(UI Screenshots: `en`)*
- **App Name:** `Glose: Transcribe & Translate`
- **Subtitle:** `Local AI Live Translator`
- **Promotional Text:**
  ```
  Now with Apple Intelligence, Cohere Transcribe 2.0 and Hybrid Mode: on-device live transcription, bilingual subtitles, Cinema Mode and a private offline AI assistant.
  ```
- **Keywords:**
  ```
  live subtitles,transcribe,offline translator,local llm,apple intelligence,cohere,qwen,nvidia
  ```
- **Description:**
  ```
  Glose turns your iPhone and iPad into a fast, completely private, on-device live transcription, bilingual subtitle, and offline AI assistant.

  No account required. No subscriptions. No ads or tracking. Except when you choose to download optional open-source models or configure your own API key, Glose makes zero network connections—everything stays strictly on your device and works completely offline.

  APPLE INTELLIGENCE & COHERE TRANSCRIPTION
  • Apple Intelligence: On supported devices with Apple Intelligence turned on, use it for AI translation, meeting Q&A, and summaries—no model download needed.
  • Cohere Transcribe 2.0: New Cohere Transcribe 2.0 and Transcribe 2.0 Nano speech models stay accurate in noisy rooms, with accents, and through long sentences, with an optional clean transcript that drops filler words and repetitions.
  • Hybrid Mode: Apple Speech writes the live text while every finished sentence is re-recognized by Cohere and replaced—far lower system load, the same final transcript.

  LIVE TRANSCRIPTION & BILINGUAL SUBTITLES
  • Microphone & System Audio: Capture live conversations around you or listen directly to videos, courses, podcasts, and meetings playing on your device.
  • Apple Native + Tuned Local AI: Start immediately with built-in Apple speech and Apple translation, or download tuned on-device models—Cohere Transcribe, NVIDIA Nemotron, Hy-MT, and Qwen—for higher multilingual accuracy right on Apple Silicon.

  CINEMA SUBTITLE MODE — YOUR EXTERNAL SUBTITLE BOARD
  • Physical Subtitle Display: Turn your iPhone sideways in front of your laptop or place your iPad on the table in front of your TV to turn any screen into a crisp light or dark bilingual cinema display.
  • iPad Split View Ready: Watch videos or join talks in 3/4 of your iPad screen while Glose streams real-time bilingual subtitles in the remaining 1/4.
  • Watch & Translate with Picture in Picture: Keep your video playing in another player's Picture-in-Picture window on top while Glose transcribes and translates it live underneath.

  OFFLINE MEETING AI & FULL LOCAL AI WITH VISION
  • Offline Meeting Assistant: Summarize discussions, extract key takeaways, and ask follow-up questions about your live transcript completely offline.
  • Unlock Full Local AI Potential: Even outside meetings, chat freely with local AI models offline—and snap or pick a photo for instant Vision OCR translation of menus, slides, or documents with Qwen.
  • Optional Custom Providers: Prefer cloud or self-hosted servers? Bring your own API key for OpenAI, Anthropic, Gemini, DeepSeek, Groq, OpenRouter, or local Ollama.

  SMART ARCHIVE & ABSOLUTE PRIVACY
  • Smart Recording Library: Import or share audio and video files, star key moments, switch models anytime to re-transcribe or translate, and export clean notes, subtitles, or audio.
  • Privacy First & Open Source: Completely free and open source, built from the ground up so your voice and ideas never leave your hands.
  ```
- **What's New (v2.1):**
  ```
  • Apple Intelligence support: AI translation, Q&A and summaries with no model download (on supported devices)
  • New Cohere Transcribe 2.0 and Nano speech models, with an optional clean transcript
  • New Hybrid Mode: Apple Speech writes live text, Cohere re-recognizes each sentence — far lower system load
  • Smarter live sentence breaks (long sentences stay whole) and more reliable audio file transcription
  • Auto language detection picks the downloaded model with the lightest system load
  • Temperature monitor and performance records; memory checks before downloading and loading models
  • Dynamic Island captions are gone (iOS throttles background updates); keep a video in Picture in Picture and transcribe underneath instead
  ```

### 3.2 Simplified Chinese — `zh-Hans` *(UI Screenshots: `zh-Hans`)*
- **App Name:** `Glose: 实时转录与 AI 翻译`
- **Subtitle:** `离线本地大模型双语字幕`
- **Promotional Text:**
  ```
  接入 Apple 智能，新增 Cohere 高精度转录模型与混合模式。端侧实时转录、双语字幕与离线 AI 助手，随时总结会议、深度问答，零账号零联网绝对隐私。
  ```
- **Keywords:**
  ```
  实时字幕,语音转录,离线翻译,Apple智能,cohere,本地大模型,qwen,nvidia,会议纪要,电影字幕,同声传译,系统录音
  ```
- **Description:**
  ```
  Glose 将你的 iPhone 与 iPad 化身为快速、彻底私密、完全在设备端运行的实时语音转录、双语字幕与离线 AI 助手。

  无需账号、没有订阅、没有任何广告与追踪。除了用户主动下载开源模型或配置自己的 API Key 之外，Glose 不产生任何联网请求，所有声音与数据均在本机离线处理，真正做到绝对隐私。

  Apple 智能与 Cohere 高精度转录
  • 接入 Apple 智能：在支持的设备上开启 Apple 智能后，可直接用于 AI 翻译、会议问答与总结，无需下载任何模型。
  • Cohere Transcribe 2.0：新增 Cohere Transcribe 2.0 与 Transcribe 2.0 Nano 高精度语音识别模型，嘈杂环境、口音与长句也能准确识别；支持清洁转录，自动去掉语气词与重复。
  • 混合模式：Apple 语音负责实时出字，每句说完后由 Cohere 模型重新识别并替换，在保持实时准确的同时大幅降低系统压力，最终结果与单独使用 Cohere 模型相同。

  实时语音转录与双语字幕
  • 麦克风与系统声音内录：既可拾取现场人声，也可直接采集设备内播放的视频、课程、播客与会议音频，提供流畅低延迟的双语字幕。
  • Apple 原生 ＋ 特调本地大模型：开箱即用苹果原生语音与翻译；也可按需搭载专为端侧优化的 Cohere Transcribe、NVIDIA Nemotron、Hy-MT 与 Qwen 模型，离线获得更高准确率。

  电影字幕模式——你的物理外挂字幕板
  • 桌前与客厅外挂字幕：把 iPhone 横置在电脑屏幕前，或将 iPad 放在客厅茶几电视前，即可化身黑白高对比、全屏防误触的双语外挂字幕板，配合视频与会议一目了然。
  • iPad 分屏协同：支持 iPad 分屏模式，左侧 3/4 畅快播放视频，右侧 1/4 独立运行电影字幕模式，看片学习两不误。
  • 画中画边看边译：视频在其他播放器的画中画窗口里继续播放，Glose 在下方实时转录并翻译。

  离线会议 AI 与多模态视觉本地大模型
  • 离线会议 AI 助手：转录开始后即可在不联网的环境下实时梳理重点、提炼行动项并多轮追问会议内容。
  • 充分释放大模型潜能：未开始转录时即可作为纯净的本地离线 AI 对话工具；支持相机拍照或相册选图，借助 Qwen 视觉模型离线完成菜单、课件、文档的 OCR 识别与翻译。
  • 可选自有密钥扩展：也支持填入个人 API Key 接入 OpenAI、Anthropic、Gemini、DeepSeek、Groq、OpenRouter 或局域网 Ollama。

  档案整理与彻底隐私
  • 智能档案管理：支持导入或共享音视频文件、星标重要记录、随时更换模型重新转录与重新翻译，并导出文字、字幕或音频。
  • 开源免费、纯净克制：不收集任何数据，一切思考与记录只属于你自己。
  ```
- **What's New (v2.1):**
  ```
  • 支持 Apple 智能：在支持的设备上直接用于 AI 翻译、问答与总结，无需下载模型
  • 新增 Cohere Transcribe 2.0 与 Nano 高精度语音识别模型，支持清洁转录
  • 新增混合模式：Apple 语音实时出字，每句由 Cohere 模型重新识别替换，大幅降低系统压力
  • 实时转录断句更准确，长句不再被切开；音频文件转录更稳定
  • 自动识别语言会选择系统压力最小的已下载模型
  • 新增温度监控与性能记录；下载和加载模型前会检查设备内存
  • 移除灵动岛字幕（系统会限制后台更新导致卡住）；可让视频以画中画播放，在下方边看边转录翻译
  ```

### 3.3 Traditional Chinese — `zh-Hant` *(UI Screenshots: `en`)*
- **App Name:** `Glose: 即時轉錄與 AI 翻譯`
- **Subtitle:** `離線本地大模型雙語字幕`
- **Promotional Text:**
  ```
  Apple 智慧、Cohere Transcribe 2.0 與混合模式全新登場：裝置端即時轉錄、雙語字幕、電影字幕模式與離線 AI 助手，隨時總結會議、深度問答，零帳號零聯網，絕對隱私。
  ```
- **Keywords:**
  ```
  語音辨識,會議記錄,電影字幕,同步口譯,系統錄音,本機LLM,on prem,qwen,nvidia,cohere,apple 智慧,混合模式
  ```
- **Description:**
  ```
  Glose 將您的 iPhone 與 iPad 打造為高速、完全離線且極致守護隱私的即時語音轉錄、雙語字幕與 AI 助手。

  無須帳號、沒有訂閱、絕無廣告與追蹤。除了您主動下載開源模型或設定個人 API Key 外，Glose 不會發出任何網路連線，一切運算完全保留在本機裝置之中。

  Apple 智慧與 Cohere 高精度轉錄
  • Apple 智慧：在支援的裝置上開啟 Apple 智慧後，可直接用於 AI 翻譯、會議問答與摘要，無須下載任何模型。
  • Cohere Transcribe 2.0：新增 Cohere Transcribe 2.0 與 Transcribe 2.0 Nano 高精度語音辨識模型，嘈雜環境、口音與長句也能準確辨識；支援清潔轉錄，自動去掉語氣詞與重複。
  • 混合模式：Apple 語音負責即時出字，每句說完後由 Cohere 模型重新辨識並替換，在保持即時準確的同時大幅降低系統負擔，最終結果與單獨使用 Cohere 模型相同。

  即時語音轉錄與雙語字幕
  • 麥克風與系統音訊內錄：同時支援現場麥克風收音與裝置內播放影片、課程、Podcast 及會議的系統音訊，即時呈現流暢雙語字幕。
  • Apple 原生 ＋ 特調本機 AI 模型：開箱即用蘋果原生語音辨識與翻譯，亦可選配端側調校的 Cohere Transcribe、NVIDIA Nemotron、Hy-MT 與 Qwen 模型，離線也能擁有優異準確率。

  電影字幕模式——實體外掛雙語字幕板
  • 桌前與客廳字幕顯示：將 iPhone 橫置於筆電螢幕前，或把 iPad 放在客廳茶几電視前，瞬間化身高對比黑白外掛字幕板，輔助觀影與大型會議更輕鬆。
  • iPad 分割畫面搭檔：於 iPad 支援左側 3/4 播放影片、右側 1/4 顯示 Glose 電影字幕，大畫面與即時翻譯同步不遮擋。
  • 子母畫面邊看邊譯：影片在其他播放器的子母畫面視窗中持續播放，Glose 在下方即時轉錄並翻譯。

  離線會議 AI 與多模態視覺本機對話
  • 離線會議助手：在完全無網環境下即可即時整理會議重點、條列待辦事項並針對內容深入提問。
  • 釋放本機大模型潛能：未進行轉錄時也能單純作為離線 AI 對話工具使用，並透過 Qwen 視覺能力直接拍照 OCR 辨識或翻譯外文菜單與簡報。
  • 彈性串接外部服務：可依需求填入自備 API Key 連線至 OpenAI、Anthropic、Gemini、DeepSeek、Groq、OpenRouter 或區網 Ollama。

  檔案庫與純粹隱私
  • 智能檔案管理：支援導入或分享音視訊檔案、為重點紀錄加上星標、隨時更換模型重新轉錄與翻譯，並匯出文字、字幕或音訊。
  • 隱私至上、開源免費：完全免費且開源，從根本設計起就讓您的聲音與想法永遠留在自己手中。
  ```
- **What's New (v2.1):**
  ```
  • 支援 Apple 智慧：在支援的裝置上直接用於 AI 翻譯、問答與摘要，無須下載模型
  • 新增 Cohere Transcribe 2.0 與 Nano 高精度語音辨識模型，支援清潔轉錄
  • 新增混合模式：Apple 語音即時出字，每句由 Cohere 模型重新辨識替換，大幅降低系統負擔
  • 即時轉錄斷句更準確，長句不再被切開；音訊檔案轉錄更穩定
  • 自動辨識語言會選擇系統負擔最小的已下載模型
  • 新增溫度監控與效能紀錄；下載和載入模型前會檢查裝置記憶體
  • 移除動態島字幕（系統會限制背景更新導致卡住）；可讓影片以子母畫面播放，在下方邊看邊轉錄翻譯
  ```

### 3.4 French — `fr-FR` *(UI Screenshots: `fr`)*
- **App Name:** `Glose : Transcription & Trad`
- **Subtitle:** `Sous-titres IA hors ligne`
- **Promotional Text:**
  ```
  Apple Intelligence, Cohere Transcribe 2.0 et mode hybride : transcription en direct sur l'appareil, sous-titres bilingues, mode Cinéma et assistant IA hors ligne privé.
  ```
- **Keywords:**
  ```
  traduction en direct,dictée,llm local,qwen,nvidia,notes de réunion,mode cinéma,vision ocr
  ```
- **Description:**
  ```
  Glose transforme votre iPhone et votre iPad en un studio rapide, gratuit et 100 % privé de transcription en direct, de sous-titres bilingues et d'assistance IA hors ligne.

  Sans compte. Sans abonnement. Sans publicité ni pistage. En dehors du téléchargement volontaire de modèles open source ou de l'ajout de votre propre clé API, Glose n'établit aucune connexion réseau : toutes vos données restent exclusivement sur votre appareil.

  APPLE INTELLIGENCE ET TRANSCRIPTION COHERE
  • Apple Intelligence : sur les appareils compatibles dont Apple Intelligence est activé, utilisez-le pour la traduction IA, les questions sur vos réunions et les résumés, sans téléchargement de modèle.
  • Cohere Transcribe 2.0 : les nouveaux modèles vocaux Cohere Transcribe 2.0 et Transcribe 2.0 Nano restent précis dans les pièces bruyantes, avec différents accents et sur les phrases longues ; une transcription épurée optionnelle supprime les mots parasites et les répétitions.
  • Mode hybride : Apple Speech affiche le texte en direct, puis chaque phrase terminée est reconnue à nouveau par Cohere et remplacée – charge système bien plus faible, transcription finale identique.

  TRANSCRIPTION EN DIRECT ET SOUS-TITRES BILINGUES
  • Micro et audio système : Captez les échanges autour de vous ou écoutez directement l'audio des vidéos, cours, podcasts et réunions lus sur votre appareil.
  • Moteurs Apple natifs + IA locale affinée : Fonctionne immédiatement avec Apple Speech et Apple Traduire, tout en vous permettant d'exécuter localement les modèles Cohere Transcribe, NVIDIA Nemotron, Hy-MT et Qwen pour une précision accrue hors connexion.

  MODE CINÉMA — VOTRE BARRE PHYSIQUE DE SOUS-TITRES
  • Affichage externe instantané : Posez votre iPhone à l'horizontale devant un ordinateur portable ou votre iPad devant la télévision du salon pour disposer de sous-titres bilingues très lisibles en thème clair ou sombre.
  • Conçu pour iPad Split View : Gardez votre lecteur vidéo sur les 3/4 de l'écran et affichez Glose Cinéma en direct dans le 1/4 restant.
  • Regarder et traduire en image dans l'image : Gardez votre vidéo en lecture dans la fenêtre image dans l'image d'un autre lecteur, au premier plan, pendant que Glose la transcrit et la traduit en direct en dessous.

  IA DE RÉUNION HORS LIGNE & VISION MULTIMODALE
  • Assistant de réunion privé : Résumez vos discussions, extrayez les décisions et posez vos questions sans aucune connexion internet.
  • Tout le potentiel des modèles locaux : En dehors des réunions, discutez librement hors ligne avec l'IA locale et utilisez la Vision de Qwen pour photographier et traduire menus, supports ou documents via OCR.
  • Fournisseurs personnalisés optionnels : Connectez si besoin vos propres clés OpenAI, Anthropic, Gemini, DeepSeek, Groq, OpenRouter ou Ollama.

  ARCHIVES INTELLIGENTES ET CONFIDENTIALITÉ ABSOLUE
  • Bibliothèque complète : Importez ou partagez fichiers audio et vidéo, ajoutez des favoris étoilés, retraduisez à tout moment et exportez notes ou sous-titres.
  • Confidentialité d'abord & open source : Entièrement gratuit et open source, conçu dès le départ pour que votre voix et vos idées ne quittent jamais vos mains.
  ```
- **What's New (v2.1):**
  ```
  • Prise en charge d'Apple Intelligence : traduction IA, questions et résumés sans téléchargement de modèle (sur les appareils compatibles)
  • Nouveaux modèles vocaux Cohere Transcribe 2.0 et Nano, avec transcription épurée optionnelle
  • Nouveau mode hybride : Apple Speech affiche le texte en direct, Cohere réanalyse chaque phrase – charge système nettement réduite
  • Découpage des phrases en direct plus précis ; les phrases longues restent entières et la transcription de fichiers audio est plus stable
  • La détection automatique de la langue choisit le modèle téléchargé le moins gourmand en ressources
  • Suivi de la température et historique des performances ; vérification de la mémoire avant de télécharger et charger les modèles
  • Sous-titres Dynamic Island supprimés (iOS limite les mises à jour en arrière-plan) ; placez la vidéo en image dans l'image et transcrivez-la en dessous
  ```

### 3.5 Arabic — `ar-SA` *(UI Screenshots: `ar` RTL)*
- **App Name:** `Glose: النسخ والترجمة الفورية`
- **Subtitle:** `مترجم ذكاء اصطناعي محلي`
- **Promotional Text:**
  ```
  ذكاء Apple وCohere Transcribe 2.0 والوضع الهجين: نسخ صوتي مباشر على الجهاز، وترجمات ثنائية، ووضع السينما، ومساعد ذكاء اصطناعي خاص دون إنترنت.
  ```
- **Keywords:**
  ```
  ترجمة فورية,نسخ صوتي,مترجم محلي,بدون نت,ملخص اجتماعات,وضع السينما,ذكاء اصطناعي محلي
  ```
- **Description:**
  ```
  يحوّل Glose جهازك iPhone وiPad إلى أداة سريعة وخاصة تمامًا على الجهاز للنسخ الصوتي المباشر، والترجمات الثنائية اللغة، ومساعد ذكاء اصطناعي يعمل دون إنترنت.

  بدون إنشاء حساب. بدون اشتراكات. بدون إعلانات أو تتبع. ما لم تختر تنزيل نماذج مفتوحة المصدر اختيارية أو إدخال مفتاح API الخاص بك، لا يُجري Glose أي اتصال بالشبكة: كل شيء يبقى على جهازك ويعمل دون إنترنت بالكامل.

  APPLE INTELLIGENCE وCOHERE TRANSCRIBE
  • Apple Intelligence: على الأجهزة المدعومة مع تفعيل Apple Intelligence، استخدمه للترجمة بالذكاء الاصطناعي وأسئلة الاجتماعات والملخصات، دون تنزيل أي نموذج.
  • Cohere Transcribe 2.0: تبقى نماذج الكلام الجديدة Cohere Transcribe 2.0 وTranscribe 2.0 Nano دقيقة في الغرف الصاخبة ومع اللهجات والجمل الطويلة، مع خيار نسخ نظيف يحذف حشو الكلام والتكرار.
  • الوضع الهجين: تكتب Apple Speech النص المباشر، ثم يعيد Cohere التعرف على كل جملة مكتملة ويستبدلها، بحمل أقل بكثير على النظام ونسخة نهائية متطابقة.

  النسخ الصوتي المباشر والترجمات الثنائية اللغة
  • الميكروفون وصوت النظام: التقط الأحاديث المباشرة من حولك، أو استمع مباشرة إلى الفيديوهات والدورات والبودكاست والاجتماعات التي تعمل على جهازك.
  • تقنيات Apple الأصلية + نماذج محلية مُعدّلة: ابدأ فورًا بالتعرف على الكلام والترجمة المدمجين من Apple، أو نزّل النماذج المحلية المُعدّلة — Cohere Transcribe وNVIDIA Nemotron وHy-MT وQwen — لدقة أعلى متعددة اللغات على Apple Silicon.

  وضع السينما — لوحة الترجمة الخارجية الخاصة بك
  • شاشة ترجمة مادية: ضع iPhone أفقيًا أمام شاشة الكمبيوتر أو ضع iPad على الطاولة أمام التلفاز، لتحويل أي شاشة إلى عرض سينمائي ثنائي اللغة واضح، بخلفية فاتحة أو داكنة.
  • جاهز لـ iPad Split View: شاهد الفيديوهات أو تابع المحاضرات في 3/4 من شاشة iPad، بينما يعرض Glose الترجمة الثنائية الفورية في الربع المتبقي.
  • صورة داخل صورة: أبقِ الفيديو يعمل في نافذة صورة داخل صورة لمشغّل آخر فوق الشاشة، بينما يُنسخ Glose المحتوى ويترجمه مباشرة أسفلها.

  الاجتماعات بالذكاء الاصطناعي دون إنترنت والذكاء المحلي مع الرؤية
  • مساعد اجتماعات دون إنترنت: لخّص النقاشات واستخرج النقاط الرئيسية واطرح أسئلة متابعة حول النص المباشر، كل ذلك دون اتصال.
  • استثمار كامل للذكاء المحلي: حتى خارج الاجتماعات، تحدث بحرية مع نماذج الذكاء الاصطناعي المحلية دون إنترنت، والتقط صورة أو اختر واحدة للترجمة الفورية عبر Vision OCR للقوائم والشرائح والمستندات باستخدام Qwen.
  • مزوّدون مخصصون اختياريون: تفضّل الخوادم السحابية أو المستضافة ذاتيًا؟ استخدم مفتاح API الخاص بك لـ OpenAI أو Anthropic أو Gemini أو DeepSeek أو Groq أو OpenRouter أو Ollama المحلي.

  الأرشيف الذكي والخصوصية المطلقة
  • مكتبة تسجيلات ذكية: استورد ملفات الصوت والفيديو أو شاركها، وضع نجمة على اللحظات المهمة، وبدّل النموذج في أي وقت لإعادة النسخ أو الترجمة، وصدّر ملاحظات أو ترجمات أو صوتًا نظيفًا.
  • الخصوصية أولًا ومفتوحة المصدر: مجانية تمامًا ومفتوحة المصدر، ومصمّمة من الأساس بحيث لا يغادر صوتك وأفكارك جهازك أبدًا.
  ```
- **What's New (v2.1):**
  ```
  • دعم Apple Intelligence: ترجمة بالذكاء الاصطناعي وأسئلة وملخصات دون تنزيل أي نموذج (على الأجهزة المدعومة)
  • نماذج Cohere Transcribe 2.0 وNano الجديدة للكلام، مع خيار نسخ نظيف
  • الوضع الهجين الجديد: تكتب Apple Speech النص المباشر ويعيد Cohere التعرف على كل جملة، بحمل أقل بكثير على النظام
  • فواصل جمل مباشرة أذكى (تبقى الجمل الطويلة كاملة) وتفريغ أكثر موثوقية لملفات الصوت والفيديو
  • يختار اكتشاف اللغة التلقائي النموذج المحمّل الأخف على النظام
  • مراقب للحرارة وسجلات للأداء، مع فحوص للذاكرة قبل تنزيل النماذج وتحميلها
  • اختفت ترجمات Dynamic Island لأن iOS يقيّد التحديثات في الخلفية؛ أبقِ الفيديو في صورة داخل صورة وانسخ أسفله بدلًا من ذلك
  ```

### 3.6 Japanese — `ja` *(UI Screenshots: `ja`)*
- **App Name:** `Glose：リアルタイム文字起こし＆AI翻訳`
- **Subtitle:** `完全オフライン・ローカルAI字幕`
- **Promotional Text:**
  ```
  Apple Intelligence、Cohere Transcribe 2.0、ハイブリッドモードに対応。オンデバイスのリアルタイム文字起こし、二言語字幕、シネマ字幕モード、プライベートなオフライン AI アシスタント。
  ```
- **Keywords:**
  ```
  リアルタイム翻訳,ローカルLLM,on prem,qwen,nvidia,議事録,会議要約,ライブ字幕,シネマ字幕,音声認識
  ```
- **Description:**
  ```
  Glose は iPhone と iPad を、完全ローカル＆プライベートなリアルタイム文字起こし・二言語字幕・オフライン AI アシスタントへと変える無料オープンソースアプリです。

  アカウント登録不要・課金なし・広告や追跡ゼロ。任意のモデルダウンロードやご自身の API キー設定時を除き通信を一切行わず、すべてが端末内で安全に完結します。

  APPLE INTELLIGENCE ＆ COHERE 文字起こし
  • Apple Intelligence：Apple Intelligence を有効にした対応デバイスなら、モデルのダウンロードなしで AI 翻訳、会議への質問、要約に使えます。
  • Cohere Transcribe 2.0：新しい Cohere Transcribe 2.0 と Transcribe 2.0 Nano の音声認識モデルは、騒がしい環境、さまざまななまり、長い文でも高精度。オプションのクリーン文字起こしで、フィラーワードや繰り返しを取り除きます。
  • ハイブリッドモード：Apple Speech がリアルタイムのテキストを表示し、話し終えた文ごとに Cohere が再認識して置き換えます。システム負荷は大幅に低く、最終的な文字起こしは同じです。

  リアルタイム音声文字起こし＆二言語字幕
  • マイク＆システム音声に対応：目の前の会話はもちろん、デバイス上で再生中の動画・講義・ポッドキャスト・会議の音声もそのまま取り込んで二言語字幕を表示します。
  • Apple 標準＋最適化ローカル AI モデル：標準の Apple 音声認識・翻訳ですぐに使い始められるほか、Cohere Transcribe、NVIDIA Nemotron、Hy-MT、Qwen などを端末内で動かし、高精度なオフライン処理も選択可能です。

  シネマ字幕モード — あらゆる画面の外付け物理字幕ボードに
  • 物理字幕ディスプレイ：PC やモニターの前に iPhone を横置きしたり、リビングのテレビ前のテーブルに iPad を置くだけで、見やすい高コントラストの二言語字幕ボードに早変わり。
  • iPad Split View 対応：画面の 3/4 で動画を再生しながら、残り 1/4 に Glose のシネマ字幕を並べて快適に視聴できます。
  • ピクチャインピクチャで視聴＆翻訳：別のプレーヤーのピクチャインピクチャウインドウで動画を前面に再生しながら、その下で Glose がリアルタイムに文字起こし・翻訳します。

  オフライン会議 AI ＆ 写真 OCR 対応ローカル LLM
  • オフライン会議アシスタント：ネット接続なしで録音内容を即座に整理・要約し、重要な決定事項や疑問をその場で質問できます。
  • ローカル LLM の可能性を最大限に：録音していない待機中は完全オフラインのローカル AI チャットとして活用可能。Qwen の視覚認識により、メニューやスライド・書類を撮影するだけで OCR 翻訳も本機で完結します。
  • お好みの外部 API 連携にも対応：必要に応じてご自身の OpenAI・Anthropic・Gemini・DeepSeek・Groq・OpenRouter・Ollama キーも利用できます。

  スマートアーカイブ＆完全プライバシー
  • スマート履歴ライブラリ：音声・動画の読み込み、スター管理、モデルを切り替えての再文字起こしや再翻訳、テキスト・字幕・音声の書き出しに対応。すべてあなただけの端末に留まります。
  • プライバシー優先＆オープンソース：完全無料のオープンソースアプリ。声やアイデアが端末の外へ出ないよう、基本設計から作られています。
  ```
- **What's New (v2.1):**
  ```
  • Apple Intelligence に対応：モデルのダウンロード不要で AI 翻訳・質問・要約（対応デバイス）
  • 新しい Cohere Transcribe 2.0 と Nano 音声認識モデル、オプションのクリーン文字起こし対応
  • 新しいハイブリッドモード：Apple Speech がリアルタイム表示し、Cohere が文ごとに再認識。システム負荷を大幅に軽減
  • リアルタイムの文の区切りが改善。長い文も途切れにくく、音声ファイルの文字起こしも安定
  • 自動言語検出が、システム負荷の最も軽いダウンロード済みモデルを選択
  • 温度モニターとパフォーマンス記録を追加。モデルのダウンロード・読み込み前にメモリを確認
  • Dynamic Island 字幕を削除（iOS がバックグラウンド更新を制限するため）。動画はピクチャインピクチャで再生し、その下で文字起こしできます
  ```

### 3.7 Korean — `ko` *(UI Screenshots: `ko`)*
- **App Name:** `Glose: 실시간 받아쓰기 & AI 번역`
- **Subtitle:** `오프라인 로컬 AI 실시간 자막`
- **Promotional Text:**
  ```
  온디바이스 실시간 전사, 이중 자막, 시네마 모드와 Apple 인텔리전스, Cohere Transcribe 2.0, 하이브리드 모드가 함께합니다. 오프라인 AI 어시스턴트로 회의를 요약하고 질문하세요.
  ```
- **Keywords:**
  ```
  실시간자막,음성전사,오프라인번역,로컬LLM,영화자막,회의요약,시스템오디오,Cohere,qwen,nvidia
  ```
- **Description:**
  ```
  Glose는 iPhone과 iPad를 빠르고 완전히 프라이빗한 온디바이스 실시간 전사, 이중 자막, 오프라인 AI 어시스턴트로 바꿔 주는 무료 오픈소스 앱입니다.

  계정이 필요 없습니다. 구독도 없습니다. 광고나 추적도 없습니다. 선택 사항인 오픈소스 모델을 다운로드하거나 직접 API 키를 설정하는 경우를 제외하고 Glose는 네트워크 연결을 전혀 하지 않습니다. 모든 데이터는 기기 안에만 머물며 완전히 오프라인으로 작동합니다.

  APPLE 인텔리전스 & COHERE 전사
  • Apple 인텔리전스: 지원되는 기기에서 Apple 인텔리전스를 켜면 모델 다운로드 없이 AI 번역, 회의 질의응답, 요약에 사용할 수 있습니다.
  • Cohere Transcribe 2.0: 새로운 Cohere Transcribe 2.0과 Transcribe 2.0 Nano 음성 모델은 소음이 많은 공간, 다양한 억양, 긴 문장에서도 정확도를 유지합니다. 군더더기 말과 반복을 뺀 깔끔한 전사본도 선택할 수 있습니다.
  • 하이브리드 모드: Apple 음성 인식이 실시간 텍스트를 쓰고, 완성된 문장마다 Cohere가 다시 인식해 교체합니다. 시스템 부하는 훨씬 낮고 최종 전사본은 같습니다.

  실시간 전사 & 이중 자막
  • 마이크 & 시스템 오디오: 주변 대화를 실시간으로 받아 적거나, 기기에서 재생 중인 영상, 강의, 팟캐스트, 회의를 직접 들을 수 있습니다.
  • Apple 기본 엔진 + 최적화된 로컬 AI: 내장 Apple 음성 인식과 번역으로 바로 시작하거나, Apple Silicon에서 다국어 정확도를 높이는 최적화 온디바이스 모델(Cohere Transcribe, NVIDIA Nemotron, Hy-MT, Qwen)을 다운로드하세요.

  시네마 자막 모드 — 나만의 외장 자막 보드
  • 실물 자막 디스플레이: iPhone을 노트북 앞에 가로로 세우거나 iPad를 TV 앞 테이블에 올려 두면, 어떤 화면이든 선명한 밝은/어두운 이중 자막 시네마 디스플레이가 됩니다.
  • iPad Split View 지원: iPad 화면의 3/4에서 영상을 보거나 강연에 참여하는 동안, 나머지 1/4에서 Glose가 실시간 이중 자막을 보여 줍니다.
  • PIP(화면 속 화면)로 보며 번역: 다른 플레이어의 PIP 창에서 영상을 계속 재생하는 동안, Glose가 그 아래에서 실시간으로 전사하고 번역합니다.

  오프라인 회의 AI & 비전을 갖춘 완전한 로컬 AI
  • 오프라인 회의 어시스턴트: 대화를 요약하고 핵심을 뽑아내며, 실시간 전사본에 대해 후속 질문을 던지세요. 모두 완전히 오프라인으로 처리됩니다.
  • 로컬 AI의 잠재력 해방: 회의 밖에서도 로컬 AI 모델과 오프라인으로 자유롭게 대화하고, 메뉴판·슬라이드·문서를 찍거나 골라 Qwen Vision OCR로 즉시 번역하세요.
  • 선택적 커스텀 제공자: 클라우드나 직접 호스팅한 서버를 선호하시나요? OpenAI, Anthropic, Gemini, DeepSeek, Groq, OpenRouter 또는 로컬 Ollama용 자신의 API 키를 사용하세요.

  스마트 보관함 & 완벽한 개인정보 보호
  • 스마트 녹음 라이브러리: 오디오·영상 파일을 가져오거나 공유하고, 중요한 순간에 별표를 달고, 언제든 모델을 바꿔 다시 전사하거나 번역하며, 깔끔한 노트·자막·오디오를 내보내세요.
  • 개인정보 우선 & 오픈소스: 완전 무료 오픈소스이며, 여러분의 목소리와 아이디어가 기기 밖으로 나가지 않도록 처음부터 설계되었습니다.
  ```
- **What's New (v2.1):**
  ```
  • Apple 인텔리전스 지원: 모델 다운로드 없이 AI 번역, 질의응답, 요약 (지원 기기)
  • 새로운 Cohere Transcribe 2.0 및 Nano 음성 모델, 선택적 깔끔한 전사본 제공
  • 새로운 하이브리드 모드: Apple 음성 인식이 실시간 텍스트를 쓰고 Cohere가 문장마다 다시 인식 — 시스템 부하 대폭 감소
  • 더 똑똑한 실시간 문장 나누기(긴 문장도 온전히 유지)와 더 안정적인 오디오 파일 전사
  • 자동 언어 감지가 시스템 부하가 가장 낮은 다운로드 모델을 선택
  • 온도 모니터와 성능 기록, 모델 다운로드·로딩 전 메모리 확인
  • Dynamic Island 자막은 제거되었습니다(iOS가 백그라운드 업데이트를 제한). 대신 PIP로 영상을 띄워 두고 아래에서 전사하세요
  ```

### 3.8 German — `de-DE` *(UI Screenshots: `en`)*
- **App Name:** `Glose: Transkription & KI`
- **Subtitle:** `Lokale KI-Live-Untertitel`
- **Promotional Text:**
  ```
  Apple Intelligence, Cohere Transcribe 2.0 und Hybridmodus: Live-Transkription auf dem Gerät, Untertitel, Kino-Modus und privater Offline-KI-Assistent. Ohne Konto.
  ```
- **Keywords:**
  ```
  live untertitel,transkribieren,offline übersetzer,lokales llm,lokale ki,notizen,apple intelligence
  ```
- **Description:**
  ```
  Glose verwandelt iPhone und iPad in einen schnellen, komplett privaten Begleiter für Live-Transkription, zweisprachige Untertitel und lokale KI-Assistenz.

  Kein Konto. Kein Abo. Keine Werbung, kein Tracking. Abgesehen vom freiwilligen Laden optionaler Open-Source-Modelle oder der Nutzung eigener API-Keys baut Glose keinerlei Netzwerkverbindung auf – alles bleibt sicher und offline auf deinem Gerät.

  APPLE INTELLIGENCE & COHERE-TRANSKRIPTION
  • Apple Intelligence: Auf unterstützten Geräten mit aktivierter Apple Intelligence nutzt du es für KI-Übersetzungen, Fragen zu Meetings und Zusammenfassungen – ganz ohne Modell-Download.
  • Cohere Transcribe 2.0: Die neuen Sprachmodelle Cohere Transcribe 2.0 und Transcribe 2.0 Nano bleiben auch in lauten Räumen, bei Akzenten und langen Sätzen präzise. Optional liefern sie ein sauberes Transkript, das Füllwörter und Wiederholungen entfernt.
  • Hybridmodus: Apple Sprache schreibt den Live-Text, während jeder fertige Satz von Cohere erneut erkannt und ersetzt wird – deutlich geringere Systemlast bei identischem Endergebnis.

  LIVE-TRANSKRIPTION & ZWEISPRACHIGE UNTERTITEL
  • Mikrofon & Systemaudio: Erfasse Gespräche im Raum oder direkt den Ton von Videos, Vorlesungen, Podcasts und Meetings auf deinem Gerät.
  • Apple Nativ + getunte lokale KI: Sofort startklar mit Apple Sprache & Apple Übersetzen – oder lade lokal optimierte Modelle wie Cohere Transcribe, NVIDIA Nemotron, Hy-MT und Qwen für noch präzisere Ergebnisse auf Apple Silicon.

  KINO-UNTERTITELMODUS — DEIN PHYSISCHES UNTERTITEL-DISPLAY
  • Externes Untertitel-Board: Stelle das iPhone quer vor deinen Laptop oder das iPad vor den Fernseher und genieße kontraststarke zweisprachige Untertitel in Hell oder Dunkel.
  • Bereit für iPad Split View: Schaue Videos auf 3/4 des iPad-Bildschirms, während Glose im übrigen 1/4 die Live-Untertitel anzeigt.
  • Bild-in-Bild: Lass das Video in einem Bild-in-Bild-Fenster eines anderen Players oben weiterlaufen, während Glose darunter live transkribiert und übersetzt.

  OFFLINE-MEETING-KI & LOKALES LLM MIT VISION-OCR
  • Offline-Meeting-Assistent: Fasse Gespräche komplett ohne Internet zusammen, ziehe wichtige Punkte heraus und stelle Rückfragen zum laufenden Transkript.
  • Das volle Potenzial lokaler KI: Nutze Glose auch außerhalb von Meetings als reinen Offline-KI-Chat und übersetze per Kamera oder Foto Speisekarten, Folien und Dokumente lokal mit Qwen Vision.
  • Optionale eigene API-Keys: Auf Wunsch lassen sich auch OpenAI, Anthropic, Gemini, DeepSeek, Groq, OpenRouter oder lokales Ollama einbinden.

  INTELLIGENTES ARCHIV & ABSOLUTE PRIVATSPHÄRE
  • Intelligentes Archiv: Importiere Audio- und Videodateien, markiere Favoriten mit Sternen, transkribiere oder übersetze Aufnahmen später neu und exportiere Texte, Untertitel oder Audio.
  • Privatsphäre zuerst & Open Source: Komplett kostenlos und quelloffen, von Grund auf so gebaut, dass deine Stimme und deine Ideen niemals dein Gerät verlassen.
  ```
- **What's New (v2.1):**
  ```
  • Unterstützung für Apple Intelligence: KI-Übersetzung, Fragen und Zusammenfassungen ohne Modell-Download (auf unterstützten Geräten)
  • Neue Sprachmodelle Cohere Transcribe 2.0 und Nano, mit optionalem sauberem Transkript
  • Neuer Hybridmodus: Apple Sprache schreibt den Live-Text, Cohere erkennt jeden Satz erneut – deutlich geringere Systemlast
  • Intelligentere Live-Satzumbrüche (lange Sätze bleiben ganz) und zuverlässigere Transkription von Audiodateien
  • Die automatische Spracherkennung wählt das heruntergeladene Modell mit der geringsten Systemlast
  • Temperaturmonitor und Leistungsprotokolle; Speicherprüfungen vor dem Herunterladen und Laden von Modellen
  • Dynamic-Island-Untertitel entfallen (iOS drosselt Hintergrundupdates); stattdessen Video in Bild-in-Bild lassen und darunter transkribieren
  ```

### 3.9 Spanish — `es-ES` *(UI Screenshots: `en`)*
- **App Name:** `Glose: Transcribir y Traducir`
- **Subtitle:** `Subtítulos IA locales offline`
- **Promotional Text:**
  ```
  Apple Intelligence, Cohere Transcribe 2.0 y modo híbrido: transcripción en directo en el dispositivo, subtítulos bilingües, modo Cine y asistente IA offline. Sin cuentas.
  ```
- **Keywords:**
  ```
  subtítulos,transcribir,traductor offline,llm local,ia local,actas reunión,cine,apple intelligence
  ```
- **Description:**
  ```
  Glose convierte tu iPhone y iPad en una herramienta rápida y 100 % privada de transcripción en directo, subtítulos bilingües y asistencia IA en el dispositivo.

  Sin cuentas. Sin suscripciones. Sin anuncios ni rastreo. Salvo cuando decides descargar modelos de código abierto o introducir tu propia clave API, Glose no realiza ninguna conexión a internet: todo se procesa localmente sin salir de tu dispositivo.

  APPLE INTELLIGENCE Y COHERE TRANSCRIBE
  • Apple Intelligence: En dispositivos compatibles con Apple Intelligence activada, úsalo para traducción con IA, preguntas sobre reuniones y resúmenes, sin descargar ningún modelo.
  • Cohere Transcribe 2.0: Los nuevos modelos de voz Cohere Transcribe 2.0 y Transcribe 2.0 Nano mantienen la precisión en salas ruidosas, con acentos y frases largas, e incluyen una transcripción limpia opcional que elimina muletillas y repeticiones.
  • Modo híbrido: Apple Speech escribe el texto en directo mientras Cohere vuelve a reconocer cada frase terminada y la sustituye: mucha menos carga para el sistema y el mismo resultado final.

  TRANSCRIPCIÓN EN VIVO Y SUBTÍTULOS BILINGÜES
  • Micrófono y audio del sistema: Capta conversaciones en sala o el sonido interno de vídeos, clases, pódcasts y reuniones directamente en tu dispositivo.
  • Apple nativo + IA local afinada: Empieza al instante con la voz y traducción integradas de Apple, o descarga los modelos locales NVIDIA Nemotron, Hy-MT y Qwen para obtener mayor precisión sin conexión.

  MODO CINE — TU PANTALLA FÍSICA DE SUBTÍTULOS
  • Barra física de subtítulos: Coloca el iPhone en horizontal frente al portátil o apoya el iPad ante el televisor para disfrutar de subtítulos bilingües claros de alto contraste.
  • Ideal en iPad Split View: Reproduce vídeos en 3/4 de la pantalla mientras Glose muestra los subtítulos en directo en el 1/4 restante.
  • Imagen en imagen: Mantén el vídeo reproduciéndose en la ventana de Imagen en imagen de otro reproductor encima, mientras Glose transcribe y traduce en directo debajo.

  IA OFFLINE PARA REUNIONES Y LLM LOCAL CON VISIÓN
  • Asistente de reuniones sin red: Resume conversaciones, extrae acuerdos clave y haz preguntas sobre la transcripción en directo totalmente fuera de línea.
  • Aprovecha todo el potencial del LLM local: Fuera de tus reuniones, úsalo como chat IA completamente offline y haz fotos o elige imágenes para traducir cartas, diapositivas o textos al instante con la visión OCR de Qwen.
  • Proveedores propios opcionales: Conecta si quieres tu API key de OpenAI, Anthropic, Gemini, DeepSeek, Groq, OpenRouter o un servidor Ollama.

  ARCHIVO INTELIGENTE Y PRIVACIDAD TOTAL
  • Biblioteca organizada: Importa archivos de audio o vídeo, destaca favoritos con estrella, vuelve a transcribir o traducir con otro motor y exporta texto, subtítulos o audio.
  • Privacidad primero y código abierto: Gratis y de código abierto, creado desde cero para que tu voz y tus ideas nunca salgan de tus manos.
  ```
- **What's New (v2.1):**
  ```
  • Compatibilidad con Apple Intelligence: traducción con IA, preguntas y resúmenes sin descargar ningún modelo (en dispositivos compatibles)
  • Nuevos modelos de voz Cohere Transcribe 2.0 y Nano, con transcripción limpia opcional
  • Nuevo modo híbrido: Apple Speech escribe el texto en directo y Cohere vuelve a reconocer cada frase, con mucha menos carga
  • Cortes de frase en directo más inteligentes (las frases largas se mantienen enteras) y transcripción de archivos de audio más fiable
  • La detección automática de idioma elige el modelo descargado con menor carga del sistema
  • Monitor de temperatura y registros de rendimiento; comprobaciones de memoria antes de descargar y cargar modelos
  • Desaparecen los subtítulos en Dynamic Island (iOS limita las actualizaciones en segundo plano); mantén el vídeo en Imagen en imagen y transcribe debajo
  ```

### 3.10 Italian — `it` *(UI Screenshots: `en`)*
- **App Name:** `Glose: Trascrivi e Traduci`
- **Subtitle:** `Sottotitoli IA locali offline`
- **Promotional Text:**
  ```
  Ora con Apple Intelligence, Cohere Transcribe 2.0 e modalità ibrida: trascrizione dal vivo sul dispositivo, sottotitoli bilingue, modalità Cinema e assistente IA offline.
  ```
- **Keywords:**
  ```
  trascrizione live,modalità cinema,dettatura,riunioni,riassunto,llm locale,qwen,nvidia,ocr
  ```
- **Description:**
  ```
  Glose trasforma iPhone e iPad in uno studio veloce e privato al 100% per trascrizione dal vivo, sottotitoli bilingue e assistenza IA direttamente sul dispositivo.

  Nessun account. Nessun abbonamento. Nessuna pubblicità o tracciamento. A meno che tu non scelga di scaricare modelli open source o di inserire la tua API key personale, Glose non effettua alcuna connessione di rete e funziona interamente offline.

  APPLE INTELLIGENCE E TRASCRIZIONE COHERE
  • Apple Intelligence: Sui dispositivi compatibili con Apple Intelligence attivo, usalo per traduzione IA, domande sulle riunioni e riepiloghi, senza scaricare alcun modello.
  • Cohere Transcribe 2.0: I nuovi modelli vocali Cohere Transcribe 2.0 e Transcribe 2.0 Nano restano precisi in ambienti rumorosi, con accenti diversi e frasi lunghe; la trascrizione pulita opzionale elimina riempitivi e ripetizioni.
  • Modalità ibrida: Apple Speech scrive il testo dal vivo e ogni frase completata viene riconosciuta di nuovo da Cohere e sostituita — carico di sistema molto più basso, stessa trascrizione finale.

  TRASCRIZIONE DAL VIVO E SOTTOTITOLI BILINGUE
  • Microfono e audio di sistema: Acquisisci le voci intorno a te oppure l'audio di video, lezioni, podcast e riunioni riprodotti sul tuo dispositivo.
  • Apple nativo + IA locale ottimizzata: Subito pronto con riconoscimento vocale e traduzione Apple integrati, oppure scarica su dispositivo Cohere Transcribe, NVIDIA Nemotron, Hy-MT e Qwen per la massima accuratezza senza internet.

  MODALITÀ CINEMA — IL TUO DISPLAY FISICO PER SOTTOTITOLI
  • Schermo esterno per sottotitoli: Appoggia l'iPhone in orizzontale davanti al portatile o l'iPad sul tavolino davanti alla TV per avere sottotitoli bilingue nitidi in tema chiaro o scuro.
  • Perfetto con iPad Split View: Guarda i video nei 3/4 dello schermo mentre Glose trasmette i sottotitoli dal vivo nel restante 1/4.
  • Guarda e traduci con Picture in Picture: tieni il video in riproduzione nella finestra Picture in Picture di un altro player, sopra, mentre Glose trascrive e traduce in diretta sotto.

  IA OFFLINE PER RIUNIONI E LLM LOCALE CON VISIONE OCR
  • Assistente riunioni offline: Riassumi le chiamate, estrai punti chiave e fai domande di approfondimento sulla trascrizione in diretta senza alcuna connessione.
  • Tutto il potenziale dei modelli locali: Anche senza registrazione attiva, chatta offline con l'IA locale oppure scatta e seleziona foto per riconoscere e tradurre menu, slide e documenti grazie alla visione Qwen.
  • Provider opzionali con tua chiave: Collega all'occorrenza OpenAI, Anthropic, Gemini, DeepSeek, Groq, OpenRouter o Ollama.

  ARCHIVIO SMART E PRIVACY ASSOLUTA
  • Archivio completo: Importa file audio e video, aggiungi stelle ai preferiti, ri-trascrivi o traduci con altri motori ed esporta note, sottotitoli o audio. Gratuito e open source.
  • Privacy prima di tutto e open source: Completamente gratuito e open source, costruito fin dalle fondamenta perché la tua voce e le tue idee non lascino mai le tue mani.
  ```
- **What's New (v2.1):**
  ```
  • Supporto Apple Intelligence: traduzione IA, domande e riepiloghi senza scaricare modelli (sui dispositivi compatibili)
  • Nuovi modelli vocali Cohere Transcribe 2.0 e Nano, con trascrizione pulita opzionale
  • Nuova modalità ibrida: Apple Speech scrive il testo dal vivo, Cohere riconosce di nuovo ogni frase — carico di sistema molto più basso
  • Interruzioni di frase dal vivo più precise; le frasi lunghe restano intere e la trascrizione dei file audio è più stabile
  • Il riconoscimento automatico della lingua sceglie il modello scaricato con il carico di sistema minore
  • Monitor della temperatura e cronologia delle prestazioni; controlli della memoria prima di scaricare e caricare i modelli
  • Sottotitoli in Dynamic Island rimossi (iOS limita gli aggiornamenti in background): tieni il video in Picture in Picture e trascrivi sotto
  ```

### 3.11 Portuguese — `pt-BR` *(UI Screenshots: `en`)*
- **App Name:** `Glose: Transcrever e Traduzir`
- **Subtitle:** `Legendas IA locais offline`
- **Promotional Text:**
  ```
  Agora com Apple Intelligence, Cohere Transcribe 2.0 e Modo Híbrido: transcrição ao vivo no aparelho, legendas bilíngues, Modo Cinema e assistente de IA offline.
  ```
- **Keywords:**
  ```
  legendas,transcrever,tradutor offline,llm local,cohere,qwen,nvidia,notas reunião,cinema,ia local
  ```
- **Description:**
  ```
  O Glose transforma seu iPhone e iPad em um estúdio rápido e 100% privado para transcrição ao vivo, legendas bilíngues e assistência de IA diretamente no aparelho. É um app gratuito e de código aberto.

  Sem conta. Sem assinaturas. Sem anúncios ou rastreamento. Exceto quando você decide baixar modelos de código aberto ou usar sua própria chave de API, o Glose não faz nenhuma conexão de rede: tudo permanece no aparelho e funciona totalmente offline.

  APPLE INTELLIGENCE E TRANSCRIÇÃO COHERE
  • Apple Intelligence: em aparelhos compatíveis com o Apple Intelligence ativado, use-o para tradução com IA, perguntas sobre reuniões e resumos, sem precisar baixar modelos.
  • Cohere Transcribe 2.0: os novos modelos de voz Cohere Transcribe 2.0 e Transcribe 2.0 Nano mantêm a precisão em ambientes barulhentos, com diferentes sotaques e em frases longas, com uma transcrição limpa opcional que remove palavras de preenchimento e repetições.
  • Modo Híbrido: a Apple Speech escreve o texto ao vivo enquanto cada frase concluída é reconhecida novamente pela Cohere e substituída: carga no sistema muito menor, a mesma transcrição final.

  TRANSCRIÇÃO AO VIVO E LEGENDAS BILÍNGUES
  • Microfone e áudio do sistema: capte conversas ao redor ou ouça diretamente o áudio de vídeos, aulas, podcasts e reuniões reproduzidos no aparelho.
  • Apple nativo + IA local ajustada: comece na hora com a voz e a tradução integradas da Apple, ou baixe os modelos locais ajustados (Cohere Transcribe, NVIDIA Nemotron, Hy-MT e Qwen) para maior precisão multilíngue no Apple Silicon.

  MODO CINEMA — SEU PAINEL FÍSICO DE LEGENDAS
  • Exibição externa instantânea: apoie o iPhone na horizontal diante do notebook ou deixe o iPad sobre a mesa, na frente da TV, para transformar qualquer tela em um painel de cinema bilíngue nítido, em tema claro ou escuro.
  • Feito para o Split View do iPad: assista a vídeos em 3/4 da tela enquanto o Glose exibe legendas bilíngues em tempo real no 1/4 restante.
  • Assista e traduza com Picture in Picture: mantenha o vídeo tocando na janela Picture in Picture de outro player, enquanto o Glose transcreve e traduz ao vivo por baixo.

  IA OFFLINE PARA REUNIÕES E IA LOCAL COM VISÃO
  • Assistente offline de reuniões: resuma conversas, liste decisões e tire dúvidas sobre a transcrição ao vivo, totalmente desconectado.
  • Todo o potencial da IA local: mesmo fora das reuniões, converse offline com a IA no aparelho e fotografe ou escolha imagens para reconhecer e traduzir cardápios, slides e documentos com o Qwen Vision.
  • Provedores personalizados opcionais: conecte quando quiser sua própria chave de API da OpenAI, Anthropic, Gemini, DeepSeek, Groq, OpenRouter ou Ollama local.

  ARQUIVO INTELIGENTE E PRIVACIDADE TOTAL
  • Biblioteca de gravações inteligente: importe ou compartilhe arquivos de áudio e vídeo, marque momentos importantes com estrela, retranscreva ou traduza com outro modelo a qualquer momento e exporte notas, legendas ou áudio limpos.
  • Privacidade em primeiro lugar e código aberto: totalmente gratuito e de código aberto, criado desde o início para que sua voz e suas ideias nunca saiam das suas mãos.
  ```
- **What's New (v2.1):**
  ```
  • Suporte ao Apple Intelligence: tradução com IA, perguntas e resumos sem baixar modelos (em dispositivos compatíveis)
  • Novos modelos de voz Cohere Transcribe 2.0 e Nano, com transcrição limpa opcional
  • Novo Modo Híbrido: a Apple Speech escreve o texto ao vivo e a Cohere reconhece cada frase novamente — muito menos carga no sistema
  • Quebras de frase ao vivo mais inteligentes (frases longas ficam inteiras) e transcrição de arquivos de áudio mais confiável
  • A detecção automática de idioma escolhe o modelo baixado com a menor carga no sistema
  • Monitor de temperatura e registros de desempenho; verificação de memória antes de baixar e carregar modelos
  • As legendas da Dynamic Island foram removidas (o iOS limita atualizações em segundo plano); mantenha um vídeo em Picture in Picture e transcreva por baixo
  ```

---

## 4. Public URLs

- **Privacy Policy URL:** `https://github.com/Zonghang-FU/Glose/blob/main/PRIVACY.md`
- **Support URL:** `https://github.com/Zonghang-FU/Glose/blob/main/SUPPORT.md`
- **Marketing URL:** `https://github.com/Zonghang-FU/Glose`
- **macOS Sister Project:** `https://github.com/Zonghang-FU/Meeting-Me`

---

## 5. App Privacy, Export Compliance, Age Rating & Manifest Check

- **App Privacy (Nutrition Label):** **"No, we do not collect data from this app."** (`NSPrivacyTracking = false`, `NSPrivacyCollectedDataTypes = []`).
- **Export Compliance:** `ITSAppUsesNonExemptEncryption = NO` in `TranslateMeApp/Info.plist`.
- **Age Rating:** Answer **No** to all restricted content questions → **4+**.
- **Privacy Manifests Verified:**
  - `TranslateMeApp/PrivacyInfo.xcprivacy` (`CA92.1` UserDefaults & `C617.1` FileTimestamp; memory uses `os_proc_available_memory()`)
  - `TranslateMeBroadcast/PrivacyInfo.xcprivacy` (`NSPrivacyTracking = false`, empty collected types)

---

## 6. App Review Notes (Copy & Paste into App Store Connect)

```
Thank you for reviewing Glose: Transcribe & Translate! Here are helpful notes for testing:

1. Works Out of the Box (No Login, No API Key, No Downloads Required)
Glose requires zero accounts or subscriptions. All features are completely free. Out of the box, live transcription and translation use Apple's native Speech and Translation frameworks and work offline once Apple's on-device language packs are present.

2. Background Audio Mode
UIBackgroundModes ("audio") ensures live speech transcription and ReplayKit system audio capture continue seamlessly when the user switches apps or locks the screen while generating subtitles or meeting notes.

3. ReplayKit System Audio Capture ("Glose Audio")
Switching audio source to System Audio lets users capture internal playback audio (videos, talks, podcasts) locally over an App Group socket. Video frames are discarded immediately; only audio PCM buffers reach the app. Stopping transcription automatically terminates the broadcast.

4. Optional On-Device AI Model Weights (Guideline 2.5.2)
In Settings -> Local Models, users may optionally download open-source, non-executable ML weight files from Hugging Face (NVIDIA Nemotron, Hy-MT, and Qwen) verified and executed exclusively by compiled native Core ML and llama.cpp engines.

5. Camera & Photo Library (Multimodal Vision OCR & Q&A)
Camera and Photo Library permissions are requested ONLY when the user selects a vision-capable model (such as local Qwen Vision or a vision-capable BYOK cloud model) and taps the image attachment button in AI Assistant to photograph or pick an image for OCR/translation/Q&A.

6. Files App Sharing (Records Only)
UIFileSharingEnabled exposes strictly the user's `Records` folder for easy access to exported audio and transcripts. App configuration and preferences are isolated in private Application Support storage.

7. Optional Bring-Your-Own-Key (BYOK) Providers
Users may optionally configure OpenAI, Anthropic, Gemini, DeepSeek, Groq, OpenRouter, or a local-network Ollama server (NSLocalNetworkUsageDescription) with their own keys stored in Apple Keychain. No purchases or developer servers exist.
```

---

## 7. App Store Promotional Posters & Screenshot Mapping

All App Store posters are generated in warm modern editorial style by `Scripts/generate_posters.py` under:
`AppStoreAssets/Posters/<lang>/iPhone/` (`1320 × 2868`, 6.9" Portrait RGB PNG)
`AppStoreAssets/Posters/<lang>/iPad/` (`2752 × 2064`, 13" Landscape RGB PNG)

### Device Upload Slots per Locale

| Slot | iPhone (`1320 × 2868`) | iPad (`2752 × 2064`) |
| --- | --- | --- |
| **01** | `01_cinema_desk.png` — Horizontal iPhone physical subtitle board in front of laptop | `01_cinema_livingroom.png` — Landscape iPad physical subtitle board in front of living-room TV |
| **02** | `02_live_pip.png` — 实时转录界面转录电影字幕，手机上半部分是其他播放器的画中画窗口（边播放边转录翻译） | `02_ipad_splitview.png` — iPad Split View: 3/4 video player + 1/4 Glose Cinema subtitles |
| **03** | `03_offline_meeting_ai.png` — Completely offline live meeting transcription & Qwen AI summary | `03_offline_meeting_ipad.png` — Side-by-side completely offline meeting transcription & Qwen AI summary |
| **04** | `04_local_llm_vision.png` — Full offline local AI chat & photo OCR menu translation via Qwen Vision | `04_vision_chat_ipad.png` — Offline local AI workspace & photo OCR translation via Qwen Vision |
| **05** | `05_ondevice_models.png` — Apple Speech & Translate + on-device NVIDIA Nemotron, Hy-MT & Qwen | `05_ondevice_models_ipad.png` — Apple native + tuned NVIDIA Nemotron, Hy-MT & Qwen local models |
| **06** | `06_privacy_archive.png` — Zero accounts, completely offline privacy & smart archive export | `06_privacy_archive_ipad.png` — Absolute zero-network privacy, starred library & export |

### Localization Coverage Strategy
- **Full Native Poster + Native UI (`6` locales):** `zh-Hans`, `en`, `fr`, `ar` (full RTL), `ja`, `ko`.
- **Localized Poster Copy + English (`en`) UI (`5` locales):** `zh-Hant`, `de`, `es`, `it`, `pt`.

### Pre-Upload Xcode Checklist
1. Verify `MARKETING_VERSION = 2.0`, increment `CURRENT_PROJECT_VERSION` if re-uploading builds.
2. In Xcode: select **Any iOS Device (arm64)** → **Product → Archive**.
3. In Organizer: **Distribute App → App Store Connect → Upload**.
4. Upload all 11 locale folders from `AppStoreAssets/Posters/` into the **6.9" Display** (iPhone) and **13" Display** (iPad) media slots in App Store Connect.
