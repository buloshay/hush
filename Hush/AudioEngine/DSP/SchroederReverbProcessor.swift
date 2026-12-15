import Foundation

/// 【职责说明】：纯代码手写的立体声 Schroeder 全局混响总线处理器（PreDelay + 4 路并联带阻尼 Feedback Comb + 2 级串联全通扩散器），确保自然衰减、高密度尾音与绝对数值稳定性。
/// 【设计模式】：经典 Schroeder-Moorer 混响拓扑（Parallel Comb + Series Allpass Reverb Network）。
/// 【设计原则】：遵循单一职责原则(SRP)与实时音频线程零堆内存分配原则。
public final class SchroederReverbProcessor {
    /// 单个低通阻尼反馈梳状滤波器
    private struct CombFilter {
        var buffer: ContiguousArray<Float>
        var length: Int
        var index: Int = 0
        var filterStore: Float = 0.0

        init(maxCapacity: Int, defaultLength: Int) {
            self.buffer = ContiguousArray(repeating: 0.0, count: maxCapacity)
            self.length = min(maxCapacity, max(8, defaultLength))
        }

        mutating func updateLength(baseSamples44k: Double, sampleRate: Double) {
            let scaled = Int((baseSamples44k * (sampleRate / 44_100.0)).rounded())
            length = min(buffer.count, max(8, scaled))
            if index >= length { index = 0 }
        }

        @inline(__always)
        mutating func process(_ input: Float, feedback: Float, damp1: Float, damp2: Float) -> Float {
            let output = buffer[index]
            let safeOut = (abs(output) < 1e-24 || !output.isFinite) ? 0.0 : output
            filterStore = safeOut * damp2 + filterStore * damp1
            if abs(filterStore) < 1e-24 || !filterStore.isFinite {
                filterStore = 0.0
            }
            let nextVal = input + filterStore * feedback
            buffer[index] = (abs(nextVal) < 1e-24 || !nextVal.isFinite) ? 0.0 : nextVal
            index += 1
            if index >= length { index = 0 }
            return safeOut
        }

        mutating func reset() {
            for i in 0..<buffer.count { buffer[i] = 0.0 }
            index = 0
            filterStore = 0.0
        }
    }

    /// 单个全通扩散器
    private struct AllpassFilter {
        var buffer: ContiguousArray<Float>
        var length: Int
        var index: Int = 0

        init(maxCapacity: Int, defaultLength: Int) {
            self.buffer = ContiguousArray(repeating: 0.0, count: maxCapacity)
            self.length = min(maxCapacity, max(4, defaultLength))
        }

        mutating func updateLength(baseSamples44k: Double, sampleRate: Double) {
            let scaled = Int((baseSamples44k * (sampleRate / 44_100.0)).rounded())
            length = min(buffer.count, max(4, scaled))
            if index >= length { index = 0 }
        }

        @inline(__always)
        mutating func process(_ input: Float) -> Float {
            let bufOut = buffer[index]
            let safeBuf = (abs(bufOut) < 1e-24 || !bufOut.isFinite) ? 0.0 : bufOut
            let output = -input + safeBuf
            let stored = input + safeBuf * 0.5
            buffer[index] = (abs(stored) < 1e-24 || !stored.isFinite) ? 0.0 : stored
            index += 1
            if index >= length { index = 0 }
            return output.isFinite ? output : 0.0
        }

        mutating func reset() {
            for i in 0..<buffer.count { buffer[i] = 0.0 }
            index = 0
        }
    }

    // 预分配到 96kHz 以上全安全长度的基准数组上限
    private static let maxPreDelaySamples = 9_600   // ~100ms @ 96kHz
    private static let maxCombCapacity = 4_800      // ~3.5x 44.1k 基准
    private static let maxAllpassCapacity = 1_800
    private static let combBases44k: [Double] = [1_116, 1_277, 1_422, 1_557]
    private static let allpassBases44k: [Double] = [556, 225]
    private static let stereoSpreadSamples: Double = 23.0

    private var preDelayLeft: ContiguousArray<Float>
    private var preDelayRight: ContiguousArray<Float>
    private var preDelayWriteIndex: Int = 0

    private var combsLeft: [CombFilter]
    private var combsRight: [CombFilter]
    private var allpassesLeft: [AllpassFilter]
    private var allpassesRight: [AllpassFilter]

    private var smoothWetMix = SmoothParameter(initialValue: 0.0)
    private var smoothRoom = SmoothParameter(initialValue: 0.68)
    private var smoothDamp = SmoothParameter(initialValue: 0.45)
    private var smoothPreDelaySamples = SmoothParameter(initialValue: 864.0)
    private var configuredSampleRate: Double = 0.0
    private var tailEnergy: Float = 0.0

    /// 【业务意图】：一次性预分配全局混响所需全部立体声梳状、全通与预延时延迟线。
    /// 【边界条件】：所有数组均为定长预分配，后续处理全程零堆分配。
    /// 【副作用】：控制期分配约 ~280 KB 轻量连续浮点延迟工作区。
    public init() {
        self.preDelayLeft = ContiguousArray(repeating: 0.0, count: Self.maxPreDelaySamples)
        self.preDelayRight = ContiguousArray(repeating: 0.0, count: Self.maxPreDelaySamples)

        self.combsLeft = Self.combBases44k.map {
            CombFilter(maxCapacity: Self.maxCombCapacity, defaultLength: Int($0))
        }
        self.combsRight = Self.combBases44k.map {
            CombFilter(maxCapacity: Self.maxCombCapacity, defaultLength: Int($0 + Self.stereoSpreadSamples))
        }
        self.allpassesLeft = Self.allpassBases44k.map {
            AllpassFilter(maxCapacity: Self.maxAllpassCapacity, defaultLength: Int($0))
        }
        self.allpassesRight = Self.allpassBases44k.map {
            AllpassFilter(maxCapacity: Self.maxAllpassCapacity, defaultLength: Int($0 + Self.stereoSpreadSamples))
        }
    }

    /// 【业务意图】：对全局 Send 总线缓冲渲染立体声混响湿声输出到 `outLeft`/`outRight`。
    /// 【边界条件】：当 `config.isEnabled == false` 且 `wetMix` 与混响尾音能量俱归零时跳过全部延迟计算；严格限定最大梳状反馈 `<= 0.92` 确保绝对稳定。
    /// 【副作用】：覆写 `outLeft`/`outRight` 并推进全部分立延迟网络。
    public func process(
        sendLeft: UnsafePointer<Float>,
        sendRight: UnsafePointer<Float>,
        outLeft: UnsafeMutablePointer<Float>,
        outRight: UnsafeMutablePointer<Float>,
        frameCount: Int,
        sampleRate: Double,
        config: ReverbBusConfig
    ) {
        guard frameCount > 0, sampleRate > 0 else { return }
        ensureSampleRate(sampleRate)

        let targetWet: Float = config.isEnabled ? Float(config.wetMix) : 0.0
        smoothWetMix.setTarget(targetWet)
        smoothRoom.setTarget(Float(config.roomSize))
        smoothDamp.setTarget(Float(config.damping))
        let targetPreDelay = min(Double(Self.maxPreDelaySamples - 2), (config.preDelayMs * 0.001) * sampleRate)
        smoothPreDelaySamples.setTarget(Float(targetPreDelay))

        // 无湿声目标、平滑因子归零且内部残余尾音能量衰减完毕时安全休眠
        if targetWet < 0.0002 && smoothWetMix.value < 0.0002 && tailEnergy < 1e-5 {
            outLeft.initialize(repeating: 0.0, count: frameCount)
            outRight.initialize(repeating: 0.0, count: frameCount)
            return
        }

        let inputGain: Float = 0.018 * 4.0 // 4 路并行梳状输入归一化缩放，保留高动态余量
        var chunkMaxEnergy: Float = 0.0

        for i in 0..<frameCount {
            let sL = sendLeft[i].isFinite ? sendLeft[i] : 0.0
            let sR = sendRight[i].isFinite ? sendRight[i] : 0.0

            let wetGain = smoothWetMix.next()
            let room = smoothRoom.next()
            let damp = smoothDamp.next()
            let preDelayFrames = Int(smoothPreDelaySamples.next().rounded())

            // 严格钳位梳状反馈在 [0.35, 0.92] 保证 BIBO 稳定性
            let feedback = min(0.92, max(0.35, 0.28 + 0.64 * room))
            let damp1 = min(0.85, max(0.05, damp * 0.80))
            let damp2 = 1.0 - damp1

            // 预延时写入与延迟读取
            preDelayLeft[preDelayWriteIndex] = sL
            preDelayRight[preDelayWriteIndex] = sR
            let safePre = min(Self.maxPreDelaySamples - 1, max(0, preDelayFrames))
            let readIdx = (preDelayWriteIndex - safePre + Self.maxPreDelaySamples) % Self.maxPreDelaySamples
            let pdL = preDelayLeft[readIdx]
            let pdR = preDelayRight[readIdx]
            preDelayWriteIndex = (preDelayWriteIndex + 1) % Self.maxPreDelaySamples

            // 微微交融左右声道送入梳状网增强立体包围感
            let monoFeedL = (pdL * 0.85 + pdR * 0.15) * inputGain
            let monoFeedR = (pdR * 0.85 + pdL * 0.15) * inputGain

            var accL: Float = 0.0
            var accR: Float = 0.0
            for c in 0..<4 {
                accL += combsLeft[c].process(monoFeedL, feedback: feedback, damp1: damp1, damp2: damp2)
                accR += combsRight[c].process(monoFeedR, feedback: feedback, damp1: damp1, damp2: damp2)
            }

            // 两级串联全通扩散器抚平离散回声颗粒
            accL = allpassesLeft[0].process(accL)
            accL = allpassesLeft[1].process(accL)
            accR = allpassesRight[0].process(accR)
            accR = allpassesRight[1].process(accR)

            let finalL = accL * wetGain * 2.2
            let finalR = accR * wetGain * 2.2
            outLeft[i] = finalL.isFinite ? finalL : 0.0
            outRight[i] = finalR.isFinite ? finalR : 0.0
            chunkMaxEnergy = max(chunkMaxEnergy, max(abs(accL), abs(accR)))
        }

        tailEnergy = tailEnergy * 0.6 + chunkMaxEnergy * 0.4
    }

    /// 【业务意图】：清空全部延迟网络与残余能量标记。
    /// 【边界条件】：不释放预分配容量。
    /// 【副作用】：状态归零。
    public func reset() {
        for i in 0..<Self.maxPreDelaySamples {
            preDelayLeft[i] = 0.0
            preDelayRight[i] = 0.0
        }
        preDelayWriteIndex = 0
        for c in 0..<4 {
            combsLeft[c].reset()
            combsRight[c].reset()
        }
        for a in 0..<2 {
            allpassesLeft[a].reset()
            allpassesRight[a].reset()
        }
        tailEnergy = 0.0
    }

    // MARK: - 采样率重校准

    private func ensureSampleRate(_ sampleRate: Double) {
        guard abs(sampleRate - configuredSampleRate) > 1.0 else { return }
        configuredSampleRate = sampleRate
        smoothWetMix.configure(timeConstantSeconds: 0.030, sampleRate: sampleRate)
        smoothRoom.configure(timeConstantSeconds: 0.045, sampleRate: sampleRate)
        smoothDamp.configure(timeConstantSeconds: 0.045, sampleRate: sampleRate)
        smoothPreDelaySamples.configure(timeConstantSeconds: 0.045, sampleRate: sampleRate)

        for c in 0..<4 {
            combsLeft[c].updateLength(baseSamples44k: Self.combBases44k[c], sampleRate: sampleRate)
            combsRight[c].updateLength(baseSamples44k: Self.combBases44k[c] + Self.stereoSpreadSamples, sampleRate: sampleRate)
        }
        for a in 0..<2 {
            allpassesLeft[a].updateLength(baseSamples44k: Self.allpassBases44k[a], sampleRate: sampleRate)
            allpassesRight[a].updateLength(baseSamples44k: Self.allpassBases44k[a] + Self.stereoSpreadSamples, sampleRate: sampleRate)
        }
    }
}
