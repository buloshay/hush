import Foundation
import os

/// 【职责说明】：承载某一时刻从混音内核抽取并经手写 Radix-2 FFT 计算得到的实时声学频谱、立体声波形与三频段能量快照。
/// 【设计模式】：不可变遥测值对象（Telemetry Snapshot Value Object）。
/// 【设计原则】：遵循单一职责原则(SRP)与 Swift 6 并发安全原则(`Sendable`)。
public struct AudioSpectrumFrame: Sendable, Equatable {
    /// 捕获帧时的主机单调参考时间戳（秒）
    public let timestamp: TimeInterval
    /// 音频采样率（Hz）
    public let sampleRate: Double
    /// 归一化对数听觉频谱柱能量（默认 48 段，范围 0.0...1.0）
    public let spectrumBands: [Float]
    /// 左声道降采样实时示波波形（128 点，范围 -1.0...1.0）
    public let waveformLeft: [Float]
    /// 右声道降采样实时示波波形（128 点，范围 -1.0...1.0）
    public let waveformRight: [Float]
    /// 低频段能量（20Hz ~ 250Hz，范围 0.0...1.0）
    public let lowBandEnergy: Float
    /// 中频段能量（250Hz ~ 2000Hz，范围 0.0...1.0）
    public let midBandEnergy: Float
    /// 高频段能量（2000Hz ~ 16000Hz，范围 0.0...1.0）
    public let highBandEnergy: Float
    /// 总体均方根响度（0.0...1.0）
    public let rmsLevel: Float
    /// 总体峰值电平（0.0...1.0）
    public let peakLevel: Float
    /// 指示当前是否为真实运行中的混音输出信号（非空载静默态）
    public let isRealSignalActive: Bool

    /// 【业务意图】：提供静音/未启动状态的标准空帧常量，供冷启动及节能暂停时安全回退。
    /// 【边界条件】：默认输出 48 段零频谱与 128 点零示波波形。
    /// 【副作用】：静态只读常量，无副作用。
    public static let silent = AudioSpectrumFrame(
        timestamp: 0,
        sampleRate: 48_000,
        spectrumBands: Array(repeating: 0, count: 48),
        waveformLeft: Array(repeating: 0, count: 128),
        waveformRight: Array(repeating: 0, count: 128),
        lowBandEnergy: 0,
        midBandEnergy: 0,
        highBandEnergy: 0,
        rmsLevel: 0,
        peakLevel: 0,
        isRealSignalActive: false
    )

    /// 【业务意图】：构建经过区间保护的实时声学频谱帧快照。
    /// 【边界条件】：自动钳位频段与波形长度，并将非有限数值替换为 0。
    /// 【副作用】：纯值构造，无副作用。
    public init(
        timestamp: TimeInterval,
        sampleRate: Double,
        spectrumBands: [Float],
        waveformLeft: [Float],
        waveformRight: [Float],
        lowBandEnergy: Float,
        midBandEnergy: Float,
        highBandEnergy: Float,
        rmsLevel: Float,
        peakLevel: Float,
        isRealSignalActive: Bool
    ) {
        self.timestamp = timestamp
        self.sampleRate = max(8_000, sampleRate)
        self.spectrumBands = spectrumBands.map { $0.isFinite ? min(max($0, 0), 1) : 0 }
        self.waveformLeft = waveformLeft.map { $0.isFinite ? min(max($0, -1), 1) : 0 }
        self.waveformRight = waveformRight.map { $0.isFinite ? min(max($0, -1), 1) : 0 }
        self.lowBandEnergy = lowBandEnergy.isFinite ? min(max(lowBandEnergy, 0), 1) : 0
        self.midBandEnergy = midBandEnergy.isFinite ? min(max(midBandEnergy, 0), 1) : 0
        self.highBandEnergy = highBandEnergy.isFinite ? min(max(highBandEnergy, 0), 1) : 0
        self.rmsLevel = rmsLevel.isFinite ? min(max(rmsLevel, 0), 1) : 0
        self.peakLevel = peakLevel.isFinite ? min(max(peakLevel, 0), 1) : 0
        self.isRealSignalActive = isRealSignalActive
    }
}

/// 【职责说明】：纯 Swift 手写迭代式 Cooley-Tukey Radix-2 FFT 引擎与对数听觉频段聚合器，零第三方与 Accelerate 依赖。
/// 【设计模式】：无状态数值算法引擎（Stateless Numeric DSP Algorithm）。
/// 【设计原则】：遵循单一职责原则(SRP)、开闭原则(OCP)与高可测试性原则。
public struct HushRadix2FFT: Sendable {
    /// FFT 变换点数（保证为 2 的幂次）
    public let fftSize: Int
    /// 预先计算的 Hann 窗系数表（已归一化相干增益）
    private let hannWindow: [Float]
    /// 预先计算的蝶形旋转因子实部表（按每级蝶形步长平铺缓存）
    private let twiddleCos: [Float]
    /// 预先计算的蝶形旋转因子虚部表
    private let twiddleSin: [Float]
    /// 预先计算的位反转索引置换表
    private let bitReverseIndices: [Int]

    /// 【业务意图】：构造指定 2 的幂次点数的手写 Radix-2 FFT 实例并预热查找表。
    /// 【边界条件】：若传入非 2 的幂次或小于 16 的尺寸，自动向下/向上规整为合法 2 的幂次（最小 16，最大 4096）。
    /// 【副作用】：初始化一次性构建窗函数与旋转因子查找表，运行期零重复三角计算。
    public init(fftSize: Int = 1024) {
        let clamped = min(max(fftSize, 16), 4096)
        var pow2 = 16
        while pow2 < clamped {
            pow2 <<= 1
        }
        self.fftSize = pow2

        // 1. 预计算 Hann 窗，并记录窗函数平均幅值以补偿能量损失
        var window = [Float](repeating: 0, count: pow2)
        let denom = Float(pow2 - 1)
        for i in 0..<pow2 {
            window[i] = 0.5 * (1.0 - cos(2.0 * Float.pi * Float(i) / denom))
        }
        self.hannWindow = window

        // 2. 预计算位反转表
        let log2N = Int(log2(Double(pow2)).rounded())
        var bitRev = [Int](repeating: 0, count: pow2)
        for i in 0..<pow2 {
            var rev = 0
            var x = i
            for _ in 0..<log2N {
                rev = (rev << 1) | (x & 1)
                x >>= 1
            }
            bitRev[i] = rev
        }
        self.bitReverseIndices = bitRev

        // 3. 预计算半周期旋转因子表 W_N^k = cos(2*pi*k/N) - i*sin(2*pi*k/N)
        let halfN = pow2 / 2
        var cosTable = [Float](repeating: 0, count: halfN)
        var sinTable = [Float](repeating: 0, count: halfN)
        for k in 0..<halfN {
            let angle = -2.0 * Float.pi * Float(k) / Float(pow2)
            cosTable[k] = cos(angle)
            sinTable[k] = sin(angle)
        }
        self.twiddleCos = cosTable
        self.twiddleSin = sinTable
    }

    /// 【业务意图】：执行原位 Cooley-Tukey 迭代式 Radix-2 复数离散傅里叶变换（时域 → 频域）。
    /// 【边界条件】：要求 `real.count == fftSize` 且 `imag.count == fftSize`；越界时安全静默返回。
    /// 【副作用】：原地覆写 `real` 与 `imag` 为复数频谱结果。
    public func transform(real: inout [Float], imag: inout [Float]) {
        guard real.count == fftSize, imag.count == fftSize else { return }

        // 位反转重排
        for i in 0..<fftSize {
            let j = bitReverseIndices[i]
            if i < j {
                real.swapAt(i, j)
                imag.swapAt(i, j)
            }
        }

        // 迭代蝶形运算：子块尺寸从 2 倍增至 fftSize
        var size = 2
        while size <= fftSize {
            let halfSize = size >> 1
            let twiddleStep = fftSize / size

            var blockStart = 0
            while blockStart < fftSize {
                var twiddleIdx = 0
                for k in 0..<halfSize {
                    let evenIdx = blockStart + k
                    let oddIdx = evenIdx + halfSize

                    let wr = twiddleCos[twiddleIdx]
                    let wi = twiddleSin[twiddleIdx]
                    let oddR = real[oddIdx]
                    let oddI = imag[oddIdx]

                    let tr = oddR * wr - oddI * wi
                    let ti = oddR * wi + oddI * wr

                    let er = real[evenIdx]
                    let ei = imag[evenIdx]

                    real[evenIdx] = er + tr
                    imag[evenIdx] = ei + ti
                    real[oddIdx] = er - tr
                    imag[oddIdx] = ei - ti

                    twiddleIdx += twiddleStep
                }
                blockStart += size
            }
            size <<= 1
        }
    }

    /// 【业务意图】：对输入实数单声道 PCM 样本加 Hann 窗后计算归一化单边幅度谱（长度 `fftSize / 2 + 1`）。
    /// 【边界条件】：样本不足 `fftSize` 自动零填充，超过时取尾部最新 `fftSize` 样本。
    /// 【副作用】：纯计算，无副作用。
    public func magnitudeSpectrum(monoSamples: [Float]) -> [Float] {
        var real = [Float](repeating: 0, count: fftSize)
        var imag = [Float](repeating: 0, count: fftSize)

        let startOffset = max(0, monoSamples.count - fftSize)
        let copyCount = min(monoSamples.count, fftSize)
        for i in 0..<copyCount {
            let s = monoSamples[startOffset + i]
            let safeSample = s.isFinite ? s : 0
            real[i] = safeSample * hannWindow[i]
        }

        transform(real: &real, imag: &imag)

        // Hann 窗相干增益为 0.5，双边谱合并需再乘 2 -> 除以 (fftSize * 0.25)（DC/Nyquist 除外）
        let halfBins = fftSize / 2
        var magnitudes = [Float](repeating: 0, count: halfBins + 1)
        let interiorNorm = 4.0 / Float(fftSize)
        let edgeNorm = 2.0 / Float(fftSize)

        for k in 0...halfBins {
            let re = real[k]
            let im = imag[k]
            let mag = hypotf(re, im)
            let norm = (k == 0 || k == halfBins) ? edgeNorm : interiorNorm
            magnitudes[k] = mag * norm
        }
        return magnitudes
    }

    /// 【业务意图】：从单声道正弦/复杂波形中检测主频（Hz），结合三点抛物线插值获得亚 Bin 精度（专用于声学校准与单测验证）。
    /// 【边界条件】：采样率 <= 0 或全静音输入时返回 `0.0`。
    /// 【副作用】：纯计算，无副作用。
    public func dominantFrequencyHz(monoSamples: [Float], sampleRate: Double) -> Double {
        guard sampleRate > 0 else { return 0.0 }
        let mags = magnitudeSpectrum(monoSamples: monoSamples)
        guard mags.count > 3 else { return 0.0 }

        var peakBin = 1
        var peakVal: Float = 0.0
        for bin in 1..<(mags.count - 1) {
            if mags[bin] > peakVal {
                peakVal = mags[bin]
                peakBin = bin
            }
        }
        guard peakVal > 1e-6 else { return 0.0 }

        // 三点对数/幅值抛物线插值消除离散栅栏效应
        let alpha = Double(mags[peakBin - 1])
        let beta = Double(mags[peakBin])
        let gamma = Double(mags[peakBin + 1])
        let denom = alpha - 2.0 * beta + gamma
        let delta: Double
        if abs(denom) > 1e-9 {
            delta = min(max(0.5 * (alpha - gamma) / denom, -0.5), 0.5)
        } else {
            delta = 0.0
        }
        let fractionalBin = Double(peakBin) + delta
        return fractionalBin * (sampleRate / Double(fftSize))
    }

    /// 【业务意图】：将线性 FFT 幅度谱按人耳对数频标（30Hz ~ 16kHz）归并为指定数量频谱柱，并计算低/中/高频三段能量均值。
    /// 【边界条件】：`bandCount` 自动钳位至 `8...128`；采用感知对数 dB 压缩确保白噪、风声与谐振音均层次分明。
    /// 【副作用】：纯计算，无副作用。
    public func computeLogBands(
        magnitudes: [Float],
        sampleRate: Double,
        bandCount: Int = 48
    ) -> (bands: [Float], low: Float, mid: Float, high: Float) {
        let count = min(max(bandCount, 8), 128)
        guard sampleRate > 0, magnitudes.count > 2 else {
            return (Array(repeating: 0, count: count), 0, 0, 0)
        }

        let nyquist = sampleRate * 0.5
        let minFreq = 30.0
        let maxFreq = min(16_000.0, nyquist * 0.96)
        let binHz = sampleRate / Double(fftSize)

        var bands = [Float](repeating: 0, count: count)
        for idx in 0..<count {
            let t0 = Double(idx) / Double(count)
            let t1 = Double(idx + 1) / Double(count)
            let f0 = minFreq * pow(maxFreq / minFreq, t0)
            let f1 = minFreq * pow(maxFreq / minFreq, t1)

            let b0 = max(1, Int(floor(f0 / binHz)))
            let b1 = min(magnitudes.count - 1, max(b0, Int(ceil(f1 / binHz))))

            var peak: Float = 0.0
            var sum: Float = 0.0
            for b in b0...b1 {
                let m = magnitudes[b]
                peak = max(peak, m)
                sum += m
            }
            let avg = sum / Float(max(1, b1 - b0 + 1))
            let blended = peak * 0.65 + avg * 0.35

            // 对高频做微弱感知 tilt 补偿（约 +3dB/oct），使粉红/白噪柱高均衡美观
            let tiltBoost = Float(1.0 + t0 * 1.15)
            let amplitude = max(1e-6, blended * tiltBoost)
            let db = 20.0 * log10f(amplitude)
            // 将 -64dB ~ -4dB 映射到 0.0...1.0
            let normalized = min(max((db + 64.0) / 60.0, 0.0), 1.0)
            bands[idx] = normalized
        }

        let lowEnergy = averageBandEnergy(magnitudes: magnitudes, binHz: binHz, minHz: 20, maxHz: 250)
        let midEnergy = averageBandEnergy(magnitudes: magnitudes, binHz: binHz, minHz: 250, maxHz: 2_000)
        let highEnergy = averageBandEnergy(magnitudes: magnitudes, binHz: binHz, minHz: 2_000, maxHz: min(16_000, nyquist))

        return (bands, lowEnergy, midEnergy, highEnergy)
    }

    private func averageBandEnergy(
        magnitudes: [Float],
        binHz: Double,
        minHz: Double,
        maxHz: Double
    ) -> Float {
        guard maxHz > minHz, binHz > 0 else { return 0 }
        let startBin = max(1, Int(floor(minHz / binHz)))
        let endBin = min(magnitudes.count - 1, max(startBin, Int(ceil(maxHz / binHz))))
        var energySum: Float = 0.0
        for b in startBin...endBin {
            let m = magnitudes[b]
            energySum += m * m
        }
        let rms = sqrtf(energySum / Float(max(1, endBin - startBin + 1)))
        let db = 20.0 * log10f(max(1e-6, rms * 1.8))
        return min(max((db + 62.0) / 56.0, 0.0), 1.0)
    }
}

/// 【职责说明】：挂载在 `AudioMixerKernel` 主输出末端的零堆分配无锁环形 PCM 抽头与实时 FFT 帧提取器。
/// 【设计模式】：双端无锁 SPSC 环形缓冲桥接器（Lock-Free Ring Buffer Tap）。
/// 【设计原则】：遵循单一职责原则(SRP)与实时音频线程绝对零阻塞、零内存分配原则。
public final class AudioPCMAnalysisTap: @unchecked Sendable {
    /// 环形缓冲总容量（2048 采样点，足以支撑 1024 点重叠加窗 FFT）
    public static let ringCapacity: Int = 2048

    private struct ControlFlags: Sendable {
        var isEnabled: Bool = false
        var writeCursor: Int = 0
        var totalWrittenSamples: UInt64 = 0
        var sampleRate: Double = 48_000.0
        var lastWriteTimestamp: TimeInterval = 0.0
    }

    private let lock = OSAllocatedUnfairLock(initialState: ControlFlags())
    private let ringLeft: UnsafeMutablePointer<Float>
    private let ringRight: UnsafeMutablePointer<Float>
    private let fftEngine: HushRadix2FFT

    // 仅由 UI / 消费端互斥使用的状态平滑器
    private let consumerLock = OSAllocatedUnfairLock(initialState: [Float](repeating: 0, count: 48))

    /// 【业务意图】：初始化零分配环形 PCM 采样缓冲区与手写 1024 点 FFT 分析器。
    /// 【边界条件】：默认关闭抽头（`isEnabled = false`），无可视化页打开时耗时可忽略。
    /// 【副作用】：一次性预分配 2048×2 个 `Float` 原生内存槽位。
    public init(fftSize: Int = 1024) {
        self.ringLeft = .allocate(capacity: Self.ringCapacity)
        self.ringRight = .allocate(capacity: Self.ringCapacity)
        self.ringLeft.initialize(repeating: 0, count: Self.ringCapacity)
        self.ringRight.initialize(repeating: 0, count: Self.ringCapacity)
        self.fftEngine = HushRadix2FFT(fftSize: fftSize)
    }

    deinit {
        ringLeft.deinitialize(count: Self.ringCapacity)
        ringLeft.deallocate()
        ringRight.deinitialize(count: Self.ringCapacity)
        ringRight.deallocate()
    }

    /// 【业务意图】：查询当前 PCM 抽头是否处于启用采样状态。
    /// 【边界条件】：原子只读查询。
    /// 【副作用】：无副作用。
    public var isEnabled: Bool {
        lock.withLock { $0.isEnabled }
    }

    /// 【业务意图】：控制是否激活环形缓冲区采集；退出可视化页或切后台时立即关闭以彻底消除多余开销。
    /// 【边界条件】：禁用时同步清零平滑残留。
    /// 【副作用】：更新采样启用标志。
    public func setEnabled(_ enabled: Bool) {
        lock.withLock { state in
            state.isEnabled = enabled
        }
        if !enabled {
            consumerLock.withLock { smoothed in
                for i in 0..<smoothed.count {
                    smoothed[i] = 0
                }
            }
        }
    }

    /// 【业务意图】：供音频渲染线程调用：若抽头已启用且未发生锁竞争，则零分配拷贝本切片尾部立体声 PCM 样本至环形缓冲。
    /// 【边界条件】：`frameCount <= 0` 或 `isEnabled == false` 直接返回；使用 `withLockIfAvailable` 永不阻塞音频线程。
    /// 【副作用】：覆写预分配环形数组内元素。
    public func writeFromAudioThread(
        left: UnsafePointer<Float>,
        right: UnsafePointer<Float>,
        frameCount: Int,
        sampleRate: Double
    ) {
        guard frameCount > 0 else { return }
        _ = lock.withLockIfAvailableUnchecked { state in
            guard state.isEnabled else { return }
            let countToCopy = min(frameCount, Self.ringCapacity)
            let srcStart = frameCount - countToCopy
            var cursor = state.writeCursor
            for i in 0..<countToCopy {
                ringLeft[cursor] = left[srcStart + i]
                ringRight[cursor] = right[srcStart + i]
                cursor += 1
                if cursor >= Self.ringCapacity {
                    cursor = 0
                }
            }
            state.writeCursor = cursor
            state.totalWrittenSamples &+= UInt64(countToCopy)
            state.sampleRate = sampleRate > 0 ? sampleRate : 48_000.0
            state.lastWriteTimestamp = Date.timeIntervalSinceReferenceDate
        }
    }

    /// 【业务意图】：在 UI 或测试线程提取最新立体声波形与实时手写 FFT 频谱帧。
    /// 【边界条件】：未开启抽头或无写入样本时返回 `.silent`；支持 8~128 任意柱数。
    /// 【副作用】：内部更新消费端起落平滑包络缓存以保障 60fps 视觉流畅性。
    public func captureLatestFrame(bandCount: Int = 48) -> AudioSpectrumFrame {
        let clampedBands = min(max(bandCount, 8), 128)
        let fftN = fftEngine.fftSize
        var leftCopy = [Float](repeating: 0, count: fftN)
        var rightCopy = [Float](repeating: 0, count: fftN)

        let meta: (enabled: Bool, written: UInt64, sampleRate: Double, timestamp: TimeInterval) = lock.withLockUnchecked { state in
            guard state.isEnabled, state.totalWrittenSamples > 0 else {
                return (state.isEnabled, state.totalWrittenSamples, state.sampleRate, state.lastWriteTimestamp)
            }
            var readIdx = (state.writeCursor - fftN + Self.ringCapacity) % Self.ringCapacity
            for i in 0..<fftN {
                leftCopy[i] = ringLeft[readIdx]
                rightCopy[i] = ringRight[readIdx]
                readIdx += 1
                if readIdx >= Self.ringCapacity {
                    readIdx = 0
                }
            }
            return (true, state.totalWrittenSamples, state.sampleRate, state.lastWriteTimestamp)
        }

        guard meta.enabled, meta.written > 0 else {
            return .silent
        }

        // 构造单声道合路序列与降采样 128 点示波序列
        var mono = [Float](repeating: 0, count: fftN)
        var rmsSqSum: Float = 0.0
        var peakVal: Float = 0.0
        for i in 0..<fftN {
            let l = leftCopy[i]
            let r = rightCopy[i]
            let m = 0.5 * (l + r)
            mono[i] = m
            rmsSqSum += m * m
            peakVal = max(peakVal, max(abs(l), abs(r)))
        }

        let rms = min(max(sqrtf(rmsSqSum / Float(fftN)), 0), 1)
        let peak = min(max(peakVal, 0), 1)

        let wavePoints = 128
        let strideStep = max(1, fftN / wavePoints)
        var waveL = [Float](repeating: 0, count: wavePoints)
        var waveR = [Float](repeating: 0, count: wavePoints)
        for i in 0..<wavePoints {
            let srcIdx = min(fftN - 1, i * strideStep)
            waveL[i] = leftCopy[srcIdx]
            waveR[i] = rightCopy[srcIdx]
        }

        let magnitudes = fftEngine.magnitudeSpectrum(monoSamples: mono)
        let (rawBands, lowEnergy, midEnergy, highEnergy) = fftEngine.computeLogBands(
            magnitudes: magnitudes,
            sampleRate: meta.sampleRate,
            bandCount: clampedBands
        )

        // 起音快（0.58）、释音柔（0.76）的指数视觉平滑包络
        let smoothedBands: [Float] = consumerLock.withLock { cache in
            if cache.count != clampedBands {
                cache = rawBands
                return cache
            }
            for i in 0..<clampedBands {
                let target = rawBands[i]
                let prev = cache[i]
                let coeff: Float = target >= prev ? 0.58 : 0.76
                cache[i] = prev * (1.0 - coeff) + target * coeff
            }
            return cache
        }

        return AudioSpectrumFrame(
            timestamp: meta.timestamp,
            sampleRate: meta.sampleRate,
            spectrumBands: smoothedBands,
            waveformLeft: waveL,
            waveformRight: waveR,
            lowBandEnergy: lowEnergy,
            midBandEnergy: midEnergy,
            highBandEnergy: highEnergy,
            rmsLevel: rms,
            peakLevel: peak,
            isRealSignalActive: rms > 1e-5 || peak > 1e-5
        )
    }
}
