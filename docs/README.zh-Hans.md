<div align="center">

<img src="screenshots/app_icon.png" width="116" height="116" alt="Glose 应用图标" />

# Glose：语音转录与同声传译

### 专为 iPhone 与 iPad 打造的端侧实时双语字幕、电影字幕板与纯离线 AI 助手

<p>
  <a href="../LICENSE"><img src="https://img.shields.io/badge/License-MIT-057D66.svg?style=flat-square" alt="MIT 开源协议" /></a>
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

**Glose** 把你的 iPhone 和 iPad 变成随身携带的端侧实时语音转录器、双语外挂字幕板与完全离线的会议 AI 助手——**无需注册账号、无任何内购订阅、零数据追踪**，即使完全断网依然丝滑运转。

无论你是在看无字幕外语电影、捕捉网课与播客的系统声音、在保密会议中离线总结纪要，还是对着巴黎小馆的法文菜单拍张照让本地大模型识别翻译，所有声音、文字和画面都只留在你自己的设备里。

> **寻找 Mac 桌面版？** 欢迎了解跨平台姐妹项目 [**Meeting Me（macOS）**](https://github.com/Zonghang-FU/Meeting-Me)——主打原生桌面隐身辅助、系统音频实时翻译与本地知识库（RAG）。

---

## 核心亮点

- **麦克风与系统声音全场景捕获**：不仅能听懂身边发言，还能通过 `Glose Audio` 广播扩展直接采集设备正在播放的视频、播客或线上会议声音。
- **独特的「电影字幕模式」**：把 iPhone 横置在电脑屏幕前，或把 iPad 放在客厅电视茶几前，秒变高对比度物理双语字幕板；在 iPad 上还支持 **3/4 看片 + 1/4 字幕** 原生分屏，字体大小与黑白主题随时切换。
- **灵动岛实时字幕**：切到视频 App 或其他应用时，译文继续直接在顶部灵动岛和锁屏界面流畅滚动呈现。
- **离线会议 AI 与视觉识图**：转录期间随时提问梳理会议决策与待办；未转录时，AI 助手直接变身独立的本机大模型对话窗口，支持通过 **Qwen** 视觉模型拍照 OCR 翻译菜单、课件与路牌。
- **Apple 原生 + 端侧开源模型双引擎**：开箱即可使用 **Apple 语音 / Apple 翻译**；也可按需在设备端下载经过端侧优化的 **NVIDIA Nemotron**、**腾讯混元 Hy-MT** 与 **阿里 Qwen** 模型。
- **彻底的隐私安全**：除你主动配置自有 API Key（OpenAI / Anthropic / Gemini / DeepSeek / Groq / OpenRouter / 局域网 Ollama 等，密钥仅存于 Apple Keychain）外，应用本身不设任何开发者服务器，绝不外传任何记录。

---

## 真机原生界面一览（iOS & iPadOS）

### 物理双语字幕板 & 离线端侧工作台

<p align="center">
  <img src="screenshots/zh-Hans/iphone_cinema.png" width="760" alt="iPhone 电影字幕模式" />
</p>

<table>
  <tr>
    <th width="25%">完全离线会议总结</th>
    <th width="25%">本地 Qwen 拍照识图</th>
    <th width="25%">Apple + 开源模型管理</th>
    <th width="25%">智能档案与重译导出</th>
  </tr>
  <tr>
    <td><img src="screenshots/zh-Hans/iphone_meeting.png" width="100%" alt="离线会议 AI 助手" /></td>
    <td><img src="screenshots/zh-Hans/iphone_vision.png" width="100%" alt="视觉 OCR 翻译" /></td>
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
| 翻译引擎 | Apple 翻译 · **腾讯 Hy-MT** · **Qwen** · 自有 API | Apple 翻译 · **Hy-MT** · Ollama / llama-server · 在线 API |
| 特色体验 | **电影物理字幕板** · **iPad 3/4+1/4 分屏** · **灵动岛** · **视觉 OCR** | **隐身浮窗模式** · **本地 RAG 知识库** · 桌面会议辅助 |
| 开源协议 | MIT License | GitHub 开源 |

---

## 本地编译运行

```bash
git clone https://github.com/Zonghang-FU/Glose.git
cd Glose
swift test --package-path Packages/TranslateCore
```

使用 **Xcode 16+** 打开 `TranslateMe.xcodeproj`，为 `TranslateMe`、`TranslateMeBroadcast` 与 `TranslateMeLiveActivity` 三个 Target 选择你的开发者签名团队，即可部署至 iPhone 或 iPad 真机。仓库本体不包含模型权重文件，用户可在「设置 → 本地模型」中按需从 Hugging Face（或镜像源）下载。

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
- **开源协议**：本项目本体采用 [**MIT License**](../LICENSE) 开源（兼容 Apple App Store 分发），第三方组件与可选下载模型各自遵守对应原始开源协议。
