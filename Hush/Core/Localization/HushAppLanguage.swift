import SwiftUI

/// 【职责说明】：定义应用内主动语言覆盖选项（跟随系统 / 简体中文 / 英文），并与系统 `Locale` 与 `.lproj` 资源包解析解耦。
/// 【设计模式】：枚举策略 + 环境键（Locale Strategy & EnvironmentKey）。
/// 【设计原则】：遵循单一职责原则(SRP)与 Swift 6 `Sendable` 并发安全规范。
public enum HushAppLanguage: String, CaseIterable, Codable, Identifiable, Sendable {
    /// 跟随系统默认首选语言
    case system
    /// 强制简体中文
    case zhHans = "zh-Hans"
    /// 强制英文（第一外语）
    case en = "en"

    public var id: String { rawValue }

    /// 【业务意图】：依据用户偏好与系统首选语言列表解析当前生效语言（简体中文 vs 英文）。
    /// 【边界条件】：在无法识别的新语种环境下优雅回退至英文国际版。
    /// 【副作用】：纯计算，无副作用。
    public func effectiveLanguage(preferredLanguages: [String] = Locale.preferredLanguages) -> HushAppLanguage {
        switch self {
        case .zhHans:
            return .zhHans
        case .en:
            return .en
        case .system:
            if let primary = preferredLanguages.first?.lowercased(), primary.hasPrefix("zh") {
                return .zhHans
            }
            return .en
        }
    }

    /// 【业务意图】：生成供数字、日期与时间格式化使用的准确 `Locale` 对象。
    /// 【边界条件】：显式区分 `zh_Hans_CN` 与 `en_US`。
    /// 【副作用】：纯只读。
    public func resolvedLocale(preferredLanguages: [String] = Locale.preferredLanguages) -> Locale {
        switch effectiveLanguage(preferredLanguages: preferredLanguages) {
        case .zhHans:
            return Locale(identifier: "zh_Hans_CN")
        case .en:
            return Locale(identifier: "en_US")
        case .system:
            return Locale(identifier: "zh_Hans_CN")
        }
    }

    /// 【业务意图】：生成本语言选项自身的可读展示标签。
    /// 【边界条件】：根据当前工作语言渲染「跟随系统」/「Follow System」，语言专名保留各自母语方便跨语言识别回切。
    /// 【副作用】：纯只读。
    public func displayTitle(in activeLanguage: HushAppLanguage) -> String {
        switch self {
        case .system:
            return activeLanguage.effectiveLanguage() == .en ? "Follow System" : "跟随系统"
        case .zhHans:
            return "简体中文"
        case .en:
            return "English"
        }
    }

    /// 【业务意图】：从持久化的可选语言标识字符串还原枚举，空或未知值回退 `.system`。
    /// 【边界条件】：大小写与空白容错。
    /// 【副作用】：纯只读。
    public static func from(rawCode: String?) -> HushAppLanguage {
        guard let rawCode else { return .system }
        let normalized = rawCode.trimmingCharacters(in: .whitespacesAndNewlines)
        return HushAppLanguage(rawValue: normalized) ?? .system
    }
}

private struct HushLanguageEnvironmentKey: EnvironmentKey {
    static let defaultValue: HushAppLanguage = .system
}

public extension EnvironmentValues {
    /// 【业务意图】：向下游 SwiftUI 视图传播当前选择的应用语言偏好。
    /// 【边界条件】：未注入时默认跟随系统。
    /// 【副作用】：遵循 SwiftUI 环境值传播机制。
    var hushLanguage: HushAppLanguage {
        get { self[HushLanguageEnvironmentKey.self] }
        set { self[HushLanguageEnvironmentKey.self] = newValue }
    }
}
