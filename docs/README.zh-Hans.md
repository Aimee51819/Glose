<div align="center">

<img src="screenshots/app_icon.png" width="116" height="116" alt="Glose 应用图标" />

# Glose：语音转录与同声传译

### 专为 iPhone 与 iPad 打造的 100% 端侧实时双语字幕、电影字幕板与本地部署离线 AI 助手

<p>
  <a href="../LICENSE"><img src="https://img.shields.io/badge/License-GPL--3.0-057D66.svg?style=flat-square" alt="GPL-3.0 开源协议" /></a>
  <img src="https://img.shields.io/badge/Version-2.1-057D66.svg?style=flat-square" alt="Version 2.1" />
  <img src="https://img.shields.io/badge/Platform-iOS%2018%2B%20%7C%20iPadOS%2018%2B-1C1C1E.svg?style=flat-square" alt="系统要求" />
  <img src="https://img.shields.io/badge/Privacy-100%25%20端侧本地%20%C2%B7%20零账号-057D66.svg?style=flat-square" alt="隐私保护" />
  <img src="https://img.shields.io/badge/Price-完全免费开源-8F4F24.svg?style=flat-square" alt="完全免费" />
  <a href="https://github.com/Zonghang-FU/Meeting-Me"><img src="https://img.shields.io/badge/macOS%20姐妹项目-Meeting%20Me-2F6FEB.svg?style=flat-square" alt="Meeting Me" /></a>
</p>

[English](../README.md) ·
**简体中文** ·
[Français](README.fr.md) ·
[Español](README.es.md) ·
[العربية](README.ar.md)

</div>

---

**Glose** 把你的 iPhone 和 iPad 变成随身携带的端侧实时语音转录器、双语外挂字幕板与完全离线的本地 LLM 会议助手——**无需注册账号、无任何内购订阅、零数据追踪**，即使完全断网依然丝滑运转。

针对移动端算力、断句稳定性与 iOS 内存机制，**Glose** 将 Apple 原生引擎与 **NVIDIA Nemotron**、**腾讯混元 Hy-MT**、**阿里 Qwen** 等端侧大模型深度融合，让手机和平板变成专注高效的同声传译与私密会议工作站。

> **寻找 Mac 桌面版？** 欢迎了解跨平台姐妹项目 [**Meeting Me（macOS）**](https://github.com/Zonghang-FU/Meeting-Me)——主打原生桌面隐身浮窗、系统音频实时翻译与本地知识库（RAG）。

---

## 2.1 新功能

- 支持 Apple 智能：在支持的设备上直接用于 AI 翻译、问答与总结，无需下载模型
- 新增 Cohere Transcribe 2.0 与 Nano 高精度语音识别模型，支持清洁转录
- 新增混合模式：Apple 语音实时出字，每句由 Cohere 模型重新识别替换，大幅降低系统压力
- 实时转录断句更准确，长句不再被切开；音频文件转录更稳定
- 自动识别语言会选择系统压力最小的已下载模型
- 新增温度监控与性能记录；下载和加载模型前会检查设备内存

## 核心功能详解

### 1. 实时语音与设备系统声音捕获
- **双音源支持**：不仅支持开启人声突出模式采集麦克风周围发言，还通过 **`Glose Audio`（ReplayKit 广播扩展）** 直接捕获设备上播放的视频、公开课、播客与线上会议系统音频。
- **全场景语音输入**：实时字幕、独立文本翻译页与 AI 助手输入框均内置快捷语音输入。
- **完整 11 种界面语言**：完整适配简体中文、繁体中文、英语、法语、阿拉伯语（完整 RTL 镜像）、日语、韩语、德语、西班牙语、意大利语与葡萄牙语。

### 2. 电影字幕模式 & iPad 多任务工作台
- **物理外挂字幕板**：把 iPhone 横置在笔记本电脑前，或把 iPad 放在客厅茶几电视前，一键切换黑底白字 / 白底黑字高对比主题、字号与原文隐藏状态（支持手动横屏与陀螺仪自适应旋转）。
- **iPad 3/4 + 1/4 原生分屏**：左边 3/4 看片或开会，右边 1/4 由 Glose 同步输出极简双语字幕。
- **iPad 三栏自适应布局**：大屏模式下呈现「侧边栏 + 实时转录译文 + AI 助手」三栏工作台，拖拽分栏设有安全最小宽度与比例保护，台前调度窄窗时自动优雅切换为上下分屏。

### 3. 离线会议 AI & 独立本地大模型对话
- **离线会议 AI 助手**：会议转录期间无需联网即可调用本机部署的 **Alibaba Qwen** / **Hy-MT** 提炼决策要点、待办行动项或回答上下文提问。
- **独立本地 LLM 对话与视觉识图**：未开始录音时，AI 页签直接变身独立本地大模型聊天框；选用支持视觉的 Qwen 模型后，还可拍照或相册识图问答。
- **可选自带 API 与局域网模型（BYOK）**：支持自行配置 **OpenAI、Anthropic、Gemini、DeepSeek、Groq、OpenRouter**、局域网 **Ollama** 或自定义 OpenAI 兼容服务（支持验证拉取模型列表、思考强度与推理参数调节），所有密钥仅加密保存在 Apple Keychain。

### 4. 智能档案库与事后重处理
- **外部音视频导入与系统共享**：支持从 iOS「文件」或其他 App 通过系统共享将 `MP3 / M4A / WAV / MP4` 或语音备忘录直接发送到 Glose 进行本地离线转录。
- **管理与随时更换模型重译**：按日期分组、搜索、星标收藏、标题点击重命名、批量清理、导出原文/译文/音频，并支持在详情页切换更精确的模型重新转录或重新翻译。

---

## 底层工程优化：语音管线与本地 LLM

在手机端同时跑流式语音识别与十亿级参数大模型，极易出现“半句截断导致误翻”、“频繁推理卡顿发热”或“切后台被系统杀进程”。Glose 在底层做了专门针对性的工程打磨：

### 语音识别与句界缝合优化
- **ANE 神经引擎 + 原生混合识别**：通过 [FluidAudio](https://github.com/FluidInference/FluidAudio) 在 Apple 神经引擎（ANE）运行 **NVIDIA Nemotron 3.5**，并与 **Apple 语音**互补；选择 Nemotron 时自动触发后台预加载与进度提示，等待期间可一键秒切 Apple 语音不卡流程。
- **降噪模式与静默断句**：麦克风支持 `voiceChat` 语音突出降噪，并提供可调的静默超时断句，避免长停顿一直悬空不落盘。
- **流式句界缝合（`NLTokenizer` + 启发式兜底）**：结合系统 `NaturalLanguage.NLTokenizer(unit: .sentence)`、英文/法文常见缩写保护、短碎片合并（`< 20` 字符自动粘连）与可调节的无标点长句切分阈值（超过阈值按逗号/分号温和切分，保住语意完整）。
- **零跳变单调字幕排版**：已定稿句子锁定译文不再反复重翻闪烁；待译文本提供轻量预览（显示原文时仅保留最新单词简略预览，避免频繁折行引起整屏文字上下跳动）。

### 端侧 LLM 与 iOS 内存守护
- **进程内 Metal GPU 推理（`llama.cpp`）**：通过 `LlamaBridge` 在端侧 Metal GPU 直接加载运行 **腾讯 Hy-MT3 1.8B**（专注 102 语种高精度翻译）与 **阿里 Qwen3.5-2B / 0.8B**（翻译、会议问答与视觉多模态）。
- **双节奏翻译策略**：默认提供流畅翻译，也可在设置开启「**仅翻译已断句文本**」——等句子成型后再触发 GPU 推理，显著减少高频请求引起的卡顿与发热。
- **主动内存看门狗与后台保活**：实时监控内存占用与压力等级；切入后台时自动安全卸载本地 GPU 模型权重，并将实时翻译无缝切换给系统 Apple 翻译，从根本上防止被 iOS Jetsam 杀后台；在开启实时本地翻译的同时，AI 助手自动锁定使用同一本地模型，避免双份大模型同时挤爆内存。
- **断点续传与 SHA-256 校验**：支持从 Hugging Face / 镜像源通过 HTTP `Range` 断点续传、未完成模型管理与完整的 **SHA-256** 完整性校验（含视觉 `mmproj` 权重）。

---

## 真机原生界面一览（iOS & iPadOS）

### 物理双语字幕板 & 离线端侧工作台

<p align="center">
  <img src="screenshots/zh-Hans/iphone_cinema.png" width="760" alt="iPhone 电影字幕模式" />
</p>

<table>
  <tr>
    <th width="25%">完全离线会议总结</th>
    <th width="25%">本地 Qwen 多模态助手</th>
    <th width="25%">Apple + 开源模型管理</th>
    <th width="25%">智能档案与重译导出</th>
  </tr>
  <tr>
    <td><img src="screenshots/zh-Hans/iphone_meeting.png" width="100%" alt="离线会议 AI 助手" /></td>
    <td><img src="screenshots/zh-Hans/iphone_vision.png" width="100%" alt="本地 Qwen 多轮对话" /></td>
    <td><img src="screenshots/zh-Hans/iphone_models.png" width="100%" alt="端侧模型设置" /></td>
    <td><img src="screenshots/zh-Hans/iphone_archive.png" width="100%" alt="档案详情与重译" /></td>
  </tr>
</table>

### 专为 iPad 多任务与大屏分栏打磨

<table>
  <tr>
    <th width="50%">iPad 左右分栏实时会议 AI 工作台</th>
    <th width="50%">iPad 档案库、音频导入与星标整理</th>
  </tr>
  <tr>
    <td><img src="screenshots/zh-Hans/ipad_meeting.png" width="100%" alt="iPad 分栏会议助手" /></td>
    <td><img src="screenshots/zh-Hans/ipad_archive.png" width="100%" alt="iPad 档案库" /></td>
  </tr>
</table>

---

## 姐妹项目：Meeting Me（macOS）

**Glose** 与 [**Meeting Me**](https://github.com/Zonghang-FU/Meeting-Me) 共享同一套句界缝合、低延迟实时双语翻译架构，并针对移动与桌面体验各自精雕细琢：

| 对比维度 | Glose（iPhone / iPad） | Meeting Me（macOS） |
| --- | --- | --- |
| 适用设备 | iPhone & iPad（本地大模型建议 8 GB+ 内存） | Apple Silicon Mac |
| 语音识别 | Apple 语音 · **NVIDIA Nemotron** | Apple 语音 · **NVIDIA Nemotron** · Qwen ASR |
| 翻译引擎 | Apple 翻译 · **腾讯 Hy-MT** · **阿里 Qwen** · 自有 API | Apple 翻译 · **Hy-MT** · Ollama / llama-server · 在线 API |
| 特色体验 | **电影物理字幕板** · **iPad 3/4+1/4 分屏** · **Qwen 视觉** | **隐身浮窗模式** · **本地 RAG 知识库** · 桌面会议辅助 |
| 开源协议 | GPL-3.0 License | GitHub 开源 |

---

## 本地编译运行

```bash
git clone https://github.com/Zonghang-FU/Glose.git
cd Glose
swift test --package-path Packages/TranslateCore
```

使用 **Xcode 16+** 打开 `TranslateMe.xcodeproj`，为 `TranslateMe` 与 `TranslateMeBroadcast` 两个 Target 选择你的开发者签名团队，即可部署至 iPhone 或 iPad 真机。仓库本体不包含模型权重文件，用户可在「设置 → 本地模型」中按需下载。

---

## 致谢名单

**Zonghang FU · Made with love in Paris ❤️**

- 谨以此作致敬开源精神，感谢 **NVIDIA**、**Hugging Face**、**Alibaba Qwen 团队**、**腾讯混元开源团队** 以及 **[llama.cpp](https://github.com/ggml-org/llama.cpp)**、**[FluidAudio](https://github.com/FluidInference/FluidAudio)** 提供的强大底层技术与模型生态。
- **特别鸣谢 Xirui ZHANG**：感谢她在我熬夜修 Bug 时没有拔掉电源。
- **特别鸣谢 Ziyu WANG**：感谢他赞助了续命的 Token。
- **特别鸣谢 Li FU**：感谢他贡献了本地化需求。
- ***Stand with Jensen.***

---

## 隐私、支持与开源协议

- **隐私政策**：[PRIVACY.md](../PRIVACY.md) — 开发者不收集任何数据，无后台服务器与追踪器。
- **使用支持与反馈**：[SUPPORT.md](../SUPPORT.md) · [GitHub Issues](https://github.com/Zonghang-FU/Glose/issues) · 联系邮箱：`infra-13paper@icloud.com`
- **开源协议**：本项目本体采用 [**GPL-3.0 License**](../LICENSE) 开源，第三方组件与可选下载模型各自遵守对应原始开源协议。
