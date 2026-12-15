import SwiftUI

/// 【职责说明】：定义仪器铭牌徽章的语义色调样式，避免随处拼装颜色组合。
/// 【设计模式】：风格枚举（Style Variant Enum）。
/// 【设计原则】：遵循单一职责原则(SRP)与开闭原则(OCP)。
public enum AcousticBadgeTone: Sendable {
    /// 暖琥珀活跃或主状态指示
    case amber
    /// 雾青引擎或技术遥测指示
    case mist
    /// 中性低调参考标识
    case neutral
}

/// 【职责说明】：自定义声学仪器状态铭牌徽章组件，包含微光指示圆点与等宽铭文，杜绝系统默认 Capsule/Tag 粗糙感。
/// 【设计模式】：原子设计组件（Atomic Design Component）。
/// 【设计原则】：遵循单一职责原则(SRP)与迪米特法则(LoD)，仅接收展示所需纯文本与语义色调。
public struct AcousticBadge: View {
    @Environment(\.hushTheme) private var theme

    private let text: String
    private let tone: AcousticBadgeTone
    private let showsIndicatorDot: Bool

    /// 【业务意图】：创建声学仪器铭牌徽章。
    /// 【边界条件】：`text` 建议使用简短状态词或遥测摘要；`showsIndicatorDot` 控制是否显示发光圆点。
    /// 【副作用】：纯视图描述，无副作用。
    public init(
        text: String,
        tone: AcousticBadgeTone = .amber,
        showsIndicatorDot: Bool = true
    ) {
        self.text = text
        self.tone = tone
        self.showsIndicatorDot = showsIndicatorDot
    }

    public var body: some View {
        let accentColor = resolvedColor
        HStack(spacing: theme.spacing.xs) {
            if showsIndicatorDot {
                Circle()
                    .fill(accentColor)
                    .frame(width: 6, height: 6)
                    .shadow(color: accentColor.opacity(0.65), radius: 4)
            }
            Text(text)
                .font(theme.typography.eyebrow)
                .foregroundStyle(accentColor)
                .lineLimit(1)
        }
        .padding(.horizontal, theme.spacing.sm)
        .padding(.vertical, 6)
        .background {
            Capsule(style: .continuous)
                .fill(accentColor.opacity(0.10))
                .overlay {
                    Capsule(style: .continuous)
                        .strokeBorder(accentColor.opacity(0.28), lineWidth: theme.spacing.hairlineWidth)
                }
        }
    }

    /// 【业务意图】：从当前主题颜色令牌解析铭牌色调。
    /// 【边界条件】：覆盖全部 `AcousticBadgeTone` 分支。
    /// 【副作用】：无副作用。
    private var resolvedColor: Color {
        switch tone {
        case .amber:
            return theme.colors.accentAmber
        case .mist:
            return theme.colors.accentMist
        case .neutral:
            return theme.colors.textSecondary
        }
    }
}
