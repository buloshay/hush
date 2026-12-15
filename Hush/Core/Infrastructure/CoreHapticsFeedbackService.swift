import CoreHaptics
import Foundation
#if canImport(UIKit)
import UIKit
#endif

/// 【职责说明】：基于 CoreHaptics 与 UIFeedbackGenerator 的跨平台/多机型触觉反馈服务实现。
/// 【设计模式】：门面模式（Facade）+ 降级策略（Graceful Degradation）。
/// 【设计原则】：遵循里氏替换原则(LSP)与单一职责原则(SRP)，模拟器或无震动硬件环境下安全降级而不抛出异常。
@MainActor
public final class CoreHapticsFeedbackService: SensoryFeedbackProviding {
    private let preferencesRepository: PreferencesRepository
    private var hapticEngine: CHHapticEngine?

    /// 【业务意图】：装配触觉反馈服务并按硬件能力惰性准备 CoreHaptics 引擎。
    /// 【边界条件】：在模拟器或不支持 Taptic Engine 的设备上跳过硬件引擎初始化。
    /// 【副作用】：若硬件支持，可能向系统注册轻量化触觉引擎实例。
    public init(preferencesRepository: PreferencesRepository) {
        self.preferencesRepository = preferencesRepository
        prepareEngineIfSupported()
    }

    /// 【业务意图】：根据当前偏好设置与交互语义事件输出细腻的机械触觉反馈。
    /// 【边界条件】：当用户关闭触觉开关时立即返回；CoreHaptics 不可用时降级到基础 `UIImpactFeedbackGenerator`。
    /// 【副作用】：驱动设备线性马达产生短脉冲震动。
    public func trigger(_ event: TactileEvent) {
        guard preferencesRepository.load().hapticsEnabled else { return }

        if playCoreHapticIfAvailable(for: event) {
            return
        }

        #if canImport(UIKit)
        let style: UIImpactFeedbackGenerator.FeedbackStyle
        switch event {
        case .dockSwitch:
            style = .light
        case .layerToggle:
            style = .medium
        case .sliderDetent:
            style = .soft
        case .sessionBoundary:
            style = .rigid
        case .breathingInhale:
            style = .soft
        case .breathingHold:
            style = .light
        case .breathingExhale:
            style = .soft
        case .achievementUnlocked:
            style = .heavy
        case .metronomeAccent:
            style = .rigid
        case .metronomeBeat:
            style = .medium
        case .metronomeSubdivision:
            style = .soft
        }
        let generator = UIImpactFeedbackGenerator(style: style)
        generator.prepare()
        generator.impactOccurred()
        #endif
    }

    /// 【业务意图】：在硬件支持时创建并启动 `CHHapticEngine`。
    /// 【边界条件】：仅在 `CHHapticEngine.capabilitiesForHardware().supportsHaptics` 为真时执行。
    /// 【副作用】：初始化私有 `hapticEngine` 实例并挂载重置回调。
    private func prepareEngineIfSupported() {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else {
            return
        }
        do {
            let engine = try CHHapticEngine()
            engine.isAutoShutdownEnabled = true
            engine.resetHandler = { [weak self] in
                Task { @MainActor in
                    try? self?.hapticEngine?.start()
                }
            }
            self.hapticEngine = engine
        } catch {
            self.hapticEngine = nil
        }
    }

    /// 【业务意图】：使用自定义瞬态参数播放低延迟机械感触觉脉冲。
    /// 【边界条件】：未持有可用 `hapticEngine` 或系统拒绝播放时返回 `false`，交由降级路径处理。
    /// 【副作用】：启动 CoreHaptics 引擎并播放单次瞬态波形。
    private func playCoreHapticIfAvailable(for event: TactileEvent) -> Bool {
        guard let hapticEngine else { return false }

        let intensity: Float
        let sharpness: Float
        switch event {
        case .dockSwitch:
            intensity = 0.55
            sharpness = 0.72
        case .layerToggle:
            intensity = 0.75
            sharpness = 0.65
        case .sliderDetent:
            intensity = 0.35
            sharpness = 0.85
        case .sessionBoundary:
            intensity = 0.90
            sharpness = 0.50
        case .breathingInhale:
            intensity = 0.45
            sharpness = 0.35
        case .breathingHold:
            intensity = 0.62
            sharpness = 0.78
        case .breathingExhale:
            intensity = 0.38
            sharpness = 0.22
        case .achievementUnlocked:
            intensity = 0.95
            sharpness = 0.88
        case .metronomeAccent:
            intensity = 0.88
            sharpness = 0.92
        case .metronomeBeat:
            intensity = 0.56
            sharpness = 0.78
        case .metronomeSubdivision:
            intensity = 0.28
            sharpness = 0.70
        }

        do {
            try hapticEngine.start()
            let event = CHHapticEvent(
                eventType: .hapticTransient,
                parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness)
                ],
                relativeTime: 0
            )
            let pattern = try CHHapticPattern(events: [event], parameters: [])
            let player = try hapticEngine.makePlayer(with: pattern)
            try player.start(atTime: CHHapticTimeImmediate)
            return true
        } catch {
            return false
        }
    }
}
