import Foundation

/// 【职责说明】：可插拔视觉主题工厂注册表，统一管理默认四套及运行时扩展注册的新主题工厂，确保开闭原则（新增主题零修改核心调度代码）。
/// 【设计模式】：注册表模式（Factory Registry）+ 开闭原则（OCP）。
/// 【设计原则】：遵循开闭原则(OCP)、依赖倒置原则(DIP)与单一职责原则(SRP)。
@MainActor
public final class HushThemeRegistry {
    private var factoriesByID: [String: HushDesignFactoryProtocol] = [:]
    private var orderedIDs: [String] = []

    /// 【业务意图】：构造默认注册表并按官方推荐秩序装配「夜幕声屿」「晨雾微光」「苔原森林」「水墨留白」四套完整主题工厂。
    /// 【边界条件】：支持传入自定义工厂集合便于扩展或单测注入。
    /// 【副作用】：初始化内存工厂索引。
    public init(factories: [HushDesignFactoryProtocol]? = nil) {
        let initial: [HushDesignFactoryProtocol] = factories ?? [
            NocturnalAtelierDesignFactory(),
            DawnMistDesignFactory(),
            TundralMossDesignFactory(),
            InkWashDesignFactory()
        ]
        for factory in initial {
            register(factory)
        }
    }

    /// 【业务意图】：注册或覆写指定 `HushDesignFactoryProtocol` 实现，做到新增主题无需修改调度逻辑。
    /// 【边界条件】：相同 `themeID` 会按首次注册顺序原地替换更新。
    /// 【副作用】：修改注册表字典。
    public func register(_ factory: HushDesignFactoryProtocol) {
        let id = factory.theme.id
        if factoriesByID[id] == nil {
            orderedIDs.append(id)
        }
        factoriesByID[id] = factory
    }

    /// 【业务意图】：返回当前已注册的全部主题工厂（保持确定顺序）。
    /// 【边界条件】：始终至少包含内置回退工厂。
    /// 【副作用】：纯只读。
    public func allFactories() -> [HushDesignFactoryProtocol] {
        orderedIDs.compactMap { factoriesByID[$0] }
    }

    /// 【业务意图】：获取全部注册主题令牌包集合。
    /// 【边界条件】：无副作用。
    /// 【副作用】：纯映射读取。
    public func allThemes() -> [HushTheme] {
        allFactories().map(\.theme)
    }

    /// 【业务意图】：根据主题 ID 查询具体工厂，遇到未知历史/废弃主题 ID 时优雅回退首套可用主题或「夜幕声屿」。
    /// 【边界条件】：永不崩溃或返回空值。
    /// 【副作用】：纯查表。
    public func factory(for id: String) -> HushDesignFactoryProtocol {
        if let matched = factoriesByID[id] {
            return matched
        }
        if let fallbackID = orderedIDs.first, let first = factoriesByID[fallbackID] {
            return first
        }
        return NocturnalAtelierDesignFactory()
    }
}
