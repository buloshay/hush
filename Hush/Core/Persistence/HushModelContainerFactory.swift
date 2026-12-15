import Foundation
import SwiftData

/// 【职责说明】：集中装配 SwiftData Schema 与 `ModelContainer`，支持生产磁盘存储与测试内存容器切换。
/// 【设计模式】：工厂模式（Factory Pattern）。
/// 【设计原则】：遵循单一职责原则(SRP)与依赖倒置原则(DIP)，统一管理全部 `@Model` 注册清单。
public enum HushModelContainerFactory {
    /// 【业务意图】：创建配置完毕的 SwiftData `ModelContainer` 实例。
    /// 【边界条件】：当 `inMemory` 为 `true` 时数据仅驻留内存，适用于单元测试与 SwiftUI 预览；磁盘异常时向上抛错由容器优雅降级。
    /// 【副作用】：在磁盘模式首次调用时创建或打开本地 SQLite 存储文件。
    public static func makeContainer(inMemory: Bool = false) throws -> ModelContainer {
        let schema = Schema([
            SoundscapeEntity.self,
            SoundLayerEntity.self,
            FocusSessionEntity.self,
            CustomSoundEntity.self,
            ProgramProgressEntity.self,
            AchievementUnlockEntity.self
        ])
        let configuration = ModelConfiguration(
            "HushAcousticStore",
            schema: schema,
            isStoredInMemoryOnly: inMemory,
            cloudKitDatabase: .none
        )
        return try ModelContainer(for: schema, configurations: [configuration])
    }
}
