import AVFoundation
import Foundation
import os

/// 【职责说明】：节奏跟练的输入采集模式（按键敲击垫 / 麦克风声学起音检测）。
/// 【设计模式】：输入策略标识枚举（Input Mode Strategy Key）。
/// 【设计原则】：遵循单一职责原则(SRP)与并发安全(`Sendable`)。
public enum RhythmInputSourceMode: String, CaseIterable, Identifiable, Sendable {
    case tapPad
    case microphone

    public var id: String { rawValue }

    /// 【业务意图】：返回中英双语输入方式标题。
    /// 【边界条件】：覆盖全分支。
    /// 【副作用】：纯只读。
    public func displayName(isEnglish: Bool) -> String {
        switch self {
        case .tapPad: return isEnglish ? "Tap Pad" : "按键敲击"
        case .microphone: return isEnglish ? "Microphone" : "麦克风收音"
        }
    }

    public var symbolName: String {
        switch self {
        case .tapPad: return "hand.tap.fill"
        case .microphone: return "mic.fill"
        }
    }
}

/// 【职责说明】：反映当前系统麦克风权限授信状态，支持拒绝后一键平滑降级到按键练习。
/// 【设计模式】：授权状态枚举（Permission Status Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public enum MicrophonePermissionStatus: String, Equatable, Sendable {
    case notDetermined
    case authorized
    case denied
    case unavailable

    public func displayText(isEnglish: Bool) -> String {
        switch self {
        case .notDetermined:
            return isEnglish ? "Mic Permission Pending" : "待请求麦克风权限"
        case .authorized:
            return isEnglish ? "Mic Active (Local Only)" : "麦克风已授权（仅本地实时判定）"
        case .denied:
            return isEnglish ? "Mic Denied · Using Tap Mode" : "未允许麦克风 · 已安全切换按键模式"
        case .unavailable:
            return isEnglish ? "Mic Unavailable · Tap Mode" : "音频输入不可用 · 使用按键模式"
        }
    }
}

/// 【职责说明】：音频起音检测器错误定义。
/// 【设计模式】：领域错误枚举。
/// 【设计原则】：遵循单一职责原则(SRP)。
public enum MicrophoneDetectorError: Error, Equatable, Sendable {
    case permissionDenied
    case audioInputUnavailable(String)
}

/// 【职责说明】：抽象实时击打起音（Onset）检测硬件接口，彻底隔离真实麦克风采集与测试可控替身。
/// 【设计模式】：适配器/端口协议（Hexagonal Port Interface）。
/// 【设计原则】：遵循依赖倒置原则(DIP)与里氏替换原则(LSP)，拒绝权限时不崩溃并支持一键降级。
public protocol RhythmOnsetDetecting: Sendable {
    /// 查询当前系统麦克风权限状态
    func currentPermissionStatus() -> MicrophonePermissionStatus

    /// 请求系统麦克风授权，返回最终状态
    func requestPermission() async -> MicrophonePermissionStatus

    /// 开启本地实时声学能量起音监测（不保存、不上传任何音频样本）
    func startListening(
        sensitivity: Double,
        onOnset: @escaping @Sendable (TimeInterval) -> Void,
        onLevel: @escaping @Sendable (Float) -> Void
    ) throws

    /// 停止监听并释放采集引擎资源
    func stopListening()
}

/// 【职责说明】：自适应底噪与 110ms 不应期去抖的纯值类型瞬态声学起音检测算法内核（支持单元测试直喂脉冲校验）。
/// 【设计模式】：无状态接口化信号状态机（Envelope Flux Onset Detector）。
/// 【设计原则】：遵循单一职责原则(SRP)与高可测试原则。
public struct OnsetDetectionAlgorithm: Sendable {
    private var noiseFloorRMS: Float = 0.015
    private var previousRMS: Float = 0.0
    private var lastTriggerTimestamp: TimeInterval = -10.0
    private let cooldownSeconds: TimeInterval

    /// 【业务意图】：构造基于瞬时能量跃升的拍手/木鱼/拨弦起音检测器。
    /// 【边界条件】：默认 110ms 不应期防止单次击打回声导致连触。
    /// 【副作用】：纯值构造，无副作用。
    public init(cooldownSeconds: TimeInterval = 0.110) {
        self.cooldownSeconds = max(0.05, cooldownSeconds)
    }

    /// 【业务意图】：重置自适应底噪均值与冷却期时间戳。
    /// 【边界条件】：幂等重置。
    /// 【副作用】：清零内部包络状态。
    public mutating func reset() {
        noiseFloorRMS = 0.015
        previousRMS = 0.0
        lastTriggerTimestamp = -10.0
    }

    /// 【业务意图】：分析当前缓冲片段均值响度（RMS），结合灵敏度系数判断是否发生真实声学起音脉冲。
    /// 【边界条件】：灵敏度范围 `0.1...1.0`（值越大触发门槛越低）；高灵敏环境下依然保留基础底噪门限以防风扇噪声误触。
    /// 【副作用】：更新慢速自适应底噪跟踪器。
    public mutating func processBuffer(
        rms: Float,
        timestamp: TimeInterval,
        sensitivity: Double = 0.65
    ) -> Bool {
        guard rms.isFinite, timestamp.isFinite else { return false }
        let safeRMS = max(0.0, rms)
        let sens = Float(min(max(sensitivity, 0.1), 1.0))

        // 灵敏度越低（0.1）门槛倍数越高，灵敏度高（1.0）则只需要较小的突发增量即可响应
        let thresholdMultiplier: Float = 4.6 - sens * 2.8 // 区间约 4.32 ~ 1.80
        let minAbsoluteFloor: Float = 0.048 - sens * 0.032 // 区间约 0.045 ~ 0.016
        let dynamicThreshold = max(minAbsoluteFloor, noiseFloorRMS * thresholdMultiplier)

        let flux = safeRMS - previousRMS
        let isCooldownElapsed = (timestamp - lastTriggerTimestamp) >= cooldownSeconds
        let detected = safeRMS > dynamicThreshold
            && flux > (dynamicThreshold * 0.42)
            && isCooldownElapsed

        if detected {
            lastTriggerTimestamp = timestamp
        } else {
            // 仅在非击打时段缓慢跟踪环境底噪
            noiseFloorRMS = noiseFloorRMS * 0.94 + min(safeRMS, 0.25) * 0.06
        }
        previousRMS = safeRMS
        return detected
    }
}

/// 【职责说明】：基于 `AVAudioEngine.inputNode` 与 `AVCaptureDevice` 的原生麦克风起音检测适配器，全流程仅在本地计算 RMS 能量并严格遵循隐私边界。
/// 【设计模式】：适配器模式（Hardware Capture Adapter）。
/// 【设计原则】：遵循单一职责原则(SRP)与里氏替换原则(LSP)，彻底保证无录音落盘与跨 iOS/Mac Catalyst 兼容。
public final class AVAudioEngineMicrophoneOnsetDetector: RhythmOnsetDetecting, @unchecked Sendable {
    private struct CaptureBox: @unchecked Sendable {
        var engine: AVAudioEngine?
    }

    private struct ListenerState: Sendable {
        var isListening: Bool = false
        var algorithm = OnsetDetectionAlgorithm()
        var capture = CaptureBox(engine: nil)
    }

    private let lock = OSAllocatedUnfairLock(initialState: ListenerState())

    /// 【业务意图】：初始化惰性麦克风采集适配器（构造时不触碰麦克风硬件及权限弹窗）。
    /// 【边界条件】：无副作用。
    /// 【副作用】：纯内存初始化。
    public init() {}

    deinit {
        stopListening()
    }

    /// 【业务意图】：同步读取当前麦克风系统权限状态。
    /// 【边界条件】：Mac Catalyst 与 iOS 17+ 均通过 `AVCaptureDevice.authorizationStatus(for: .audio)` 统一安全查询。
    /// 【副作用】：只读系统查询。
    public func currentPermissionStatus() -> MicrophonePermissionStatus {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            return .authorized
        case .denied, .restricted:
            return .denied
        case .notDetermined:
            return .notDetermined
        @unknown default:
            return .unavailable
        }
    }

    /// 【业务意图】：在用户主动选择「麦克风收音」时按需发起系统隐私授权。
    /// 【边界条件】：若拒绝则返回 `.denied`，供上层自动切回按键模式。
    /// 【副作用】：可能首次弹出系统麦克风权限确认框。
    public func requestPermission() async -> MicrophonePermissionStatus {
        let current = currentPermissionStatus()
        if current != .notDetermined {
            return current
        }
        let granted = await AVCaptureDevice.requestAccess(for: .audio)
        return granted ? .authorized : .denied
    }

    /// 【业务意图】：挂载本地音频输入 Tap 实时捕获拍手/乐器敲击起音时间戳。
    /// 【边界条件】：必须在权限 `.authorized` 时方可启动，否则抛出 `MicrophoneDetectorError.permissionDenied`；绝对不写入任何录音文件。
    /// 【副作用】：激活本地输入 `AVAudioEngine`。
    public func startListening(
        sensitivity: Double,
        onOnset: @escaping @Sendable (TimeInterval) -> Void,
        onLevel: @escaping @Sendable (Float) -> Void
    ) throws {
        guard currentPermissionStatus() == .authorized else {
            throw MicrophoneDetectorError.permissionDenied
        }

        stopListening()

        #if os(iOS) && !targetEnvironment(macCatalyst)
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(
                .playAndRecord,
                mode: .measurement,
                options: [.defaultToSpeaker, .allowBluetoothHFP, .mixWithOthers]
            )
            try session.setActive(true)
        } catch {
            throw MicrophoneDetectorError.audioInputUnavailable(error.localizedDescription)
        }
        #endif

        let engine = AVAudioEngine()
        let inputNode = engine.inputNode
        let format = inputNode.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            throw MicrophoneDetectorError.audioInputUnavailable("无效的本地音频输入通道")
        }

        let engineBox = CaptureBox(engine: engine)
        lock.withLock { state in
            state.algorithm.reset()
            state.isListening = true
            state.capture = engineBox
        }

        inputNode.installTap(onBus: 0, bufferSize: 512, format: format) { [weak self] buffer, _ in
            guard let self else { return }
            let frameLength = Int(buffer.frameLength)
            guard frameLength > 0, let channelData = buffer.floatChannelData?[0] else { return }

            var sumSq: Float = 0.0
            for i in 0..<frameLength {
                let s = channelData[i]
                sumSq += s * s
            }
            let rms = sqrtf(sumSq / Float(frameLength))
            let now = Date.timeIntervalSinceReferenceDate

            let triggered: Bool = self.lock.withLock { state in
                guard state.isListening else { return false }
                return state.algorithm.processBuffer(rms: rms, timestamp: now, sensitivity: sensitivity)
            }

            onLevel(min(max(rms * 4.5, 0), 1))
            if triggered {
                onOnset(now)
            }
        }

        do {
            engine.prepare()
            try engine.start()
        } catch {
            stopListening()
            throw MicrophoneDetectorError.audioInputUnavailable(error.localizedDescription)
        }
    }

    /// 【业务意图】：安全卸载输入 Tap 并停机释放本地麦克风。
    /// 【边界条件】：幂等安全调用。
    /// 【副作用】：释放音频采集会话占用的硬件资源。
    public func stopListening() {
        let removedBox: CaptureBox = lock.withLock { state in
            state.isListening = false
            let prev = state.capture
            state.capture = CaptureBox(engine: nil)
            return prev
        }
        if let eng = removedBox.engine {
            eng.inputNode.removeTap(onBus: 0)
            eng.stop()
            eng.reset()
        }
    }
}
