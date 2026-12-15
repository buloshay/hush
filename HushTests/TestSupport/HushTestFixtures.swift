import Foundation
@testable import Hush

/// 【职责说明】：统一提供声景、声层、会话、自定义声音、疗愈档案、破坏性内容载荷与信号指标计算的测试数据工厂。
/// 【设计模式】：对象母厂（Object Mother）+ 测试数据构建器（Fixture Builder）。
/// 【设计原则】：遵循单一职责原则(SRP)与零外部可变状态原则（全确定性构造）。
public enum SharedTestFixtures {
    /// 基准固定时间点：2026-12-07 09:00:00 UTC
    public static let referenceDate: Date = makeUTCDate(year: 2026, month: 12, day: 7, hour: 9, minute: 0)

    /// 构造严格 UTC 公历时间点，消除宿主机时区差异导致的日历断言波动
    public static func makeUTCDate(
        year: Int,
        month: Int,
        day: Int,
        hour: Int = 12,
        minute: Int = 0,
        second: Int = 0
    ) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let components = DateComponents(year: year, month: month, day: day, hour: hour, minute: minute, second: second)
        return calendar.date(from: components)!
    }

    /// 获取 UTC 公历实例
    public static var utcCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal
    }

    /// 构造覆盖指定个数（最多 23 种）独立声源的测试声层数组
    public static func makeDistinctLayers(count: Int, volume: Double = 0.55) -> [SoundLayer] {
        let all = SoundKind.allCases
        guard count > 0 else { return [] }
        return (0..<count).map { idx in
            let kind = all[idx % all.count]
            let pan = Double((idx % 5) - 2) * 0.35
            return SoundLayer(
                kind: kind,
                volume: volume,
                pan: pan,
                tone: 0.48,
                isMuted: false,
                sortOrder: idx,
                binauralCarrierHz: kind == .binauralBeats ? 200.0 : nil,
                binauralBeatHz: kind == .binauralBeats ? 10.0 : nil,
                designParams: SoundDesignParameterSet(param0: 0.25, param1: 0.5, param2: 0.45, param3: 0.35),
                dspConfig: .default
            )
        }
    }

    /// 构造单套测试用自定义声景
    public static func makeSoundscape(
        id: UUID = UUID(),
        name: String = "测试静夜松风",
        layers: [SoundLayer] = makeDistinctLayers(count: 3),
        isBuiltIn: Bool = false,
        reverbConfig: ReverbBusConfig = .intimateWoodRoom
    ) -> Soundscape {
        Soundscape(
            id: id,
            name: name,
            subtitle: "Test Fixture",
            layers: layers,
            isFavorite: false,
            isBuiltIn: isBuiltIn,
            reverbConfig: reverbConfig,
            createdAt: referenceDate,
            updatedAt: referenceDate
        )
    }

    /// 构造指定模式的标准历史会话记录
    public static func makeSession(
        mode: SessionMode = .focus,
        minutes: Int = 25,
        daysAgo: Int = 0,
        status: SessionCompletionStatus = .completed,
        soundscapeID: UUID? = nil,
        tuningHz: Int? = nil,
        rhythmBPM: Int? = nil,
        rhythmScore: Int? = nil
    ) -> FocusSession {
        let start = referenceDate.addingTimeInterval(TimeInterval(-daysAgo * 86_400))
        let secs = max(0, minutes * 60)
        return FocusSession(
            mode: mode,
            soundscapeID: soundscapeID,
            soundscapeName: "测试声景-\(mode.rawValue)",
            plannedDurationSeconds: secs,
            actualDurationSeconds: secs,
            startedAt: start,
            endedAt: start.addingTimeInterval(TimeInterval(secs)),
            status: status,
            breathingCycles: mode == .breathing ? 8 : nil,
            rhythmBPM: mode == .rhythm ? (rhythmBPM ?? 96) : nil,
            rhythmAccuracyScore: mode == .rhythm ? (rhythmScore ?? 92) : nil,
            soundBathTuningHz: mode == .soundBath ? (tuningHz ?? 432) : nil
        )
    }

    /// 构造指定数量的自定义声音设计配方
    public static func makeCustomSound(
        index: Int = 0,
        baseKind: SoundKind = .rain
    ) -> CustomSound {
        CustomSound(
            name: "测试声音设计 #\(index)",
            notes: "Benchmark fixture",
            baseKind: baseKind,
            volume: 0.62,
            tone: 0.48,
            designParams: SoundDesignParameterSet(param0: 0.3, param1: 0.6, param2: 0.4, param3: 0.5),
            dspConfig: ChannelDSPConfig(
                isBypassed: false,
                eq: ChannelEQConfig(isBypassed: false, lowShelfFreqHz: 110, lowShelfGainDB: 2.0, midPeakFreqHz: 900, midPeakGainDB: -1.5, midPeakQ: 1.2, highShelfFreqHz: 5200, highShelfGainDB: 1.0),
                dynamics: ChannelDynamicsConfig(isBypassed: false, compressorThresholdDB: -14, compressorRatio: 3.0, attackMs: 12, releaseMs: 120, gateEnabled: false, gateThresholdDB: -55),
                spatial: ChannelSpatialConfig(isBypassed: false, azimuth: 0.15, stereoWidth: 1.25, binauralDecorrelation: 0.35),
                reverbSend: 0.35
            ),
            createdAt: referenceDate,
            updatedAt: referenceDate
        )
    }

    /// 生成大数据量压测与备份性能基准档案集（默认 500 条会话 + 50 套声景 + 20 份自定义声音）
    public static func makeLargeScaleDataset(
        sessionCount: Int = 500,
        soundscapeCount: Int = 50,
        customSoundCount: Int = 20
    ) -> (soundscapes: [Soundscape], sessions: [FocusSession], customSounds: [CustomSound]) {
        let kinds = SoundKind.allCases
        let soundscapes = (0..<soundscapeCount).map { idx in
            let k1 = kinds[idx % kinds.count]
            let k2 = kinds[(idx + 3) % kinds.count]
            let layers = [
                SoundLayer(kind: k1, volume: 0.65, pan: -0.2, tone: 0.5, isMuted: false, sortOrder: 0),
                SoundLayer(kind: k2, volume: 0.45, pan: 0.2, tone: 0.48, isMuted: false, sortOrder: 1)
            ]
            return makeSoundscape(name: "压测定制声景 #\(idx)", layers: layers)
        }
        let modes = SessionMode.allCases
        let sessions = (0..<sessionCount).map { idx in
            let ss = soundscapes[idx % soundscapes.count]
            let mode = modes[idx % modes.count]
            return makeSession(
                mode: mode,
                minutes: 15 + (idx % 45),
                daysAgo: idx % 90,
                soundscapeID: ss.id,
                tuningHz: mode == .soundBath ? [432, 440, 528][idx % 3] : nil,
                rhythmBPM: 80 + (idx % 60),
                rhythmScore: 75 + (idx % 25)
            )
        }
        let customSounds = (0..<customSoundCount).map { idx in
            makeCustomSound(index: idx, baseKind: kinds[idx % kinds.count])
        }
        return (soundscapes, sessions, customSounds)
    }

    /// 构造局部损坏的 JSON 内容包原始载荷（供容错降级与迁移测试使用）
    public static func makeCorruptedContentPayloads() -> ContentPackRawPayloads {
        ContentPackRawPayloads(
            manifestData: Data("{\"schemaVersion\":1,\"packID\":\"bad-fixture\",\"packVersion\":\"1.0\"}".utf8),
            soundscapesData: Data("{not_valid_json".utf8),
            programsData: Data("[]".utf8),
            storiesData: Data("{\"broken\":true}".utf8),
            breathingScriptsData: nil,
            achievementsData: Data("null".utf8)
        )
    }
}

/// 【职责说明】：轻量音频数字信号质量度量工具（RMS 能量、峰值幅值、有限性与直流偏移检测）。
/// 【设计模式】：无状态分析工具（Stateless DSP Metric Analyzer）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public enum SharedTestSignalMetrics {
    public struct Stats: Equatable, Sendable {
        public let rms: Float
        public let peakAbs: Float
        public let dcOffset: Float
        public let allFinite: Bool
    }

    /// 统计声道切片的能量、峰值与有限性特征
    public static func analyze(_ samples: [Float]) -> Stats {
        guard !samples.isEmpty else {
            return Stats(rms: 0, peakAbs: 0, dcOffset: 0, allFinite: true)
        }
        var sumSq: Double = 0
        var sum: Double = 0
        var maxAbs: Float = 0
        var finite = true
        for s in samples {
            if !s.isFinite {
                finite = false
                continue
            }
            let a = abs(s)
            if a > maxAbs { maxAbs = a }
            sum += Double(s)
            sumSq += Double(s) * Double(s)
        }
        let n = Double(samples.count)
        return Stats(
            rms: Float(sqrt(sumSq / n)),
            peakAbs: maxAbs,
            dcOffset: Float(sum / n),
            allFinite: finite
        )
    }
}
