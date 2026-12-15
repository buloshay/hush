import Foundation

/// 【职责说明】：表示用户创建或系统预设的完整声景预设，由多个有序声层组成。
/// 【设计模式】：聚合根（Aggregate Root），统一维护所属 `SoundLayer` 集合的业务完整性。
/// 【设计原则】：遵循单一职责原则(SRP)与值语义并发安全原则(`Sendable`)，与底层存储实现完全解耦。
public struct Soundscape: Identifiable, Codable, Equatable, Sendable {
    /// 声景唯一标识符
    public let id: UUID
    /// 声景名称
    public var name: String
    /// 副标题或氛围描述
    public var subtitle: String
    /// 有序声层集合
    public var layers: [SoundLayer]
    /// 是否被用户收藏
    public var isFavorite: Bool
    /// 是否为内置出厂预设
    public var isBuiltIn: Bool
    /// 全局混响总线预设配置（可选，未配置时回退关闭状态）
    public var reverbConfig: ReverbBusConfig?
    /// 可选共创/改编署名血缘信息（向后兼容旧版缺省为 `nil`）
    public var remixAttribution: SoundscapeRemixAttribution?
    /// 创建时间
    public let createdAt: Date
    /// 最近更新时间
    public var updatedAt: Date

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case subtitle
        case layers
        case isFavorite
        case isBuiltIn
        case reverbConfig
        case remixAttribution
        case createdAt
        case updatedAt
    }

    /// 【业务意图】：初始化完整的声景聚合模型，确保声层按 `sortOrder` 稳定排列。
    /// 【边界条件】：若传入空名称则回退为默认名称 `"未命名声景"`；输入 `layers` 会自动按 `sortOrder` 升序规范化。
    /// 【副作用】：纯内存对象构建，无外部副作用。
    public init(
        id: UUID = UUID(),
        name: String,
        subtitle: String = "",
        layers: [SoundLayer] = [],
        isFavorite: Bool = false,
        isBuiltIn: Bool = false,
        reverbConfig: ReverbBusConfig? = nil,
        remixAttribution: SoundscapeRemixAttribution? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        self.id = id
        self.name = trimmedName.isEmpty ? "未命名声景" : trimmedName
        self.subtitle = subtitle
        self.layers = layers.sorted { $0.sortOrder < $1.sortOrder }
        self.isFavorite = isFavorite
        self.isBuiltIn = isBuiltIn
        self.reverbConfig = reverbConfig
        self.remixAttribution = remixAttribution
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    /// 【业务意图】：向后兼容反序列化，旧版 JSON 无 `reverbConfig` / `remixAttribution` 时回退 `nil`。
    /// 【边界条件】：使用 `decodeIfPresent`。
    /// 【副作用】：纯解码构造。
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try c.decode(UUID.self, forKey: .id),
            name: try c.decode(String.self, forKey: .name),
            subtitle: try c.decodeIfPresent(String.self, forKey: .subtitle) ?? "",
            layers: try c.decodeIfPresent([SoundLayer].self, forKey: .layers) ?? [],
            isFavorite: try c.decodeIfPresent(Bool.self, forKey: .isFavorite) ?? false,
            isBuiltIn: try c.decodeIfPresent(Bool.self, forKey: .isBuiltIn) ?? false,
            reverbConfig: try c.decodeIfPresent(ReverbBusConfig.self, forKey: .reverbConfig),
            remixAttribution: try c.decodeIfPresent(SoundscapeRemixAttribution.self, forKey: .remixAttribution),
            createdAt: try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date(),
            updatedAt: try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
        )
    }

    /// 【业务意图】：解析当前声景有效的全局混响配置，未显式配置时默认关闭。
    /// 【边界条件】：始终返回合法 `ReverbBusConfig`。
    /// 【副作用】：纯计算。
    public var resolvedReverbConfig: ReverbBusConfig {
        reverbConfig ?? .off
    }
}
