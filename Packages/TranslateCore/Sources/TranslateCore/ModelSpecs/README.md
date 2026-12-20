# 模型配置单（ModelSpecs）

每个模型一份 JSON，应用运行时读取。新增模型 = 新增一份配置单 + 实现对应引擎（语音：`NonStreamingSpeechModel` 或流式引擎；LLM：llama.cpp 模型），再把 `key` 加进 `ASREngine` / `LocalAIModelID`。

## 字段

| 字段 | 用途 |
| --- | --- |
| `id` | 稳定 id；加载时间、首次编译状态按它保存，不要改 |
| `key` | 对应 `ASREngine` / `LocalAIModelID` 的 rawValue |
| `kind` | `speech` 语音模型 / `llm` 大模型 |
| `title` | 显示名（`zh` 是本地化键） |
| `settingsName` | 设置页「本地模型」里的行标题 |
| `runtime` / `compute` | 运行时与计算单元：`system` / `ane` / `gpu` / `cpu`。`gpu` = 只能前台、与本地 AI 互斥 |
| `pressure` | 系统压力：`light` 绿 / `medium` 橙 / `high` 红 / `veryHigh` 深红；「自动识别语言」选压力最小的已下载模型 |
| `minMemoryGB` | 建议最低设备内存（GB），目前都是 8；低于它时下载前弹窗提醒（`DownloadGate.confirm(spec:)`）。新模型照填 |
| `compileKind` | 首次编译提示的分类（每个运行时各自缓存编译结果） |
| `alternativeBuild` | 备选构建：放在「其他模型」，下载后才出现在选择器里 |
| `intro` / `restriction` | 介绍与深红色限制说明（`zh` 为本地化键；带 `key` 时走模型描述表 `modelText`）。改动后要跑 `Scripts/l10n/extract.py` 并补翻译 |
| `download` | `sizeLabel` 下载大小；`manifest` 文件清单（`Speech/<name>.json`） |
| `excludesWhileRunning` | 运行时禁用的功能：`local-ai`、`apple-intelligence` |
| `speech.streaming` | 流式（Apple、Nemotron）或整句模型（走 `NonStreamingASR`） |
| `speech.languages` | 支持的基础语言代码；`null` = 系统列表（Apple） |
| `speech.autoLanguage` | 能否自动识别语言 |
| `speech.wordTimestamps` | 有词级时间戳：实时转录按词确认（LocalAgreement） |
| `speech.background` | 能否后台运行 |
| `speech.fileTranscription` | 能否转录音频文件 |
| `speech.hybridRefiner` | 能否在混合模式里替换整句 |
| `speech.cleanTranscript` | 有清洁转录（去掉语气词、重复、说错重来）；打开「清洁转录」后整句模型按此输出 |
| `speech.live` | 实时节奏：首次预览、预览间隔、冷却（毫秒） |
| `llm.*` | 翻译 / 问答 / 视觉 / 建议 8 GB 内存 |
| `doc` | 开发说明：作用、开启方式、支持什么、配合功能（不在应用里显示） |

## 加载保护

任何模型（语音、AI）连续两次加载失败后不再加载，并弹窗提示设备可能无法支持（`ModelLoadFailures`，由 `ModelLoadRun` 和本地 AI 加载调用）。加载中应用被系统杀掉（例如内存不足）也算一次失败。重新选择该模型、重新下载或删除后清零。

## 模式（不是模型）

- **混合模式**：所有非流式模型（`hybridRefiner` 为真：Transcribe 2.0 Nano、2.0、2.0 · MLX）都可以打开。选择这类模型后，如果该语言的 Apple 语音包已安装，设置里出现「混合模式」开关：Apple 语音流式出字，每句结束后用所选模型只把这一句重新识别一次并替换。在保持实时转录相对准确的前提下大幅降低系统负担，最终转录结果和单独使用该模型相同。顶部模型名前显示「Hyper」。2B 在后台时由 Apple 接手；严重过热时不替换（只用 Apple）。打开「清洁转录」时，替换的文字去掉语气词和重复。
- **自动识别语言**：所选引擎 `autoLanguage` 为真时直接使用（混合模式需要具体语言，选自动识别时模型单独运行）；Apple 语音下，从已下载的 `autoLanguage` 模型里选 `pressure` 最小的。没有这样的模型时不提供该选项。
