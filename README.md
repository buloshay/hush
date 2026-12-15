# Hush · 声屿

> 全四端跨平台纯程序化专注声景、身心疗愈与声学工作室（Swift 6 + SwiftUI · iOS 17 / iPadOS 17 / macOS 14 Catalyst / watchOS 10 · 零第三方依赖 · 零服务端收集 · **385 个 Swift 文件 / 96,316 行代码**）

---

## 一、产品定位与核心工程铁律

**Hush · 声屿**（`v1.0.0`, Build `1`）将实时数字信号处理（DSP）、专注流工具、睡眠陪伴、节奏训练与系统级苹果生态集成于一套纯自研、零预录版权素材的代码库中：

1. **100% 纯程序化声学合成（零版权素材）**：主引擎内置 **23 路独立声源合成器**（基础 20 路自然/环境/脑波双耳声源 + 3 路声浴调音叉/非谐泛音颂钵干涉/水晶共振垫）及 **4 路节拍器物理/木鱼/电子/铃铛合成策略**，基于 `AVAudioEngine` + `AVAudioSourceNode` 实时演算，零预录音频、零联网媒体流。
2. **零第三方依赖与绝对隐私（「不收集数据」）**：全工程零 SPM/CocoaPods 外部库；无账号、无后端服务器、无追踪 SDK；可选 Apple HealthKit、本地麦克风瞬态敲击检测（含无权限按键兜底）与 iCloud Documents 均受控留在用户个人设备及系统容器，支持 SHA-256 防篡改 `.hushbackup` 全量移植。
3. **Swift 6 严格并发 + 六大设计原则 + 设计模式**：全工程启用 `SWIFT_STRICT_CONCURRENCY = complete`，坚持 **SRP / OCP / LSP / ISP / DIP / LoD** 与中文 `///` 文档注释覆盖，以 **抽象工厂（四套完整主题多态控件）+ 策略模式（声源/节拍/材质）+ 状态模式（音频/专注/呼吸/声浴）+ 观察者模式（`AsyncDomainEventBus`）+ 装饰器模式（面板肌理与辉光）+ 命令模式（36 项全端快捷键与菜单栏中心）** 组织核心模块。

---

## 二、全架构总览与 Target 关系图

### 1. 四端 Target 与扩展嵌入式依赖图（源自 [project.yml](file:///Users/xia/mobile_project/hush/project.yml)）

```mermaid
flowchart TB
    subgraph Universal["主应用（iPhone / iPad / Mac Catalyst）"]
        Hush["Hush App\ncom.hush.soundscape (.mac)\n302 files / 73,882 LOC"]
    end

    subgraph Shared["跨平台共享纯 Swift 内核"]
        HS["HushShared\n(WidgetSnapshot / AppGroups / LiveActivityAttrs)\n7 files / 917 LOC"]
        HWS["HushWatchShared\n(RemoteCommandEnvelope / WatchPreset)\n4 files / 1,090 LOC"]
    end

    subgraph iOSExtensions["iOS / iPadOS 嵌入式扩展"]
        HW["HushWidgets (.appex)\n桌面/锁屏小组件\n6 files / 1,103 LOC"]
        HLA["HushLiveActivity (.appex)\n灵动岛/锁屏实时活动\n2 files / 253 LOC"]
    end

    subgraph WatchFamily["watchOS 伴侣生态（嵌入 iOS 包）"]
        HWA["HushWatch App\ncom.hush.soundscape.watchkitapp\n26 files / 5,166 LOC"]
        HWW["HushWatchWidgets (.appex)\n表盘复杂功能\n3 files / 335 LOC"]
    end

    subgraph TestSuites["自动化测试体系（0 外部测试框架）"]
        HT["HushTests (iOS / iPadOS / Mac)\n232 单元测试\n31 files / 12,287 LOC"]
        HUT["HushUITests (iPhone / iPad)\n10 端到端旅程 + 启动指标\n2 files / 523 LOC"]
        HWT["HushWatchTests (watchOS)\n20 watch 单元测试\n2 files / 760 LOC"]
    end

    HS --> Hush
    HS --> HW
    HS --> HLA
    HWS --> Hush
    HWS --> HWA
    HWS --> HWW
    HW -- "embed (iOS)" --> Hush
    HLA -- "embed (iOS)" --> Hush
    HWA -- "embed (iOS)" --> Hush
    HWW -- "embed (watchOS)" --> HWA
    Hush --> HT
    Hush --> HUT
    HWA --> HWT
```

### 2. Clean Architecture 分层职责与全目录地图

```text
hush/                                                     # 总计 385 Swift 文件 / 96,316 行 Swift
├── project.yml                                           # XcodeGen 单一工程定义（Swift 6.0 / Complete Concurrency）
├── Hush.xcodeproj/                                       # `xcodegen generate` 生成工程
├── APPSTORE.md                                           # App Store Connect 终版双语元数据、隐私口径、截图与审校备注
├── README.md                                             # 本维护与交付总手册
├── Hush/                                                 # 主应用（302 files / 73,882 LOC）
│   ├── App/                                              # 启动钩子（-UITestMode）、DI 容器组装 AppContainer、AppRootView
│   ├── AudioEngine/                                      # 音频核心域：Contracts / Registry / 23 路 Synthesizers / DSP 链 / OfflineMixExporter
│   ├── Core/                                             # 核心基础设施层（Domain 模型、Protocols、SwiftData 实体与 6 仓储、Localization、AdaptiveLayout、Commands 36 项快捷键、MacCatalyst 8 栏菜单与媒体键、SystemIntegration）
│   ├── DesignSystem/                                     # 抽象主题工厂（4 套主题工厂、HushThemeRegistry、动态控件、Tokens、Decorators、质感画布）
│   ├── Resources/                                        # Info.plist、Hush/HushMac entitlements、Localizable.xcstrings (225 键)、HushStoreKit.storekit、Assets.xcassets、ContentPacks/*.json (Pack v2.2.0)
│   └── Features/                                         # 30 个垂直业务特性模块（内部严格按 Domain / Data / Infrastructure / Presentation 分层）：
│       ├── SoundscapeStudio/                             #   23 路实时混音台与预设库（含 28 套内置预设）
│       ├── SoundDesignStudio/                            #   4 维宏参数声音设计与自定义配方存储
│       ├── MixExport/                                    #   离屏渲染管线导出 WAV（32-bit Float） / M4A（AAC）
│       ├── FocusTimer/                                   #   1–180min 专注番茄仪盘 × 渐弱睡眠定时 × 合成三阶钵铃
│       ├── Breathing/                                    #   4-7-8 / 箱式 / 共振呼吸视觉 coach 与触觉脉冲
│       ├── HealingPrograms/                              #   9 套共 72 日多日声景疗愈打卡课程
│       ├── BedtimeStories/                               #   24 部双语文学睡前故事 + 放松引导脚本与全屏夜读器
│       ├── Explore/                                      #   统一探索中心（情境 / 时长 / 23 路声源多维过滤 + 应季推荐）
│       ├── Radio/                                        #   公历确定性种子 24 小时交叉淡入电台 & 手动心情歌单
│       ├── SoundBath/                                    #   432/440/528Hz 调音叉、声浴三阶段疗愈仪式状态机
│       ├── Metronome/                                    #   30–308 BPM 四音色合成节拍器、8 套跟练课程与可选麦克风瞬态判分
│       ├── Visualizer/                                   #   无锁环形缓冲 + Radix-2 FFT 实时 5 模可视化套件
│       ├── SeasonalPack/                                 #   春夏秋冬 4 套策展合集、SeasonDetector 与 4 枚季节成就
│       ├── SoundscapeCoCreation/                         #   `HUSH1-` zlib+CRC32 分享码编解码 & 16 套策展共创市场
│       ├── FocusGrowth/                                  #   FocusScoreEngine (0–100)、10 阶成长称号、周目标三环与周报洞察
│       ├── Achievements/                                 #   33 枚常规成就 + 10 阶矢量段位徽章 + 4 枚季节徽章陈列馆
│       ├── PDFReport/                                    #   Core Graphics 手写 3 页周/月矢量 PDF 专注报告 & 系统打印
│       ├── YearInReview/                                 #   5 幕年度回顾流、6 维年度人格与 4 页 Core Graphics 矢量 PDF 年报
│       ├── HelpCenter/                                   #   7 分类 × 28 篇双语矢量配图指南、相关性检索与 `?` 上下文直达
│       ├── ThemeCenter/                                  #   四套主题工坊与备选桌面图标（AppIconDawnMist / TundralMoss / InkWash）
│       ├── DataSecurity/                                 #   SHA-256 `.hushbackup` 全量导出恢复、iCloud Drive 滚存与 CSV 导出
│       ├── HealthSync/                                   #   Apple HealthKit 正念 / 卧床睡眠双向集成（UUID 去重）
│       ├── Monetization/                                 #   StoreKit 2 买断 + 7 天试用年订管理与离线权益快照
│       ├── Notifications/                                #   四大定时场景本地通知调度与安静时段
│       ├── ShareCards/                                   #   声屿静态高清里程碑长图海报生成与分享
│       ├── IPadWorkspace/                                #   iPad 三栏 `NavigationSplitView`、多窗口、A/B 对比与全屏声波
│       ├── MacGuide/                                     #   macOS 原生桌面快捷指南、媒体键适配说明与工作区辅助视图
│       ├── ContentPacks/                                 #   统一 JSON 内容包注册表、Schema v1→v2 迁移与容错验证器
│       ├── Onboarding/                                   #   沉浸式双语引导流程
│       └── Profile/                                      #   个人声屿总控台、统计曲线、双语隐私政策（PrivacyPolicyView）与设置
├── HushShared/                                           # App Groups / Widget / Live Activity 共享模型（7 files / 917 LOC）
├── HushWatchShared/                                      # Phone-Watch 协议编解码与离线补账载荷（4 files / 1,090 LOC）
├── HushWidgets/                                          # iOS 桌面与锁屏 Widget（6 files / 1,103 LOC）
├── HushLiveActivity/                                     # iOS 灵动岛与锁屏实时控制（2 files / 253 LOC）
├── HushWatch/                                            # watchOS 10+ 独立/遥控伴侣 App，64 项双语字符串（26 files / 5,166 LOC）
├── HushWatchWidgets/                                     # watchOS 表盘复杂功能（3 files / 335 LOC）
├── HushTests/                                            # iPhone / iPad / Mac Catalyst 共用单元测试（31 files / 12,287 LOC · 232 项）
├── HushUITests/                                          # iPhone / iPad 端到端旅程与冷启动测试（2 files / 523 LOC · 10 项）
└── HushWatchTests/                                       # watchOS 单元测试（2 files / 760 LOC · 20 项）
```

---

## 三、全四端功能覆盖矩阵（Platform × Feature）

| 功能域 / 能力 | iPhone (`iOS 17+`) | iPad (`iPadOS 17+`) | Mac (`Catalyst 14+`) | Apple Watch (`watchOS 10+`) |
| :--- | :---: | :---: | :---: | :---: |
| **23 路程序化实时混音 + DSP 链（EQ/压缩/空间/混响）** | 完整 | 完整 + 跨栏拖放合层 | 完整 + 菜单级联/窗口控制 | 独立腕上多预设快速混音 & 表冠调音 |
| **声音设计工作室 & 离屏 WAV/M4A 导出** | 完整 + ShareLink | 完整 + `.fileExporter` | 完整 + 原生 `NSSavePanel` | — |
| **专注番茄仪盘 / 渐弱睡眠定时 / 呼吸引导** | 完整 + 灵动岛 | 完整 + 多窗口并行 | 完整 + 媒体键 (`F7/F8/F9`) | 独立运行 + 双向遥控 + Taptic 呼吸相位 |
| **每日电台 / 声浴调音 / 节拍器训练 / FFT 可视化** | 完整 | 完整 + 全屏声波台 + A/B 对比 | 完整 + 36 项快捷键 | 今日概览 + 应季推荐横幅 |
| **内容包生态（28 声景 / 24 故事 / 9 课程 / 四季）** | 完整 | 完整 | 完整 | 同步概览与应季提示 |
| **共创市场 & `HUSH1-` 分享码 / 成就 / 成长评级** | 完整 | 完整 | 完整 | 会话完成后自动回传主端计入统计与 XP |
| **3 页专注报告 & 4 页年度回顾矢量 PDF** | 完整 + 打印/分享 | 完整 + 分栏预览/导出 | 完整 + 原生保存/打印面板 | — |
| **帮助中心（28 篇示意图指南 + `?` 直达）** | 完整 | 完整 | 完整 + `Help` 菜单条直达 (`⌘⇧/`) | — |
| **SHA-256 `.hushbackup` 备份恢复与 iCloud 文稿** | 完整 | 完整 | 完整 + 拖放 `.hushbackup` 入窗恢复 | 主端统一备份快照 |
| **Apple HealthKit / StoreKit 2 / Siri / 小组件** | 全量支持 | 全量支持 | StoreKit 2（Health/Watch 优雅边界说明） | 手表端独立表盘复杂功能 |
| **四套自定义主题 + 中英双语实时热切换** | 完整 + 备选图标 | 完整 + 备选图标 | 完整 + 8 栏菜单即时同步 | 四套对应腕上主题 & 64 键双语包 |

---

## 四、构建、测试、归档与提审操作手册

> 当前本地已验证环境：Xcode 26.6（iOS/iPadOS/watchOS 26.5 SDK · macOS 26.5 SDK）+ XcodeGen。以下命令全部在仓库根路径 `/Users/xia/mobile_project/hush` 下实测通过。

### 1. 由 `project.yml` 重生成工程
```bash
cd /Users/xia/mobile_project/hush
xcodegen generate
```

### 2. 运行四平台全量自动化测试（全部 0 失败 0 跳过）

```bash
# ① Mac Catalyst 单元测试（232 / 232 通过）
xcodebuild test -project Hush.xcodeproj -scheme Hush \
  -destination 'platform=macOS,variant=Mac Catalyst' \
  -only-testing:HushTests

# ② iPhone 17 全量单元 + UI 旅程测试（232 + 10 = 242 / 242 通过）
xcodebuild test -project Hush.xcodeproj -scheme Hush \
  -destination 'platform=iOS Simulator,id=C59F4103-8676-44A3-8E7C-A24E962449EC' \
  -only-testing:HushTests -only-testing:HushUITests

# ③ iPad (A16) 全量单元 + UI 旅程测试（232 + 10 = 242 / 242 通过）
xcodebuild test -project Hush.xcodeproj -scheme Hush \
  -destination 'platform=iOS Simulator,id=6471C963-F76E-4B58-BB09-5EAB150EA9C8' \
  -only-testing:HushTests -only-testing:HushUITests

# ④ Apple Watch Series 11 单元测试（20 / 20 通过）
xcodebuild test -project Hush.xcodeproj -scheme HushWatch \
  -destination 'platform=watchOS Simulator,id=2616DA1F-C278-4CC2-9A77-888E81C75904' \
  -only-testing:HushWatchTests
```

### 3. 三平台无警告 Release Archive 验证（产物输出至 `/tmp` 不污染仓库）

```bash
# ① iOS Universal Release Archive（内嵌 HushWidgets.appex + HushLiveActivity.appex + HushWatch.app + HushWatchWidgets.appex）
xcodebuild -project Hush.xcodeproj -scheme Hush -configuration Release \
  -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO \
  archive -archivePath /tmp/HushArchive_iOS.xcarchive

# ② Mac Catalyst Release Archive
xcodebuild -project Hush.xcodeproj -scheme Hush -configuration Release \
  -destination 'generic/platform=macOS,variant=Mac Catalyst' CODE_SIGNING_ALLOWED=NO \
  archive -archivePath /tmp/HushArchive_Mac.xcarchive

# ③ watchOS Release Archive（内嵌 HushWatchWidgets.appex）
xcodebuild -project Hush.xcodeproj -scheme HushWatch -configuration Release \
  -destination 'generic/platform=watchOS' CODE_SIGNING_ALLOWED=NO \
  archive -archivePath /tmp/HushArchive_Watch.xcarchive
```

### 4. 模拟器主应用冒烟启动检查
```bash
xcrun simctl boot C59F4103-8676-44A3-8E7C-A24E962449EC || true
xcrun simctl install C59F4103-8676-44A3-8E7C-A24E962449EC \
  /path/to/Build/Products/Debug-iphonesimulator/Hush.app
xcrun simctl launch C59F4103-8676-44A3-8E7C-A24E962449EC com.hush.soundscape
```

### 5. App Store 正式提审前置步骤
1. 在 [project.yml](file:///Users/xia/mobile_project/hush/project.yml) 填入你的 Apple Developer `DEVELOPMENT_TEAM`，并在 Developer Portal 为 `com.hush.soundscape`、`.widgets`、`.liveactivity`、`.watchkitapp`、`.watchkitapp.widgets` 绑定 `group.com.hush.soundscape` 及 HealthKit / iCloud / Associated Domains。
2. 重新执行 `xcodegen generate`，在 Xcode 分别选择 `Any iOS Device (arm64)`、`Any Mac (Mac Catalyst)` 归档签名上传 App Store Connect。
3. 按照 [APPSTORE.md](file:///Users/xia/mobile_project/hush/APPSTORE.md) 填写双语副标题、关键词、**「不收集数据」** 隐私声明与审核备注后提交审核。

---

## 五、开闭原则（OCP）系统维护与扩展指南

### 1. 内容包零代码扩展（声景 / 课程 / 故事 / 呼吸 / 成就 / 四季 / 帮助）
- **数据目录**：`Hush/Resources/ContentPacks/` 下的 `content_pack_manifest.json`（当前 `schemaVersion: 2`, `packVersion: "2.2.0"`）统一索引 `soundscapes_pack.json`（28）、`programs_pack.json`（9）、`stories_pack.json`（24）、`breathing_scripts_pack.json`（3）、`achievements_pack.json`（33）、`seasonal_pack.json`（4 季合集 + 4 季节成就）与 `help_center_pack.json`（28 篇帮助）。
- **接入规范**：新增条目只需按 `ContentPackModels.swift` 中的 `Codable` 结构在对应 JSON 追加双语对象并递增 `packVersion`；`ContentPackValidator` 会在加载期执行引用校验、Schema v1→v2 平滑迁移及单条异常隔离，无需修改 UI 与注册调度代码。

### 2. 视觉主题零入侵扩展（Abstract Factory + Registry）
1. 在 [HushThemeID.swift](file:///Users/xia/mobile_project/hush/Hush/DesignSystem/Tokens/HushThemeID.swift) 与 [Assets.xcassets](file:///Users/xia/mobile_project/hush/Hush/Resources/Assets.xcassets) 添加主题标识及可选主屏 Icon。
2. 实现 [HushDesignFactoryProtocol.swift](file:///Users/xia/mobile_project/hush/Hush/DesignSystem/Factory/HushDesignFactoryProtocol.swift)（提供色彩令牌、字体排版、控件形态及推子/开关/底栏视觉构建器）。
3. 调用 [HushThemeRegistry.swift](file:///Users/xia/mobile_project/hush/Hush/DesignSystem/Factory/HushThemeRegistry.swift) 的 `register(_:)`（或追加至默认注册列表），[HushThemeManager.swift](file:///Users/xia/mobile_project/hush/Hush/DesignSystem/Factory/HushThemeManager.swift) 与全端视图树自动感知切换。

### 3. 程序化合成器无侵入扩展（Strategy + Registry）
1. 在 [SoundKind.swift](file:///Users/xia/mobile_project/hush/Hush/Core/Domain/SoundKind.swift) 枚举与 [SoundDesignProfile.swift](file:///Users/xia/mobile_project/hush/Hush/Core/Domain/SoundDesignProfile.swift) 注册新声源标识、双语显示名与 4 维发声宏参数边界。
2. 编写遵循 [AudioSynthesisStrategyProtocol.swift](file:///Users/xia/mobile_project/hush/Hush/AudioEngine/Contracts/AudioSynthesisStrategyProtocol.swift) 与 `ProceduralSoundGenerator` 协议的零堆分配立体声渲染器。
3. 将新策略注册进 [SoundSynthesizerRegistry.swift](file:///Users/xia/mobile_project/hush/Hush/AudioEngine/Registry/SoundSynthesizerRegistry.swift) 的 `builtInProceduralStrategies()`，`AudioMixerKernel`（32 槽位实时微锁总线）与 `OfflineMixExporter` 即刻无缝托管。

---

## 六、最终代码体量与第 1 → 23 步管线总结

### 1. 分目录 / Target 精确体量统计（终版清理后实测）
| 目录 / Target | Swift 文件数 | Swift 代码行数 |
| :--- | :---: | :---: |
| `Hush`（iPhone / iPad / Mac 主应用与 30 个业务域） | 302 | 73,882 |
| `HushWatch`（watchOS 10+ 伴侣应用） | 26 | 5,166 |
| `HushWidgets`（iOS/iPadOS 桌面与锁屏小组件） | 6 | 1,103 |
| `HushWatchShared`（双端遥控与补账共享层） | 4 | 1,090 |
| `HushShared`（App Groups / 小组件与灵动岛共享层） | 7 | 917 |
| `HushWatchWidgets`（watchOS 表盘复杂功能） | 3 | 335 |
| `HushLiveActivity`（灵动岛与锁屏实时控制） | 2 | 253 |
| `HushTests`（三端共用 232 项单元测试） | 31 | 12,287 |
| `HushWatchTests`（watchOS 20 项单元测试） | 2 | 760 |
| `HushUITests`（iPhone / iPad 10 项 UI 端到端测试） | 2 | 523 |
| **合计（TOTAL）** | **385** | **96,316** |

### 2. 从第 1 步到第 23 步里程碑演化
- **Step 1–12（核心引擎、视觉与提审底座）**：构建基于 Clean Architecture 与六大设计原则的声屿工程、20 路纯程序化声源引擎、通道 EQ/动态/双耳/Schroeder 混响 DSP 链、声音设计工作室、离屏 WAV/M4A 导出、呼吸引导、疗愈课程、24 枚成就、桌面小组件/灵动岛/Siri Intents、四套多态视觉主题与 iPad 全面自适应分栏拖拽工作区。
- **Step 13–17（系统级生态、双语内容包与全端扩张）**：落地中英双语 `Localizable.xcstrings`、StoreKit 2 混合变现与 HealthKit 集成（Step 13）；新增独立 `HushWatch` + `HushWatchWidgets`（Step 14）；建设 SHA-256 `.hushbackup` 与 iCloud 备份、多窗口隔离与锁屏/深链体系（Step 15）；升级数据驱动 JSON 内容包、18 部夜读故事与统一探索中心（Step 16）；正式启用 Mac Catalyst 8 栏原生菜单与媒体键适配（Step 17）。
- **Step 18–21（声学工具深化、共创闭环与测试扩容）**：上线程序化节拍器训练与 5 模 Radix-2 FFT 实时可视化（Step 18）；上线 24 小时确定性混音电台、新增 3 路声浴合成器（共 23 路）与 3 页矢量 PDF 周/月报（Step 19）；单测扩至 208 项并新建 `HushUITests` 与 `HushWatchTests`（Step 20）；落地 `HUSH1-` 声景分享码、16 套共创市场与 0–100 专注评分/10 阶成长评级（Step 21）。
- **Step 22–23（四季与年报内容收官 × 终版交付收口）**：上线四季合集、扩至 24 部故事/脚本、`YearInReview` 五幕汇报 + 4 页矢量 PDF 年报、28 篇示意图帮助中心与全端无障碍打磨（Step 22）；对齐双语隐私合规文案、清零 iOS/Mac/Watch 三平台 Release Archive 警告、执行全四端 262 项自动化测试与模拟器冒烟启动、清洗构建产物并定稿 [APPSTORE.md](file:///Users/xia/mobile_project/hush/APPSTORE.md) 与 [README.md](file:///Users/xia/mobile_project/hush/README.md)（Step 23）。
