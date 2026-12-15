import Foundation
#if canImport(WatchKit)
import WatchKit
#endif

/// 【职责说明】：watchOS Taptic Engine 触发抽象协议，隔离真机硬件依赖便于单测验证触觉序列发送顺序。
/// 【设计模式】：策略/依赖倒置抽象接口（Haptic Providing Port）。
/// 【设计原则】：遵循依赖倒置原则(DIP)与接口隔离原则(ISP)。
@MainActor
public protocol WatchHapticProviding: AnyObject {
    /// 【业务意图】：立即取消先前尚未播完的多拍序列并播发新的 Taptic 模式。
    /// 【边界条件】：在无硬件模拟器中安全平滑返回；节流高频重复调用避免表冠卡顿。
    /// 【副作用】：触发 Apple Watch 线性振动马达并管理异步延时任务。
    func play(_ pattern: WatchHapticPattern)
}

/// 【职责说明】：基于 `WKInterfaceDevice.current().play(_:)` 的 watchOS 原生多拍 Taptic 调度服务，负责精准调度呼吸相位多拍节奏。
/// 【设计模式】：硬件适配器模式（Hardware Haptic Adapter）。
/// 【设计原则】：遵循单一职责原则(SRP)与并发取消安全原则。
@MainActor
public final class SystemWatchTapticEngine: WatchHapticProviding {
    private var scheduledTask: Task<Void, Never>?
    private var lastCrownDetentAt: Date = .distantPast

    /// 【业务意图】：初始化 watchOS Taptic 服务。
    /// 【边界条件】：无外部构造依赖。
    /// 【副作用】：无副作用。
    public init() {}

    public func play(_ pattern: WatchHapticPattern) {
        if pattern.patternID == WatchHapticPattern.crownDetent.patternID {
            let now = Date()
            // 表冠高速旋转时做 45ms 防抖节流，呈现细腻机械棘轮而不糊震
            guard now.timeIntervalSince(lastCrownDetentAt) >= 0.045 else { return }
            lastCrownDetentAt = now
        } else {
            scheduledTask?.cancel()
            scheduledTask = nil
        }

        guard !pattern.beats.isEmpty else { return }

        if pattern.beats.count == 1 && pattern.beats[0].delayMilliseconds == 0 {
            triggerSystemHaptic(pattern.beats[0].cue)
            return
        }

        scheduledTask = Task { [weak self] in
            var previousMs = 0
            for beat in pattern.beats {
                guard !Task.isCancelled else { break }
                let deltaMs = max(0, beat.delayMilliseconds - previousMs)
                previousMs = beat.delayMilliseconds
                if deltaMs > 0 {
                    try? await Task.sleep(for: .milliseconds(deltaMs))
                }
                guard !Task.isCancelled else { break }
                self?.triggerSystemHaptic(beat.cue)
            }
        }
    }

    private func triggerSystemHaptic(_ cue: WatchHapticCueKind) {
        #if os(watchOS) && canImport(WatchKit)
        let mapped: WKHapticType = switch cue {
        case .click: .click
        case .start: .start
        case .stop: .stop
        case .directionUp: .directionUp
        case .directionDown: .directionDown
        case .notification: .notification
        case .success: .success
        }
        WKInterfaceDevice.current().play(mapped)
        #endif
    }
}
