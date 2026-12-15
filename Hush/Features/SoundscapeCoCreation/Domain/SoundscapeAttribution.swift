import Foundation

/// 【职责说明】：记录声景共创与 Remix 派生链的轻量不可变署名值对象（纯本地随分享码携带，不涉任何服务器上传）。
/// 【设计模式】：不可变值对象与血缘追溯链（Immutable Lineage Value Object）。
/// 【设计原则】：遵循单一职责原则(SRP)、值语义并发安全(`Sendable`)及零隐私采集边界约束。
public struct SoundscapeRemixAttribution: Codable, Equatable, Hashable, Sendable {
    /// 上游来源声景的唯一标识符（可选，兼容外部手写配方）
    public let sourceSoundscapeID: UUID?
    /// 上游来源声景的标题快照
    public let sourceTitle: String
    /// 原始作者或上一级编排者署名（本地昵称或官方策展人）
    public let originalCreatorName: String
    /// 当前作品在衍生链中所处代数（`0` 表示原创，`1` 表示一次改编，逐级递增）
    public let remixDepth: Int
    /// 有序传承署名轨迹（自最早已知源起，最多保留最近 6 跳，避免超长膨胀）
    public let lineageTrail: [String]
    /// 本次 Remix 派生时间戳
    public let remixedAt: Date

    /// 【业务意图】：构建一条干净、规范化的声景改编署名记录。
    /// 【边界条件】：空作者或空源标题自动补齐兜底文本；`remixDepth` 下限 `0`，`lineageTrail` 自动裁切至 6 跳以内。
    /// 【副作用】：纯值构造，无外部副作用。
    public init(
        sourceSoundscapeID: UUID? = nil,
        sourceTitle: String,
        originalCreatorName: String,
        remixDepth: Int = 1,
        lineageTrail: [String] = [],
        remixedAt: Date = Date()
    ) {
        let cleanTitle = sourceTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanCreator = originalCreatorName.trimmingCharacters(in: .whitespacesAndNewlines)
        self.sourceSoundscapeID = sourceSoundscapeID
        self.sourceTitle = cleanTitle.isEmpty ? "声屿声景" : cleanTitle
        self.originalCreatorName = cleanCreator.isEmpty ? "声屿旅人" : cleanCreator
        self.remixDepth = max(0, remixDepth)

        var normalizedTrail = lineageTrail
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        if normalizedTrail.isEmpty {
            normalizedTrail = [self.originalCreatorName]
        }
        if normalizedTrail.count > 6 {
            normalizedTrail = Array(normalizedTrail.suffix(6))
        }
        self.lineageTrail = normalizedTrail
        self.remixedAt = remixedAt
    }

    /// 【业务意图】：在当前署名基础上继续派生下一代 Remix，追加创作者轨迹并递增 `remixDepth`。
    /// 【边界条件】：连续同一作者重复保存时不冗余叠加连续重复节点，仍真实记录最新来源标题与时间戳。
    /// 【副作用】：纯值转换。
    public func nextGeneration(
        fromSourceID: UUID,
        sourceTitle: String,
        newCreatorName: String,
        now: Date = Date()
    ) -> SoundscapeRemixAttribution {
        let cleanCreator = newCreatorName.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveCreator = cleanCreator.isEmpty ? "我的创作" : cleanCreator
        var nextTrail = lineageTrail
        if nextTrail.last != effectiveCreator {
            nextTrail.append(effectiveCreator)
        }
        return SoundscapeRemixAttribution(
            sourceSoundscapeID: fromSourceID,
            sourceTitle: sourceTitle,
            originalCreatorName: originalCreatorName,
            remixDepth: remixDepth + 1,
            lineageTrail: nextTrail,
            remixedAt: now
        )
    }

    /// 【业务意图】：产出双语友好的血缘追溯摘要文案（如 `"改编自 · 雨夜书斋 · 原作 山间旅人 (第 2 代)"`）。
    /// 【边界条件】：无外部状态依赖，适配极简卡片徽章与分享详情展示。
    /// 【副作用】：纯只读字符串构造。
    public func formattedSummary(isEnglish: Bool) -> String {
        let trailText = lineageTrail.joined(separator: " → ")
        if isEnglish {
            return "Remixed from “\(sourceTitle)” · by \(originalCreatorName) (Gen \(remixDepth) · \(trailText))"
        }
        return "改编自「\(sourceTitle)」· 原作 \(originalCreatorName)（第 \(remixDepth) 代 · \(trailText)）"
    }
}
