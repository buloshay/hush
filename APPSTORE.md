# Hush · 声屿 — App Store Connect 终版提审与元数据全案

> **适用版本**：v1.0.0（Build 1） · Universal（iPhone / iPad / Mac Catalyst / Apple Watch） · 隐私分级：**不收集数据（Data Not Collected）**
> 本文档已完成至第 23 步全功能与全合规终核，可直接用于 App Store Connect（iOS / iPadOS / macOS / watchOS）填报、商店页面本地化、屏幕截图制作与人工审核沟通。

---

## 一、双语商店核心元数据（`zh-Hans` + `en`）

### 1. App 名称（App Name）
| 语种 | 正式名称 |
| :--- | :--- |
| **简体中文 (`zh-Hans`)** | `Hush · 声屿` |
| **English (`en-US`)** | `Hush: Procedural Soundscape` |

### 2. 副标题（Subtitle，严格 ≤ 30 字符）
| 语种 | 填写文案 | 字符数校验 |
| :--- | :--- | :--- |
| **简体中文 (`zh-Hans`)** | `纯程序化声景混音、专注仪盘与零素材助眠工作室` | 22 字符（≤ 30） |
| **English (`en-US`)** | `Procedural Focus, Sleep & Calm` | 30 字符（≤ 30） |

### 3. 宣传文本（Promotional Text，严格 ≤ 170 字符）
- **简体中文 (`zh-Hans`)**（145 字符 ≤ 170）：
  > 零版权音频素材，23 路声学引擎实时编织夜雨、海浪与声浴频率。集成 3 段 EQ/混响工作室、每日电台、程序化节拍器、四季内容包、双语夜读故事、共创市场分享码、专注成长评级、4 页矢量年报、iCloud/SHA-256 备份与 Apple Watch 伴侣——无账号、零追踪，全程本地运行。
- **English (`en-US`)**（167 字符 ≤ 170）：
  > 100% procedural audio—zero loops. Mix 23 soundscapes with EQ/reverb DSP, daily radio, sound bath, metronome, 24 stories, seasonal packs, Watch companion & vector PDFs.

### 4. 关键词（Keywords，严格 ≤ 100 字符，英文逗号分隔）
| 语种 | 关键词串 | 字符数校验 |
| :--- | :--- | :--- |
| **简体中文 (`zh-Hans`)** | `白噪音,专注,助眠,睡眠,番茄钟,冥想,声景,雨声,自然音,节拍器,颂钵,双耳节拍,健康正念,效率工具,时间管理,睡前故事,学习陪伴,减压放松,离线纯本地,程序化音频,灵动岛` | 87 字符（≤ 100） |
| **English (`en-US`)** | `white noise,focus timer,sleep,pomodoro,soundscape,rain,binaural,metronome,mindful,meditation,ambient` | 100 字符（≤ 100） |

---

## 二、应用完整描述（Description · 覆盖全 22 步核心能力）

### 简体中文 (`zh-Hans`)

```text
「Hush · 声屿」是一座跨越 iPhone、iPad、Mac 与 Apple Watch 的纯程序化声学专注与助眠工作室。
没有社交信息流、没有登录注册弹窗、也没有循环十秒便生腻的预录采样——每一滴夜雨、阵风、炉火与共鸣调音叉，均由 Swift 实时 DSP 物理数学模型在你的设备上离线编织。

【100% 纯程序化声学合成 · 23 路独立声源】
- 全自研无素材声源库：白噪音、粉红噪音、深棕噪音、夜雨、海浪、山风、篝火、风铃、远雷、清晨鸟鸣、夏夜虫鸣、山间溪流、午后咖啡馆、蒸汽火车、万米机舱、复古时钟、安心心跳、深空长音、颂钵冥想、Delta/Theta/Alpha/Beta 双耳节拍器，以及 432/440/528Hz 声浴调音叉套组、非谐泛音颂钵干涉层与水晶共振垫。
- 声层混音与 DSP 链：每路声源支持独立开关、音量、立体声像与明暗滤波，搭载每通道 3 段参量 EQ、动态压缩噪声门、ITD/ILD 双耳空间化与全局 Schroeder 混响；主总线内置隔直与软拐点限幅，多轨叠加温润不破音。
- 声音设计工作室 & 离屏母带导出：自由微调各声源 4 维发声宏参数保存为「自定义声音」，亦可将自建声景通过独立 `AVAudioEngine` 离线通道无损渲染为 `.wav` / `.m4a` 音频导出保存。

【日常节奏 × 身心疗愈全场景矩阵】
- 专注番茄仪盘 & 睡眠淡出：支持 1–180 分钟自由或预设计时、三阶段疗愈声浴（调音 → 渐进声浴 → 收束）、多维渐弱睡眠定时器，与 4-7-8 / 箱式呼吸 / 共振节律视觉指导。
- 每日混音电台 & 声浴调音：以公历日期确定性种子每日编排 24 小时交叉淡入淡出声景电台与原创 DJ 导语，并支持按心情场景即时定制专属电台。
- 程序化节拍器与节奏训练：30–308 BPM 全拍号（2/4 至 12/8）与多档细分、Tap Tempo 测速、渐进/金字塔变速及 8 套跟练课程（可选本地麦克风敲击识别或无权限按键模式）。
- 5 模实时 FFT 声学可视化：无锁环形缓冲搭配手写 Radix-2 FFT，实时呈献频谱柱、立体声示波与相位、360° 径向频谱、谐波绸带与声场粒子。

【数据驱动双语内容生态 × 四季流转】
- 开箱即用大容量原创库：28 套精选声景预设、9 套共 72 日多日疗愈计划、24 部中英原创睡前文学故事与渐进身体扫描脚本，以及春「谷雨苔径」夏「夏夜萤河」秋「红叶风谣」冬「初雪围炉」四季限定合集与 33+4 枚收集成就。
- 声景共创市场与分享码：内置 5 大专题 16 套精选共创作品；任意自建声景含 DSP 与 Remix 署名链可一键编码为紧凑安全的 `HUSH1-` 分享码离线互传还原。
- 探索中心 & 帮助中心：支持情境、时长与 23 路声源多维过滤，并内置 7 大分类 28 篇带矢量示意图的双语离线图文指南。

【专注评分、成长体系与年度报告】
- 专注评分与十阶称号：基于完成度、连胜、时长弹性与探索度的 0–100 四维模型，配合周目标三环进度、确定性周报洞察与 10 阶矢量段位徽章。
- Core Graphics 矢量 PDF 报告：一键生成 3 页专注周/月报及 5 幕沉浸式「年度回顾」搭配 4 页可检索矢量 PDF 年报，直接分享、保存或打印。

【四端生态、四套工艺主题与绝对隐私】
- 深度跨端协作：iPad 台前调度多窗口、`NavigationSplitView` 三栏拖拽与 36 项外接键盘快捷键；Mac Catalyst 原生 8 栏菜单条、`NSSavePanel`、拖拽 `.hushbackup` 恢复与媒体键；Apple Watch 独立/遥控伴侣、表冠调音与表盘复杂功能；iOS 桌面/锁屏小组件、灵动岛与 Siri 快捷指令。
- 四套高定多态视觉主题：「夜幕声屿」「晨雾微光」「苔原森林」「水墨留白」配套备选主屏图标与中英双语零重启瞬切。
- 本地安全、健康与透明商业化：SHA-256 校验可移植 `.hushbackup` 全量备份与个人 iCloud 文稿支持；可选 Apple HealthKit（正念分钟数与卧床休息本机读写）；提供一次性买断创作者扩展包或 Sanctuary 年度支持计划（含 7 天免费试用）。零账号、零服务器、零第三方 SDK，全部音频与记录始终留在你的身边。
```

### English (`en-US`)

```text
Hush is an offline-first procedural sound studio for deep focus, calm rituals, and restful sleep across iPhone, iPad, Mac, and Apple Watch.
No social feeds, no sign-in walls, and no repetitive looped recordings—all 23 ambient voices, binaural beats, and tuning forks are synthesized live on-device via Swift DSP.

- 23 Procedural Synthesizers & DSP Studio: White/pink/brown noise, rain, waves, wind, campfire, wind chimes, thunder, morning birds, crickets, brook stream, cafe, steam train, airplane cabin, clock, heartbeat, deep space drone, singing bowl, binaural beats, and 432/440/528Hz Sound Bath harmonics—shaped with per-channel 3-band EQ, dynamics, ITD/ILD spatializer, Schroeder reverb, custom sound macros, and offline WAV/M4A export.
- Daily Mix Radio, Sound Bath & Metronome: Deterministic 24-hour crossfading radio + custom mood playlists, 3-phase Sound Bath rituals, and a 30–308 BPM procedural metronome with 8 rhythm drills (optional local-only microphone onset timing or button-tap fallback) plus a 5-mode real-time Radix-2 FFT visualizer.
- Curated Bilingual Library & Seasonal Packs: 28 built-in soundscapes, 4 Seasonal Collections (Spring, Summer, Autumn, Winter), 24 original bedtime stories & relaxation scripts, 9 multi-day healing programs, 33 core + 4 seasonal achievements, and a 28-guide illustrated In-App Help Center.
- Co-Creation Market & Focus Growth: Browse 16 curated multi-layer mixes, share or remix complete DSP recipes via offline `HUSH1-` share codes, track Focus Score (0–100), 10 Growth Rank tiers, Weekly Goals, Ceremonial Year in Review, and searchable 3-page & 4-page Core Graphics vector PDF reports.
- True 4-Platform Ecosystem & Zero-Tracking Privacy: 4 bespoke themes with alternate icons, bilingual English/Chinese switching, iPad multi-window & 36 keyboard shortcuts, Mac 8-menu Catalyst bar, Apple Watch companion & complications, Widgets, Live Activities, Siri Shortcuts, SHA-256 `.hushbackup` exports, optional on-device Apple HealthKit sync, and StoreKit 2 unlock options—zero accounts, zero servers, and zero third-party SDKs.
```

---

## 三、分类、年龄分级与商业化复核

| App Store Connect 字段 | 终审配置 | 合规依据 |
| :--- | :--- | :--- |
| **主类别（Primary Category）** | **效率（Productivity）** | 专注番茄仪盘、周目标管理、专注评分与效率周/年报为核心工作流 |
| **次类别（Secondary Category）** | **健康健美（Health & Fitness）** | 睡眠渐弱定时、呼吸引导、声浴调音、睡前故事与 Apple HealthKit 正念/睡眠整合 |
| **年龄分级（Age Rating）** | **4+** | 无暴力、成人、赌博、UGC 社交联网互动或内置开放浏览器 |
| **商业化（StoreKit 2）** | **免费下载 + 应用内购买** | ① `com.hush.creator.lifetime`（Non-Consumable，`$9.99` 一次性买断，兼容家庭共享与恢复购买）<br>② `com.hush.sanctuary.annual`（Auto-Renewable Subscription，`$4.99 / 年`，含 **7 天免费试用**） |
| **系统平台覆盖** | **iPhone · iPad · Mac Catalyst · Apple Watch** | 均源自同一 XcodeGen 工程 `v1.0.0 (Build 1)` |

---

## 四、App 隐私声明终核与审核备注

### 1. App 隐私（App Privacy）填写终核
- **终核结论**：**「不收集数据（Data Not Collected）」**。
- **三方严格一致校验（`Info.plist` + [PrivacyPolicyView.swift](file:///Users/xia/mobile_project/hush/Hush/Features/Profile/Presentation/Settings/PrivacyPolicyView.swift) + [APPSTORE.md](file:///Users/xia/mobile_project/hush/APPSTORE.md)）**：
  1. **无账号与零服务端**：无登录、无云端后端 API，全部音频（23 路合成器与 4 路节拍器音色）及 PDF 渲染完全本机运算。
  2. **零第三方 SDK**：`project.yml` 无 Swift Package Manager / CocoaPods / Carthage 第三方库，无广告 IDFA、崩溃统计或分析埋点 SDK。
  3. **HealthKit 口径一致**：仅在用户主动授权后读写本地 Apple Health 的 `.mindfulSession` 与 `.sleepAnalysis(.inBed)`，用于统计页汇总与打卡补录，数据绝不离开设备或上传至开发者（在 App Privacy 申报指南中，开发者不可访问、纯设备端保留在 Apple Health 的可选读取/写入不构成开发者收集用户数据；若苹果问卷询问第三方/开发者侧收集均选「否」）。
  4. **麦克风瞬态识别口径一致**：`NSMicrophoneUsageDescription` 仅用于「节拍器 · 节奏跟练评分」实时比对瞬态敲击峰值偏差，**不创建音频文件、不录制人声、不保存波形、不联网**；拒绝权限时自动无感切换为屏幕按键敲击完成全部 8 套课程。
  5. **个人数据便携与备份**：所有自定义配置、会话历史、成长与共创记录存储于 SwiftData / `UserDefaults` / 本机 App Groups（`group.com.hush.soundscape`）或用户自选 iCloud 文稿目录，并支持带 SHA-256 校验的 `.hushbackup` 导出及不可逆本地清除。

### 2. App Review 审核备注（App Review Notes）可直接粘贴模板

```text
Dear App Review Team,

1. No Account Required:
All features work immediately on launch without login, registration, or demo credentials.

2. 100% Procedural Audio & Background Playback (UIBackgroundModes: audio):
All 23 ambient sound sources, binaural beats, sound bath tuning forks, and metronome voices are synthesized in real time on-device using AVAudioEngine + AVAudioSourceNode. No pre-recorded copyrighted audio loops or remote media streams are used. Background audio enables lock-screen ambient mixing and smooth fade-out timers.

3. Permissions:
- HealthKit (Optional): Reads monthly Mindful/In-Bed totals and writes Mindful Session / Sleep In-Bed entries on-device upon explicit user opt-in.
- Microphone (Optional): Used solely during Metronome Rhythm Training to measure local transient clap/tap timing offset. No audio is recorded, saved, or transmitted; denying permission gracefully uses on-screen tap drills instead.
- No third-party SDKs, ads, or analytics are included.

4. StoreKit 2 In-App Purchases:
Included sandbox products in HushStoreKit.storekit:
- Non-Consumable: com.hush.creator.lifetime ($9.99)
- Annual Subscription: com.hush.sanctuary.annual ($4.99/year with 7-day free trial)
Includes a clearly accessible "Restore Purchases" action in the Paywall and Settings.

5. Multi-Platform Capabilities:
Supports iPhone, iPad (Split View / Stage Manager / multi-window / 36 keyboard shortcuts), Mac Catalyst (8-menu bar, NSSavePanel, drag-and-drop .hushbackup restore), Apple Watch companion (offline sound playback, focus/sleep/breathing coaching, complications), Widgets, Lock Screen widgets, Live Activities, and Siri App Intents.
```

---

## 五、全四端商店截图规划

> 建议尺寸：**iPhone 6.9"（1320 × 2868 / 1290 × 2796）**、**iPad Pro 13"（2064 × 2752）**、**Mac（2880 × 1800）**、**Apple Watch（416 × 496）**。文字对比度随主视觉深海玄武岩或宣纸浅色主题成套统一。

### A. iPhone 主序列（10 张）
| 序号 | 对应模块 / 页面 | 画面重点配置 | 中文主标题 / 副标题 | English Headline / Subheadline |
| :---: | :--- | :--- | :--- | :--- |
| **01** | **声景工作室 · 混音台** | 开启「夜雨」「远雷」「深棕噪音」，展示实时 Canvas 雨丝动效与 5 模 FFT 频谱预览 | **零素材实时声景合成** / 23 路纯程序化声源自由编织 | **23 Procedural Sound Layers** / Zero loops, crafted live on-device |
| **02** | **DSP 调音链 & 声音工作室** | 展示通道 3 段参量 EQ 曲线、Schroeder 混响推子、声音设计宏参数旋钮与 WAV/M4A 导出 | **掌上声学 DSP 工作室** / 参量均衡、双耳空间化与母带导出 | **Full DSP & Sound Design Lab** / 3-band EQ, spatializer & WAV export |
| **03** | **沉浸专注仪盘 & 声浴疗愈** | 25:00 计时中并切换展示 528Hz 声浴三阶段仪盘与折叠快捷微调卡 | **声学仪盘与调音声浴** / 番茄专注、柔和淡出与频率共振 | **Focus Dial & Sound Bath** / 432/528Hz tuning & smooth fade-out |
| **04** | **每日混音电台 & 节拍器** | 同屏展示每日电台 DJ 导语卡与 120 BPM 4/4 程序化木鱼/机械节拍器工作台 | **每日电台 × 程序化节拍** / 24 小时交叉淡入与节奏训练 | **Daily Radio & Metronome** / 24h auto-mix & 30–308 BPM drills |
| **05** | **探索中心 · 四季与夜读故事** | 展示「今日应季推荐」春/夏/秋/冬合集卡片与全屏夜读睡前故事排版 | **四季声屿与文学夜读** / 24 部双语故事与应季限定合集 | **Seasonal Packs & Bedtime Tales** / 24 bilingual stories & 4 seasons |
| **06** | **声景共创市场与分享码** | 展示 16 套精选共创作品列表及 `HUSH1-` 二维码/分享码弹窗 | **声景共创与离线分享码** / 一键试听导入、Remix 署名流转 | **Co-Creation & Share Codes** / Remix & share full DSP recipes |
| **07** | **专注评分、成长称号与成就** | 展示 0–100 专注评分仪表盘、Lv.7 段位徽章与每周目标三环进度 | **专注评分与十阶成长之路** / 量化每日心流，收集 37 枚精工徽章 | **Focus Score & Growth Ranks** / 10 tiers, weekly rings & badges |
| **08** | **年度回顾 & 矢量 PDF 报告** | 展示五幕式「年度关键词人格」卡片与 Core Graphics 4 页高清 PDF 预览 | **仪式感年度回顾与矢量周报** / 一键输出高清 PDF 档案留存分享 | **Year in Review & Vector PDFs** / Searchable 4-page annual & weekly reports |
| **09** | **四套高定多态视觉主题** | 四宫格拼图同时展示「夜幕声屿」「晨雾微光」「苔原森林」「水墨留白」切换效果 | **四套主题与中英双语瞬切** / 从工业暗室到水墨留白的工艺细节 | **Four Bespoke Visual Themes** / Instant switching & bilingual UI |
| **10** | **系统生态与帮助中心** | 展示桌面/锁屏小组件、展开态灵动岛、28 篇示意图帮助中心与 SHA-256 备份页 | **全系统融入与纯本地隐私** / 灵动岛、HealthKit 与 .hushbackup 备份 | **System-Wide & Private by Design** / Live Activities, HealthKit & SHA-256 backup |

### B. iPad / Mac / Apple Watch 补充序列
| 平台 | 张数 | 核心画面呈现 |
| :--- | :---: | :--- |
| **iPad** | **3 张** | ① 三栏 `NavigationSplitView` + 声景拖拽合层；② 全屏 5 模 Radix-2 FFT 声波可视化与双栏 A/B 对比；③ 台前调度多窗口并行工作室与 `⌘` 快捷键速查表 |
| **Mac Catalyst** | **3 张** | ① 完整桌面大窗混音控制台搭配 8 栏原生 macOS 菜单条与级联菜单；② 原生 `NSSavePanel` 导出 WAV 母带与拖放 `.hushbackup` 恢复窗口；③ 专注/年报 PDF 双栏预览与媒体键控制 |
| **Apple Watch** | **3 张** | ① 今日概览与应季横幅；② 表冠调音独立发声白噪音 & 呼吸引导触觉节拍；③ 专注/睡眠遥控仪表盘与手表表盘复杂功能（Circular / Rectangular / Corner） |
