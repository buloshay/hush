import Foundation
import SwiftUI

/// 【职责说明】：描述当前应用或可视化宿主窗口的前后台活跃度。
/// 【设计模式】：环境活动态枚举（Scene Activity Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)与 Swift 6 并发安全原则(`Sendable`)。
public enum VisualizerSceneActivity: String, Sendable, Equatable {
    case active
    case inactive
    case background

    public init(scenePhase: ScenePhase) {
        switch scenePhase {
        case .active: self = .active
        case .inactive: self = .inactive
        case .background: self = .background
        @unknown default: self = .inactive
        }
    }
}

/// 【职责说明】：渲染性能治理输出的质量档位，决定刷新帧率、粒子密度与 FFT 采样开闭。
/// 【设计模式】：治理状态机档位枚举（Quality Tier State）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public enum VisualizerQualityTier: String, CaseIterable, Sendable, Equatable {
    /// 前台单窗畅享档：60fps 渲染 + 满载 120 粒子
    case ultra60fps
    /// 多窗口并存或轻微发热档：30fps 稳态 + 64 粒子
    case balanced30fps
    /// 低电量模式或显著发热节能档：15fps + 28 粒子
    case eco15fps
    /// 无障碍减弱动态降级档：关闭动画，仅展示静态高对比度声学快照
    case staticReducedMotion
    /// 后台 / 非激活 / 锁屏零耗能挂起档：完全停帧且停止 FFT PCM 抽头
    case pausedBackground
}

/// 【职责说明】：性能治理决策器的不可变输入上下文，集中聚合前后台状态、省电开关、热节流、多窗口数与无障碍配置。
/// 【设计模式】：策略上下文值对象（Governor Input Context）。
/// 【设计原则】：遵循单一职责原则(SRP)与纯输入高可测性原则。
public struct VisualizerPerformanceContext: Equatable, Sendable {
    public let isPlaying: Bool
    public let sceneActivity: VisualizerSceneActivity
    public let isLowPowerModeEnabled: Bool
    public let thermalState: ProcessInfo.ThermalState
    public let activeWindowCount: Int
    public let isReduceMotionEnabled: Bool
    public let isScreenLockedOrIdle: Bool

    public init(
        isPlaying: Bool,
        sceneActivity: VisualizerSceneActivity,
        isLowPowerModeEnabled: Bool,
        thermalState: ProcessInfo.ThermalState,
        activeWindowCount: Int,
        isReduceMotionEnabled: Bool,
        isScreenLockedOrIdle: Bool = false
    ) {
        self.isPlaying = isPlaying
        self.sceneActivity = sceneActivity
        self.isLowPowerModeEnabled = isLowPowerModeEnabled
        self.thermalState = thermalState
        self.activeWindowCount = max(1, activeWindowCount)
        self.isReduceMotionEnabled = isReduceMotionEnabled
        self.isScreenLockedOrIdle = isScreenLockedOrIdle
    }
}

/// 【职责说明】：性能治理决策输出结果，统一约束 `TimelineView` 帧间隔、粒子上限、FFT 抽头开闭与状态徽章展示。
/// 【设计模式】：不可变治理策略值对象（Performance Policy Output）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct VisualizerPerformancePolicy: Equatable, Sendable {
    public let tier: VisualizerQualityTier
    public let targetFPS: Double
    public let minimumInterval: TimeInterval
    public let maxParticleCount: Int
    public let shouldRunFFTAnalysis: Bool
    public let shouldPauseTimeline: Bool
    public let badgeTitleZh: String
    public let badgeTitleEn: String

    public func badgeTitle(isEnglish: Bool) -> String {
        isEnglish ? badgeTitleEn : badgeTitleZh
    }
}

/// 【职责说明】：无状态纯函数可视化性能与节能治理状态机，确保锁屏/后台零 GPU 空转、低电量自适应降帧与多窗口分摊降载。
/// 【设计模式】：状态策略决策机（Stateless Governor State Machine）。
/// 【设计原则】：遵循单一职责原则(SRP)与高可测试性原则。
public enum VisualizerPerformanceGovernor: Sendable {
    /// 【业务意图】：根据当前硬件与窗口上下文评估最优渲染帧率、粒子数量与后台 FFT 采集开关。
    /// 【边界条件】：
    /// 1) 后台 / 非激活 / 锁屏：无论是否正在播放后台声音，均强制停帧并关闭 PCM FFT 采样抽头以最大化锁屏续航；
    /// 2) Reduce Motion 开启：完全暂停高频动态 `TimelineView`，保留静态声学图；
    /// 3) 低电量模式或严重发热（`.serious` / `.critical`）：降级至 15fps 节能档与 28 粒子上限；
    /// 4) 多窗口（`activeWindowCount >= 2`）或轻微发热（`.fair`）：降至 30fps 均衡档；
    /// 5) 其余正常前台状态：全速 60fps 与 120 粒子。
    /// 【副作用】：纯计算，无副作用。
    public static func evaluate(context: VisualizerPerformanceContext) -> VisualizerPerformancePolicy {
        if context.sceneActivity != .active || context.isScreenLockedOrIdle {
            return VisualizerPerformancePolicy(
                tier: .pausedBackground,
                targetFPS: 0,
                minimumInterval: 1.0,
                maxParticleCount: 0,
                shouldRunFFTAnalysis: false,
                shouldPauseTimeline: true,
                badgeTitleZh: "后台节能挂起 · FFT 已停",
                badgeTitleEn: "Background Eco · FFT Paused"
            )
        }

        if context.isReduceMotionEnabled {
            return VisualizerPerformancePolicy(
                tier: .staticReducedMotion,
                targetFPS: 0,
                minimumInterval: 0.5,
                maxParticleCount: 16,
                shouldRunFFTAnalysis: context.isPlaying,
                shouldPauseTimeline: true,
                badgeTitleZh: "减弱动态 · 静态高对比",
                badgeTitleEn: "Reduce Motion · Static"
            )
        }

        let isThermalConstrained = context.thermalState == .serious || context.thermalState == .critical
        if context.isLowPowerModeEnabled || isThermalConstrained {
            return VisualizerPerformancePolicy(
                tier: .eco15fps,
                targetFPS: 15,
                minimumInterval: 1.0 / 15.0,
                maxParticleCount: 28,
                shouldRunFFTAnalysis: context.isPlaying,
                shouldPauseTimeline: !context.isPlaying,
                badgeTitleZh: "15fps 节能 · FFT 实时",
                badgeTitleEn: "15fps Eco · Live FFT"
            )
        }

        if context.activeWindowCount >= 2 || context.thermalState == .fair {
            return VisualizerPerformancePolicy(
                tier: .balanced30fps,
                targetFPS: 30,
                minimumInterval: 1.0 / 30.0,
                maxParticleCount: 64,
                shouldRunFFTAnalysis: context.isPlaying,
                shouldPauseTimeline: !context.isPlaying,
                badgeTitleZh: "30fps 多窗均衡 · FFT",
                badgeTitleEn: "30fps Multi-Win · FFT"
            )
        }

        return VisualizerPerformancePolicy(
            tier: .ultra60fps,
            targetFPS: 60,
            minimumInterval: 1.0 / 60.0,
            maxParticleCount: 120,
            shouldRunFFTAnalysis: context.isPlaying,
            shouldPauseTimeline: !context.isPlaying,
            badgeTitleZh: "60fps 真实音频 FFT",
            badgeTitleEn: "60fps Live PCM FFT"
        )
    }
}

// MARK: - 四主题专属可视化色彩映射

/// 【职责说明】：为高密度声波可视化（频谱柱低/中/高频、左右立体声示波、径向辉光与粒子星点）定义每套主题的专属调色板。
/// 【设计模式】：主题色调映射值对象（Visualizer Theme Palette DTO）。
/// 【设计原则】：遵循开闭原则(OCP)与亮暗视觉可读性均衡原则。
public struct VisualizerThemePalette: Sendable {
    public let lowBandColor: Color
    public let midBandColor: Color
    public let highBandColor: Color
    public let waveformLeftColor: Color
    public let waveformRightColor: Color
    public let particleCoreColor: Color
    public let particleSparkColor: Color
    public let backgroundGlowPrimary: Color
    public let backgroundGlowSecondary: Color
    public let graticuleStroke: Color
    public let peakCapColor: Color

    public init(
        lowBandColor: Color,
        midBandColor: Color,
        highBandColor: Color,
        waveformLeftColor: Color,
        waveformRightColor: Color,
        particleCoreColor: Color,
        particleSparkColor: Color,
        backgroundGlowPrimary: Color,
        backgroundGlowSecondary: Color,
        graticuleStroke: Color,
        peakCapColor: Color
    ) {
        self.lowBandColor = lowBandColor
        self.midBandColor = midBandColor
        self.highBandColor = highBandColor
        self.waveformLeftColor = waveformLeftColor
        self.waveformRightColor = waveformRightColor
        self.particleCoreColor = particleCoreColor
        self.particleSparkColor = particleSparkColor
        self.backgroundGlowPrimary = backgroundGlowPrimary
        self.backgroundGlowSecondary = backgroundGlowSecondary
        self.graticuleStroke = graticuleStroke
        self.peakCapColor = peakCapColor
    }
}

/// 【职责说明】：将四套官方视觉主题严格映射为专属高辨识声学可视化配色组，支持浅/深背景的合理透明度调教。
/// 【设计模式】：静态策略查表映射器（Theme Palette Mapper）。
/// 【设计原则】：遵循单一职责原则(SRP)与四主题视觉个性统一原则。
public enum VisualizerThemePaletteMapper: Sendable {
    /// 【业务意图】：根据当前生效的 `HushTheme` 输出对应的可视化频谱与粒子专用调色组。
    /// 【边界条件】：全覆盖 `HushThemeID` 四大主题分支。
    /// 【副作用】：纯计算，无副作用。
    public static func palette(for theme: HushTheme) -> VisualizerThemePalette {
        switch theme.themeID {
        case .nocturnalAtelier:
            return VisualizerThemePalette(
                lowBandColor: theme.colors.accentAmber,
                midBandColor: theme.colors.accentMist,
                highBandColor: theme.colors.accentBotanical,
                waveformLeftColor: theme.colors.accentAmber,
                waveformRightColor: theme.colors.accentMist,
                particleCoreColor: theme.colors.accentAmber,
                particleSparkColor: theme.colors.accentGlow,
                backgroundGlowPrimary: theme.colors.accentGlow.opacity(0.24),
                backgroundGlowSecondary: theme.colors.accentMist.opacity(0.11),
                graticuleStroke: theme.colors.borderSubtle.opacity(0.45),
                peakCapColor: theme.colors.textPrimary
            )

        case .dawnMist:
            return VisualizerThemePalette(
                lowBandColor: Color(red: 0.78, green: 0.44, blue: 0.22),
                midBandColor: theme.colors.accentMist,
                highBandColor: theme.colors.accentBotanical,
                waveformLeftColor: theme.colors.accentAmber,
                waveformRightColor: theme.colors.accentBotanical,
                particleCoreColor: theme.colors.accentAmber,
                particleSparkColor: theme.colors.accentMist,
                backgroundGlowPrimary: theme.colors.accentAmber.opacity(0.16),
                backgroundGlowSecondary: theme.colors.accentMist.opacity(0.14),
                graticuleStroke: theme.colors.borderSubtle.opacity(0.65),
                peakCapColor: theme.colors.textPrimary
            )

        case .tundralMoss:
            return VisualizerThemePalette(
                lowBandColor: theme.colors.accentBotanical,
                midBandColor: theme.colors.accentMist,
                highBandColor: Color(red: 0.48, green: 0.88, blue: 0.74),
                waveformLeftColor: theme.colors.accentBotanical,
                waveformRightColor: theme.colors.accentAmber,
                particleCoreColor: theme.colors.accentBotanical,
                particleSparkColor: theme.colors.accentGlow,
                backgroundGlowPrimary: theme.colors.accentBotanical.opacity(0.24),
                backgroundGlowSecondary: theme.colors.accentMist.opacity(0.12),
                graticuleStroke: theme.colors.borderSubtle.opacity(0.48),
                peakCapColor: theme.colors.textPrimary
            )

        case .inkWash:
            return VisualizerThemePalette(
                lowBandColor: Color(red: 0.72, green: 0.16, blue: 0.14), // 朱砂印泥低频
                midBandColor: Color(red: 0.18, green: 0.19, blue: 0.21), // 松烟浓墨
                highBandColor: Color(red: 0.45, green: 0.47, blue: 0.50), // 淡墨飞白
                waveformLeftColor: theme.colors.accentAmber,
                waveformRightColor: theme.colors.textPrimary,
                particleCoreColor: theme.colors.accentAmber,
                particleSparkColor: theme.colors.textSecondary,
                backgroundGlowPrimary: theme.colors.accentAmber.opacity(0.10),
                backgroundGlowSecondary: theme.colors.textMuted.opacity(0.12),
                graticuleStroke: theme.colors.borderSubtle.opacity(0.75),
                peakCapColor: theme.colors.accentAmber
            )
        }
    }
}
