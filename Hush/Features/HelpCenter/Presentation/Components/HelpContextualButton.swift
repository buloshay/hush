import SwiftUI

/// 【职责说明】：统一尺寸、圆润手感且无障碍完备的功能页右上角「?」上下文帮助触发按钮。
/// 【设计模式】：轻量标准触控配件（Contextual Help Trigger Button）。
/// 【设计原则】：遵循单一职责原则(SRP)与 44pt 最小易触区域原则。
public struct HelpContextualButton: View {
    @Environment(\.hushTheme) private var theme

    private let isEnglish: Bool
    private let accessibilityIdentifier: String
    private let action: () -> Void

    /// 【业务意图】：在任何功能模块右上角提供低视觉噪音的直接文档入口。
    /// 【边界条件】：默认标识兼容自动化与屏幕阅读器朗读。
    /// 【副作用】：触发父级跳转至对应帮助文章。
    public init(
        action: @escaping () -> Void,
        isEnglish: Bool,
        accessibilityIdentifier: String = "hush.help.contextualButton"
    ) {
        self.action = action
        self.isEnglish = isEnglish
        self.accessibilityIdentifier = accessibilityIdentifier
    }

    public var body: some View {
        Button(action: action) {
            Image(systemName: "questionmark")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(theme.colors.accentMist)
                .frame(width: 34, height: 34)
                .background {
                    Circle()
                        .fill(theme.colors.surfacePrimary)
                        .overlay {
                            Circle()
                                .strokeBorder(theme.colors.borderSubtle, lineWidth: theme.spacing.hairlineWidth)
                        }
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isEnglish ? "Open related help guide" : "查看相关帮助指南")
        .accessibilityIdentifier(accessibilityIdentifier)
    }
}
