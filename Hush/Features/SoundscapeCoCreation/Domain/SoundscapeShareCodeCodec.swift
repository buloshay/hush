import Foundation

/// 【职责说明】：声景二进制分享码编解码异常枚举，精准区分空文本、前缀格式错误、Base64 损坏、不兼容高版本与 CRC-32 篡改校验失败。
/// 【设计模式】：强类型域错误枚举（Domain Error Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)与面向用户的双语可理解错误原则。
public enum SoundscapeShareCodeError: LocalizedError, Equatable, Sendable {
    case emptyInput
    case invalidPrefix
    case invalidBase64Encoding
    case corruptedHeader
    case unsupportedVersion(Int)
    case checksumMismatch
    case decompressionFailed
    case truncatedPayload
    case invalidLayerData
    case emptySoundscape

    public var errorDescription: String? {
        localizedDescription(isEnglish: false)
    }

    /// 【业务意图】：产出双语诊断文案，供导入页面即时给出修复指引。
    /// 【边界条件】：全分支显式覆盖。
    /// 【副作用】：纯只读格式化。
    public func localizedDescription(isEnglish: Bool) -> String {
        switch self {
        case .emptyInput:
            return isEnglish ? "Paste a Hush share code starting with HUSH1- first." : "请先粘贴以 HUSH1- 开头的声景分享码。"
        case .invalidPrefix:
            return isEnglish ? "Unrecognized share code prefix (expected HUSH1-)." : "未识别的分享码前缀，完整分享码应以 HUSH1- 开头。"
        case .invalidBase64Encoding:
            return isEnglish ? "The share code characters appear incomplete or damaged." : "分享码字符编码不完整或包含非法字符，请重新复制整段分享码。"
        case .corruptedHeader:
            return isEnglish ? "Invalid binary header inside share code." : "分享码二进制文件头损坏，无法识别。"
        case .unsupportedVersion(let ver):
            return isEnglish
                ? "Share code format v\(ver) requires a newer version of Hush."
                : "分享码格式版本 v\(ver) 高于当前支持版本（v1），请升级 Hush 后重试。"
        case .checksumMismatch:
            return isEnglish
                ? "CRC-32 integrity check failed — the code was edited or truncated."
                : "CRC-32 完整性校验失败：分享码在复制过程中可能被改动或截断。"
        case .decompressionFailed:
            return isEnglish ? "Failed to decompress share code payload." : "分享码 zlib 压缩荷载解压失败，数据可能已损坏。"
        case .truncatedPayload:
            return isEnglish ? "Unexpected end of data inside share code." : "分享码内容不完整，末端字节缺失。"
        case .invalidLayerData:
            return isEnglish ? "Unrecognized sound layer parameter in share code." : "分享码中的声层参数格式异常，无法解析。"
        case .emptySoundscape:
            return isEnglish ? "Cannot encode or import an empty soundscape with zero sound layers." : "无法编码或导入不包含任何声层的空白声景。"
        }
    }
}

/// 【职责说明】：纯 Swift 无外部依赖的声景紧凑二进制分享码编解码器（`HUSH1-<Base64URL>`），内置 zlib 自适应压缩与 IEEE 802.3 CRC-32 完整性防篡改校验。
/// 【设计模式】：紧凑二进制编解码器（Binary Codec + Envelope Checksum）。
/// 【设计原则】：遵循单一职责原则(SRP)与纯函数确定性原则，完整保留 23 路声源、双耳节拍、通道 DSP 效果链、全局 Schroeder 混响及 Remix 署名。
public enum SoundscapeShareCodeCodec: Sendable {
    /// 当前分享码版本前缀
    public static let sharePrefix = "HUSH1-"
    /// 二进制魔数 `"HS"`
    private static let magicByte0: UInt8 = 0x48
    private static let magicByte1: UInt8 = 0x53
    /// 当前二进制 Wire 协议版本号
    public static let currentFormatVersion: UInt8 = 1

    private struct HeaderFlags: OptionSet {
        let rawValue: UInt8
        static let compressed = HeaderFlags(rawValue: 1 << 0)
        static let hasReverb = HeaderFlags(rawValue: 1 << 1)
        static let hasAttribution = HeaderFlags(rawValue: 1 << 2)
    }

    // MARK: - 公开编码 / 解码 / 剪贴板文本提取接口

    /// 【业务意图】：将任意声景（含自定义声层、微观设计参数、DSP 链、全局混响与 Remix 血缘署名）编码为带 CRC-32 校验的紧凑分享码 `HUSH1-...`。
    /// 【边界条件】：声层为空时抛出 `.emptySoundscape`；所有浮点数按工程精度安全量化为紧凑定长整型。
    /// 【副作用】：纯内存序列化，无磁盘或网络副作用。
    public static func encode(_ soundscape: Soundscape) throws -> String {
        guard !soundscape.layers.isEmpty else {
            throw SoundscapeShareCodeError.emptySoundscape
        }

        var rawBody = Data()
        writeUUID(soundscape.id, to: &rawBody)
        writeShortString(soundscape.name, maxBytes: 120, to: &rawBody)
        writeShortString(soundscape.subtitle, maxBytes: 240, to: &rawBody)

        let reverb = soundscape.reverbConfig
        if let reverb {
            writeReverb(reverb, to: &rawBody)
        }
        if let attribution = soundscape.remixAttribution {
            writeAttribution(attribution, to: &rawBody)
        }

        let orderedLayers = Array(soundscape.layers.sorted { $0.sortOrder < $1.sortOrder }.prefix(24))
        rawBody.append(UInt8(orderedLayers.count))
        for layer in orderedLayers {
            writeLayer(layer, to: &rawBody)
        }

        var flags: HeaderFlags = []
        if reverb != nil { flags.insert(.hasReverb) }
        if soundscape.remixAttribution != nil { flags.insert(.hasAttribution) }

        var finalBody = rawBody
        if rawBody.count >= 48,
           let compressed = try? (rawBody as NSData).compressed(using: .zlib) as Data,
           compressed.count < rawBody.count {
            finalBody = compressed
            flags.insert(.compressed)
        }

        var packet = Data()
        packet.append(magicByte0)
        packet.append(magicByte1)
        packet.append(currentFormatVersion)
        packet.append(flags.rawValue)
        packet.append(finalBody)

        let crc = crc32(packet)
        appendUInt32(crc, to: &packet)

        return sharePrefix + base64URLEncode(packet)
    }

    /// 【业务意图】：从原始或混杂社交文案内提取、校验并解码 `HUSH1-...` 分享码为不可变领域模型 `Soundscape`。
    /// 【边界条件】：强制检验 Prefix、最小长度、魔数、版本号及 CRC-32 校验和；任何篡改或高版本均抛出精准错误类型。
    /// 【副作用】：纯计算解析。
    public static func decode(from rawInput: String) throws -> Soundscape {
        let extracted = extractShareCode(from: rawInput)
        let candidate = (extracted ?? rawInput).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !candidate.isEmpty else {
            throw SoundscapeShareCodeError.emptyInput
        }
        guard candidate.hasPrefix(sharePrefix) else {
            throw SoundscapeShareCodeError.invalidPrefix
        }
        let bodyToken = String(candidate.dropFirst(sharePrefix.count))
        guard !bodyToken.isEmpty, let packet = base64URLDecode(bodyToken) else {
            throw SoundscapeShareCodeError.invalidBase64Encoding
        }

        // 4 字节头 + 至少 1 字节体 + 4 字节 CRC-32
        guard packet.count >= 9 else {
            throw SoundscapeShareCodeError.truncatedPayload
        }

        let bytes = [UInt8](packet)
        guard bytes[0] == magicByte0, bytes[1] == magicByte1 else {
            throw SoundscapeShareCodeError.corruptedHeader
        }
        let version = bytes[2]
        guard version == currentFormatVersion else {
            throw SoundscapeShareCodeError.unsupportedVersion(Int(version))
        }

        let contentSlice = Data(bytes[0..<(bytes.count - 4)])
        let expectedCRC = readUInt32(bytes, offset: bytes.count - 4)
        let actualCRC = crc32(contentSlice)
        guard expectedCRC == actualCRC else {
            throw SoundscapeShareCodeError.checksumMismatch
        }

        let flags = HeaderFlags(rawValue: bytes[3])
        let encodedBody = Data(bytes[4..<(bytes.count - 4)])
        let plainBody: Data
        if flags.contains(.compressed) {
            guard let decompressed = try? (encodedBody as NSData).decompressed(using: .zlib) as Data else {
                throw SoundscapeShareCodeError.decompressionFailed
            }
            plainBody = decompressed
        } else {
            plainBody = encodedBody
        }

        var cursor = BinaryCursor(data: plainBody)
        let id = try cursor.readUUID()
        let name = try cursor.readShortString()
        let subtitle = try cursor.readShortString()

        let reverb: ReverbBusConfig? = flags.contains(.hasReverb) ? try readReverb(&cursor) : nil
        let attribution: SoundscapeRemixAttribution? = flags.contains(.hasAttribution) ? try readAttribution(&cursor) : nil

        let layerCount = Int(try cursor.readUInt8())
        guard layerCount > 0, layerCount <= 32 else {
            throw SoundscapeShareCodeError.invalidLayerData
        }

        var layers: [SoundLayer] = []
        layers.reserveCapacity(layerCount)
        for idx in 0..<layerCount {
            let layer = try readLayer(&cursor, sortOrder: idx)
            layers.append(layer)
        }

        return Soundscape(
            id: id,
            name: name,
            subtitle: subtitle,
            layers: layers,
            isFavorite: false,
            isBuiltIn: false,
            reverbConfig: reverb,
            remixAttribution: attribution
        )
    }

    /// 【业务意图】：从整段聊天文案或剪贴板富文本中容错提取 `HUSH1-...` 分享码片段（忽略换行与前后说明字样）。
    /// 【边界条件】：不存在合法前缀时返回 `nil`。
    /// 【副作用】：纯字符串扫描。
    public static func extractShareCode(from text: String) -> String? {
        guard let prefixRange = text.range(of: sharePrefix) else { return nil }
        let suffix = text[prefixRange.lowerBound...]
        var collected = ""
        for scalar in suffix.unicodeScalars {
            let v = scalar.value
            let isBase64URL = (v >= 65 && v <= 90) // A-Z
                || (v >= 97 && v <= 122) // a-z
                || (v >= 48 && v <= 57) // 0-9
                || scalar == "-" || scalar == "_" || scalar == "="
            if isBase64URL {
                collected.unicodeScalars.append(scalar)
            } else if CharacterSet.whitespacesAndNewlines.contains(scalar) {
                if collected.count > sharePrefix.count {
                    break
                }
            } else {
                break
            }
        }
        return collected.hasPrefix(sharePrefix) ? collected : nil
    }

    /// 【业务意图】：构建适合通过 iOS / macOS 系统分享面板发送的图文纯文本卡片。
    /// 【边界条件】：包含声景名称、活跃声源数量及可一键识别的 `HUSH1-...` 分享码。
    /// 【副作用】：纯只读。
    public static func formattedShareText(for soundscape: Soundscape, code: String, isEnglish: Bool) -> String {
        let activeCount = soundscape.layers.filter { !$0.isMuted }.count
        if isEnglish {
            return """
            [Hush · Soundscape Share] \(soundscape.name) (\(activeCount) active layers)
            Copy the full code below and paste into Hush → Import Share Code:
            \(code)
            """
        }
        return """
        「Hush · 声屿」声景配方分享：\(soundscape.name)（\(activeCount) 轨声层）
        复制下方整段口令并在 Hush「导入分享码」中一键还原：
        \(code)
        """
    }

    // MARK: - 内部二进制字段编解码实现

    private static let orderedSoundKinds = SoundKind.allCases

    private static func writeLayer(_ layer: SoundLayer, to out: inout Data) {
        let kindIndex = UInt8(orderedSoundKinds.firstIndex(of: layer.kind) ?? 0)
        out.append(kindIndex)

        var layerFlags: UInt8 = 0
        if layer.isMuted { layerFlags |= 1 << 0 }
        if layer.binauralCarrierHz != nil || layer.binauralBeatHz != nil { layerFlags |= 1 << 1 }
        if let dsp = layer.dspConfig, dsp.hasActiveProcessing || !dsp.isBypassed { layerFlags |= 1 << 2 }
        if let design = layer.designParams, design != .neutral { layerFlags |= 1 << 3 }
        if layer.customSoundName != nil { layerFlags |= 1 << 4 }
        out.append(layerFlags)

        appendUInt16(quantizeUnit(layer.volume), to: &out)
        appendUInt16(quantizeSignedUnit(layer.pan), to: &out)
        appendUInt16(quantizeUnit(layer.tone), to: &out)

        if (layerFlags & (1 << 1)) != 0 {
            appendUInt16(quantizeRange(layer.binauralCarrierHz ?? 200.0, min: 80.0, max: 500.0), to: &out)
            appendUInt16(quantizeRange(layer.binauralBeatHz ?? 10.0, min: 0.5, max: 40.0), to: &out)
        }
        if (layerFlags & (1 << 2)) != 0, let dsp = layer.dspConfig {
            writeDSP(dsp, to: &out)
        }
        if (layerFlags & (1 << 3)) != 0, let design = layer.designParams {
            appendUInt16(quantizeUnit(design.param0), to: &out)
            appendUInt16(quantizeUnit(design.param1), to: &out)
            appendUInt16(quantizeUnit(design.param2), to: &out)
            appendUInt16(quantizeUnit(design.param3), to: &out)
        }
        if (layerFlags & (1 << 4)) != 0, let customName = layer.customSoundName {
            writeShortString(customName, maxBytes: 80, to: &out)
        }
    }

    private static func readLayer(_ cursor: inout BinaryCursor, sortOrder: Int) throws -> SoundLayer {
        let kindIndex = Int(try cursor.readUInt8())
        guard kindIndex >= 0, kindIndex < orderedSoundKinds.count else {
            throw SoundscapeShareCodeError.invalidLayerData
        }
        let kind = orderedSoundKinds[kindIndex]
        let layerFlags = try cursor.readUInt8()

        let volume = dequantizeUnit(try cursor.readUInt16())
        let pan = dequantizeSignedUnit(try cursor.readUInt16())
        let tone = dequantizeUnit(try cursor.readUInt16())
        let isMuted = (layerFlags & (1 << 0)) != 0

        var carrierHz: Double?
        var beatHz: Double?
        if (layerFlags & (1 << 1)) != 0 {
            carrierHz = dequantizeRange(try cursor.readUInt16(), min: 80.0, max: 500.0)
            beatHz = dequantizeRange(try cursor.readUInt16(), min: 0.5, max: 40.0)
        }

        let dspConfig: ChannelDSPConfig? = ((layerFlags & (1 << 2)) != 0) ? try readDSP(&cursor) : nil

        var designParams: SoundDesignParameterSet?
        if (layerFlags & (1 << 3)) != 0 {
            designParams = SoundDesignParameterSet(
                param0: dequantizeUnit(try cursor.readUInt16()),
                param1: dequantizeUnit(try cursor.readUInt16()),
                param2: dequantizeUnit(try cursor.readUInt16()),
                param3: dequantizeUnit(try cursor.readUInt16())
            )
        }

        let customName: String? = ((layerFlags & (1 << 4)) != 0) ? try cursor.readShortString() : nil

        return SoundLayer(
            kind: kind,
            volume: volume,
            pan: pan,
            tone: tone,
            isMuted: isMuted,
            sortOrder: sortOrder,
            binauralCarrierHz: carrierHz,
            binauralBeatHz: beatHz,
            designParams: designParams,
            dspConfig: dspConfig,
            customSoundName: customName
        )
    }

    private static func writeDSP(_ dsp: ChannelDSPConfig, to out: inout Data) {
        var mask: UInt8 = 0
        if dsp.isBypassed { mask |= 1 << 0 }
        if !dsp.eq.isBypassed { mask |= 1 << 1 }
        if !dsp.dynamics.isBypassed { mask |= 1 << 2 }
        if !dsp.spatial.isBypassed { mask |= 1 << 3 }
        if dsp.dynamics.gateEnabled { mask |= 1 << 4 }
        out.append(mask)
        appendUInt16(quantizeUnit(dsp.reverbSend), to: &out)

        if !dsp.eq.isBypassed {
            appendUInt16(quantizeRange(dsp.eq.lowShelfFreqHz, min: 40.0, max: 500.0), to: &out)
            appendUInt16(quantizeRange(dsp.eq.lowShelfGainDB, min: -12.0, max: 12.0), to: &out)
            appendUInt16(quantizeRange(dsp.eq.midPeakFreqHz, min: 200.0, max: 6_000.0), to: &out)
            appendUInt16(quantizeRange(dsp.eq.midPeakGainDB, min: -12.0, max: 12.0), to: &out)
            appendUInt16(quantizeRange(dsp.eq.midPeakQ, min: 0.4, max: 8.0), to: &out)
            appendUInt16(quantizeRange(dsp.eq.highShelfFreqHz, min: 1_500.0, max: 14_000.0), to: &out)
            appendUInt16(quantizeRange(dsp.eq.highShelfGainDB, min: -12.0, max: 12.0), to: &out)
        }
        if !dsp.dynamics.isBypassed {
            appendUInt16(quantizeRange(dsp.dynamics.compressorThresholdDB, min: -40.0, max: 0.0), to: &out)
            appendUInt16(quantizeRange(dsp.dynamics.compressorRatio, min: 1.0, max: 12.0), to: &out)
            appendUInt16(quantizeRange(dsp.dynamics.attackMs, min: 1.0, max: 100.0), to: &out)
            appendUInt16(quantizeRange(dsp.dynamics.releaseMs, min: 20.0, max: 800.0), to: &out)
            appendUInt16(quantizeRange(dsp.dynamics.gateThresholdDB, min: -80.0, max: -10.0), to: &out)
        }
        if !dsp.spatial.isBypassed {
            appendUInt16(quantizeSignedUnit(dsp.spatial.azimuth), to: &out)
            appendUInt16(quantizeRange(dsp.spatial.stereoWidth, min: 0.0, max: 2.0), to: &out)
            appendUInt16(quantizeUnit(dsp.spatial.binauralDecorrelation), to: &out)
        }
    }

    private static func readDSP(_ cursor: inout BinaryCursor) throws -> ChannelDSPConfig {
        let mask = try cursor.readUInt8()
        let isBypassed = (mask & (1 << 0)) != 0
        let eqActive = (mask & (1 << 1)) != 0
        let dynActive = (mask & (1 << 2)) != 0
        let spaActive = (mask & (1 << 3)) != 0
        let gateEnabled = (mask & (1 << 4)) != 0
        let reverbSend = dequantizeUnit(try cursor.readUInt16())

        let eq: ChannelEQConfig
        if eqActive {
            eq = ChannelEQConfig(
                isBypassed: false,
                lowShelfFreqHz: dequantizeRange(try cursor.readUInt16(), min: 40.0, max: 500.0),
                lowShelfGainDB: dequantizeRange(try cursor.readUInt16(), min: -12.0, max: 12.0),
                midPeakFreqHz: dequantizeRange(try cursor.readUInt16(), min: 200.0, max: 6_000.0),
                midPeakGainDB: dequantizeRange(try cursor.readUInt16(), min: -12.0, max: 12.0),
                midPeakQ: dequantizeRange(try cursor.readUInt16(), min: 0.4, max: 8.0),
                highShelfFreqHz: dequantizeRange(try cursor.readUInt16(), min: 1_500.0, max: 14_000.0),
                highShelfGainDB: dequantizeRange(try cursor.readUInt16(), min: -12.0, max: 12.0)
            )
        } else {
            eq = .default
        }

        let dynamics: ChannelDynamicsConfig
        if dynActive {
            dynamics = ChannelDynamicsConfig(
                isBypassed: false,
                compressorThresholdDB: dequantizeRange(try cursor.readUInt16(), min: -40.0, max: 0.0),
                compressorRatio: dequantizeRange(try cursor.readUInt16(), min: 1.0, max: 12.0),
                attackMs: dequantizeRange(try cursor.readUInt16(), min: 1.0, max: 100.0),
                releaseMs: dequantizeRange(try cursor.readUInt16(), min: 20.0, max: 800.0),
                gateEnabled: gateEnabled,
                gateThresholdDB: dequantizeRange(try cursor.readUInt16(), min: -80.0, max: -10.0)
            )
        } else {
            dynamics = .default
        }

        let spatial: ChannelSpatialConfig
        if spaActive {
            spatial = ChannelSpatialConfig(
                isBypassed: false,
                azimuth: dequantizeSignedUnit(try cursor.readUInt16()),
                stereoWidth: dequantizeRange(try cursor.readUInt16(), min: 0.0, max: 2.0),
                binauralDecorrelation: dequantizeUnit(try cursor.readUInt16())
            )
        } else {
            spatial = .default
        }

        return ChannelDSPConfig(
            isBypassed: isBypassed,
            eq: eq,
            dynamics: dynamics,
            spatial: spatial,
            reverbSend: reverbSend
        )
    }

    private static func writeReverb(_ r: ReverbBusConfig, to out: inout Data) {
        out.append(r.isEnabled ? 1 : 0)
        appendUInt16(quantizeUnit(r.wetMix), to: &out)
        appendUInt16(quantizeRange(r.roomSize, min: 0.10, max: 0.95), to: &out)
        appendUInt16(quantizeRange(r.preDelayMs, min: 0.0, max: 80.0), to: &out)
        appendUInt16(quantizeUnit(r.damping), to: &out)
    }

    private static func readReverb(_ cursor: inout BinaryCursor) throws -> ReverbBusConfig {
        let enabled = try cursor.readUInt8() != 0
        return ReverbBusConfig(
            isEnabled: enabled,
            wetMix: dequantizeUnit(try cursor.readUInt16()),
            roomSize: dequantizeRange(try cursor.readUInt16(), min: 0.10, max: 0.95),
            preDelayMs: dequantizeRange(try cursor.readUInt16(), min: 0.0, max: 80.0),
            damping: dequantizeUnit(try cursor.readUInt16())
        )
    }

    private static func writeAttribution(_ attr: SoundscapeRemixAttribution, to out: inout Data) {
        if let sid = attr.sourceSoundscapeID {
            out.append(1)
            writeUUID(sid, to: &out)
        } else {
            out.append(0)
        }
        writeShortString(attr.sourceTitle, maxBytes: 120, to: &out)
        writeShortString(attr.originalCreatorName, maxBytes: 80, to: &out)
        out.append(UInt8(min(max(attr.remixDepth, 0), 255)))
        let trail = Array(attr.lineageTrail.prefix(6))
        out.append(UInt8(trail.count))
        for item in trail {
            writeShortString(item, maxBytes: 60, to: &out)
        }
    }

    private static func readAttribution(_ cursor: inout BinaryCursor) throws -> SoundscapeRemixAttribution {
        let hasSID = try cursor.readUInt8() != 0
        let sid: UUID? = hasSID ? try cursor.readUUID() : nil
        let sourceTitle = try cursor.readShortString()
        let creatorName = try cursor.readShortString()
        let depth = Int(try cursor.readUInt8())
        let trailCount = Int(try cursor.readUInt8())
        guard trailCount <= 12 else { throw SoundscapeShareCodeError.invalidLayerData }
        var trail: [String] = []
        trail.reserveCapacity(trailCount)
        for _ in 0..<trailCount {
            trail.append(try cursor.readShortString())
        }
        return SoundscapeRemixAttribution(
            sourceSoundscapeID: sid,
            sourceTitle: sourceTitle,
            originalCreatorName: creatorName,
            remixDepth: depth,
            lineageTrail: trail
        )
    }

    // MARK: - 量化与底层字节工具

    private static func quantizeUnit(_ value: Double) -> UInt16 {
        quantizeRange(value, min: 0.0, max: 1.0)
    }

    private static func dequantizeUnit(_ raw: UInt16) -> Double {
        dequantizeRange(raw, min: 0.0, max: 1.0)
    }

    private static func quantizeSignedUnit(_ value: Double) -> UInt16 {
        quantizeRange(value, min: -1.0, max: 1.0)
    }

    private static func dequantizeSignedUnit(_ raw: UInt16) -> Double {
        dequantizeRange(raw, min: -1.0, max: 1.0)
    }

    private static func quantizeRange(_ value: Double, min minVal: Double, max maxVal: Double) -> UInt16 {
        let safe = value.isFinite ? Swift.min(Swift.max(value, minVal), maxVal) : minVal
        let norm = (safe - minVal) / Swift.max(1e-9, maxVal - minVal)
        return UInt16((norm * 65535.0).rounded())
    }

    private static func dequantizeRange(_ raw: UInt16, min minVal: Double, max maxVal: Double) -> Double {
        let norm = Double(raw) / 65535.0
        return minVal + norm * (maxVal - minVal)
    }

    private static func writeUUID(_ uuid: UUID, to out: inout Data) {
        let tuple = uuid.uuid
        withUnsafeBytes(of: tuple) { out.append(contentsOf: $0) }
    }

    private static func writeShortString(_ string: String, maxBytes: Int, to out: inout Data) {
        var utf8 = Data(string.utf8)
        if utf8.count > maxBytes {
            utf8 = Data(utf8.prefix(maxBytes))
        }
        out.append(UInt8(utf8.count))
        out.append(utf8)
    }

    private static func appendUInt16(_ value: UInt16, to out: inout Data) {
        out.append(UInt8((value >> 8) & 0xFF))
        out.append(UInt8(value & 0xFF))
    }

    private static func appendUInt32(_ value: UInt32, to out: inout Data) {
        out.append(UInt8((value >> 24) & 0xFF))
        out.append(UInt8((value >> 16) & 0xFF))
        out.append(UInt8((value >> 8) & 0xFF))
        out.append(UInt8(value & 0xFF))
    }

    private static func readUInt32(_ bytes: [UInt8], offset: Int) -> UInt32 {
        (UInt32(bytes[offset]) << 24)
            | (UInt32(bytes[offset + 1]) << 16)
            | (UInt32(bytes[offset + 2]) << 8)
            | UInt32(bytes[offset + 3])
    }

    private static func base64URLEncode(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private static func base64URLDecode(_ token: String) -> Data? {
        var std = token
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let remainder = std.count % 4
        if remainder > 0 {
            std += String(repeating: "=", count: 4 - remainder)
        }
        return Data(base64Encoded: std)
    }

    /// 纯 Swift 实现的 IEEE 802.3 CRC-32（多项式 `0xEDB88320`），零外部依赖
    public static func crc32(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFF_FFFF
        for byte in data {
            crc ^= UInt32(byte)
            for _ in 0..<8 {
                if (crc & 1) != 0 {
                    crc = (crc >> 1) ^ 0xEDB8_8320
                } else {
                    crc >>= 1
                }
            }
        }
        return ~crc
    }

    private struct BinaryCursor {
        private let bytes: [UInt8]
        private var offset: Int = 0

        init(data: Data) {
            self.bytes = [UInt8](data)
        }

        mutating func readUInt8() throws -> UInt8 {
            guard offset < bytes.count else { throw SoundscapeShareCodeError.truncatedPayload }
            let val = bytes[offset]
            offset += 1
            return val
        }

        mutating func readUInt16() throws -> UInt16 {
            guard offset + 2 <= bytes.count else { throw SoundscapeShareCodeError.truncatedPayload }
            let val = (UInt16(bytes[offset]) << 8) | UInt16(bytes[offset + 1])
            offset += 2
            return val
        }

        mutating func readUUID() throws -> UUID {
            guard offset + 16 <= bytes.count else { throw SoundscapeShareCodeError.truncatedPayload }
            let slice = Array(bytes[offset..<(offset + 16)])
            offset += 16
            let tuple: uuid_t = (
                slice[0], slice[1], slice[2], slice[3],
                slice[4], slice[5], slice[6], slice[7],
                slice[8], slice[9], slice[10], slice[11],
                slice[12], slice[13], slice[14], slice[15]
            )
            return UUID(uuid: tuple)
        }

        mutating func readShortString() throws -> String {
            let count = Int(try readUInt8())
            guard offset + count <= bytes.count else { throw SoundscapeShareCodeError.truncatedPayload }
            let sub = Data(bytes[offset..<(offset + count)])
            offset += count
            return String(decoding: sub, as: UTF8.self)
        }
    }
}
