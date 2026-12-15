import SwiftUI

/// 【职责说明】：应用内双语静态隐私政策页面（本地优先、无账号、无追踪、零服务端上传），与 `Info.plist` 权限描述及 App Store 隐私申报口径保持一致。
/// 【设计模式】：纯渲染合规声明视图（Pure Compliance View）。
/// 【设计原则】：遵循单一职责原则(SRP)与最小知识原则(LoD)。
public struct PrivacyPolicyView: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.hushLanguage) private var language

    private let onBack: () -> Void

    private var isEnglish: Bool {
        language.effectiveLanguage() == .en
    }

    /// 【业务意图】：构建应用内双语隐私政策正文页。
    /// 【边界条件】：无任何网络请求，离线完整可读，保持公共初始化签名不变。
    /// 【副作用】：纯声明式渲染。
    public init(onBack: @escaping () -> Void) {
        self.onBack = onBack
    }

    public var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: theme.spacing.lg) {
                headerBar

                VStack(alignment: .leading, spacing: theme.spacing.xs) {
                    Text("PRIVACY POLICY")
                        .font(theme.typography.eyebrow)
                        .foregroundStyle(theme.colors.accentMist)
                        .tracking(1.5)
                    Text(isEnglish ? "Privacy Policy & Local-First Commitment" : "隐私政策与本地数据承诺")
                        .font(theme.typography.displayTitle)
                        .foregroundStyle(theme.colors.textPrimary)
                    Text(
                        isEnglish
                            ? "Effective Date: December 2026 · Scope: Hush (iOS / iPadOS / macOS / watchOS)"
                            : "生效与更新日期：2026 年 12 月 · 适用平台：Hush · 声屿 iOS / iPadOS / macOS / watchOS"
                    )
                    .font(theme.typography.caption)
                    .foregroundStyle(theme.colors.textMuted)
                }

                ForEach(policySections, id: \.index) { section in
                    policyCard(
                        index: section.index,
                        title: isEnglish ? section.titleEN : section.titleZH,
                        content: isEnglish ? section.contentEN : section.contentZH
                    )
                }
            }
            .padding(theme.spacing.lg)
        }
        .acousticCanvasBackground()
    }

    /// 【业务意图】：渲染顶部返回操作栏与隐私口径徽章。
    /// 【边界条件】：纯本地静态声明，不发起联网校验。
    /// 【副作用】：触发 `onBack`。
    private var headerBar: some View {
        HStack {
            Button(action: onBack) {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 13, weight: .semibold))
                    Text(isEnglish ? "Back to Settings" : "返回设置")
                        .font(theme.typography.caption)
                        .fontWeight(.semibold)
                }
                .foregroundStyle(theme.colors.textPrimary)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .acousticRecessedWell()
            }
            .buttonStyle(.plain)
            Spacer()
            AcousticBadge(
                text: isEnglish ? "Zero Tracking · On-Device" : "零追踪 · 纯本地",
                tone: .mist,
                showsIndicatorDot: true
            )
        }
    }

    /// 【业务意图】：提供与 `Info.plist` 及 App Store「不收集数据」申报一致的五条核心合规条款。
    /// 【边界条件】：所有条款支持中英双语精确切换。
    /// 【副作用】：纯只读数据映射。
    private var policySections: [(index: String, titleZH: String, titleEN: String, contentZH: String, contentEN: String)] {
        [
            (
                index: "01",
                titleZH: "本地优先，不收集任何个人身份信息",
                titleEN: "Local-First with Zero Personal Identifiers",
                contentZH: "「Hush · 声屿」无需注册账号或登录即可完整使用全部功能。我们不会收集、上传或存储您的姓名、电子邮箱、手机号、设备广告标识符（IDFA）或任何可用于识别您个人身份的信息。",
                contentEN: "Hush requires no account or sign-in to access its full feature set. We do not collect, transmit, or store your name, email address, phone number, advertising identifier (IDFA), or any personally identifiable information."
            ),
            (
                index: "02",
                titleZH: "数据留存于您的设备与个人系统容器",
                titleEN: "Data Stays on Your Device & Personal Containers",
                contentZH: "您的自定义声景、声音设计配方、DSP 参数、专注/睡眠/节拍器历史、疗愈计划进度、成就与年度回顾数据，均通过 Apple SwiftData、UserDefaults 及本机 App Groups 容器（group.com.hush.soundscape）保存在设备本地，仅用于主应用、桌面小组件、灵动岛与 Apple Watch 伴侣同步；若您主动启用 iCloud 文稿，仅在您自己的 Apple ID 个人容器内同步。我们不设任何云端服务器，也无法访问您的数据。",
                contentEN: "Your custom soundscapes, sound design recipes, DSP presets, focus/sleep/metronome sessions, program progress, achievements, and Year in Review insights are stored locally via SwiftData, UserDefaults, and the device App Groups container (group.com.hush.soundscape) to power widgets, Live Activities, and Apple Watch sync—or inside your private iCloud Documents container if enabled by you. We operate zero backend servers and have zero access to your data."
            ),
            (
                index: "03",
                titleZH: "零第三方追踪、广告或崩溃上报 SDK",
                titleEN: "Zero Third-Party Analytics, Ads, or Tracking SDKs",
                contentZH: "本应用未集成任何第三方统计分析、广告归因、行为追踪或崩溃监控 SDK。全套 23 路声源（含双耳节拍与声浴频率）、节拍器音色、故事排版与年度图表均由本地算法实时计算，零预录版权音频，亦无任何外部服务器通信；仅应用内可选「联系支持」邮件链接在您主动点击时呼起系统邮件客户端。",
                contentEN: "Hush integrates zero third-party analytics, advertising attribution, telemetry, or crash-reporting SDKs. All 23 procedural synthesizers (including binaural beats and tuning forks), metronome voices, bedtime stories, and annual PDF charts run strictly offline on-device with zero external server requests. Tapping Support only opens your system mail client if you choose to email us."
            ),
            (
                index: "04",
                titleZH: "系统权限与 Apple 服务透明说明",
                titleEN: "Transparent System Permissions & Apple Services",
                contentZH: "① 后台音频（audio）：支持锁屏与切换应用时持续合成本地声景并完成平滑淡出计时；\n② Apple HealthKit（可选授权）：仅在您明确授权后于本机读写「正念分钟数」与「卧床睡眠」汇总用于统计展示，健康数据永不离开设备；\n③ 麦克风（可选授权）：仅在主动开启「节奏训练 · 麦克风跟练」时进行本地瞬态节拍识别，不录制、不存储、不上传任何音频，拒绝授权亦可随时使用按键敲击模式完成全部训练；\n④ StoreKit 2 应用内购买：全部订阅与买断交易均由 Apple App Store 安全处理，我们不接触任何支付凭据。",
                contentEN: "1) Background Audio: Keeps local procedural soundscapes and fade-out timers running smoothly when locked.\n2) Apple HealthKit (Optional): With your explicit permission, reads and writes Mindful Minutes and Sleep (inBed) locally on-device—health data never leaves Apple Health.\n3) Microphone (Optional): Used exclusively on-device during active Metronome Rhythm Training to measure transient tap onset timing; audio is never recorded, saved, or uploaded, and all drills work via button-tap mode if denied.\n4) StoreKit 2 In-App Purchases: All purchases and renewals are handled directly by Apple App Store with zero payment credentials accessible to us."
            ),
            (
                index: "05",
                titleZH: "您对个人数据的完整导出与清除权",
                titleEN: "Full Control Over Export & Permanent Deletion",
                contentZH: "跨 iPhone、iPad、Mac 与 Apple Watch，您可随时在「我的 · 设置」导出带 SHA-256 校验码的全量可移植备份（.hushbackup）、CSV 会话记录、WAV/M4A 离线混音与矢量 PDF 专注报告/年报，也可随时一键清空本地历史与缓存数据，删除操作立即生效。",
                contentEN: "Across iPhone, iPad, Mac, and Apple Watch, you can export your full SHA-256-verified archive (.hushbackup), CSV session logs, offline WAV/M4A mixes, and vector PDF focus or annual reports at any time, or permanently erase all local history and caches from Settings with immediate effect."
            )
        ]
    }

    /// 【业务意图】：渲染单节隐私条款卡片。
    /// 【边界条件】：正文自适应换行不截断，适配深浅四主题与全平台窗口宽度。
    /// 【副作用】：纯视图拼装。
    private func policyCard(index: String, title: String, content: String) -> some View {
        VStack(alignment: .leading, spacing: theme.spacing.xs) {
            HStack(spacing: 8) {
                Text(index)
                    .font(theme.typography.telemetryMono)
                    .foregroundStyle(theme.colors.accentAmber)
                Text(title)
                    .font(theme.typography.sectionTitle)
                    .foregroundStyle(theme.colors.textPrimary)
            }
            Text(content)
                .font(theme.typography.body)
                .foregroundStyle(theme.colors.textSecondary)
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: false)
    }
}
