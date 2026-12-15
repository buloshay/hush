import SwiftUI

/// 【职责说明】：Apple Watch 端自建大触控目标按钮样式（保障 >= 44pt 命中面积、鲜明暗室轮廓与按压微缩动效）。
/// 【设计模式】：SwiftUI 交互按钮样式策略（Custom ButtonStyle）。
/// 【设计原则】：遵循单一职责原则(SRP)与手腕戴手套/运动防误触人体工学规范。
public struct WatchAcousticPillButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let fillColor: Color
    private let borderColor: Color
    private let foregroundColor: Color

    /// 【业务意图】：构造手表高辨识胶囊主动作按钮样式。
    /// 【边界条件】：默认保障最小高度 44pt。
    /// 【副作用】：纯样式渲染。
    public init(fillColor: Color, borderColor: Color, foregroundColor: Color) {
        self.fillColor = fillColor
        self.borderColor = borderColor
        self.foregroundColor = foregroundColor
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.footnote, design: .rounded).weight(.semibold))
            .foregroundStyle(foregroundColor)
            .frame(maxWidth: .infinity, minHeight: 44)
            .padding(.horizontal, 10)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(fillColor.opacity(configuration.isPressed ? 0.78 : 1.0))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(borderColor, lineWidth: 1.0)
            )
            .scaleEffect(reduceMotion ? 1.0 : (configuration.isPressed ? 0.96 : 1.0))
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

/// 【职责说明】：腕上声波呼吸微光粒子指示器，发声或同步时提供优雅律动，并在低亮度/Reduce Motion 下静默简化。
/// 【设计模式】：纯渲染状态指示组件（Declarative Meter View）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct WatchSoundOrbMeter: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced

    private let isActive: Bool
    private let theme: any WatchThemeProtocol

    /// 【业务意图】：构造精巧表端声波柱状指示器。
    /// 【边界条件】：不发声或处于 AOD 低亮度模式时收敛为平稳低功耗线条。
    /// 【副作用】：纯渲染。
    public init(isActive: Bool, theme: any WatchThemeProtocol) {
        self.isActive = isActive
        self.theme = theme
    }

    public var body: some View {
        if isActive && !reduceMotion && !isLuminanceReduced {
            TimelineView(.periodic(from: .now, by: 0.18)) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                barsRow(phase: t)
            }
        } else {
            barsRow(phase: nil)
        }
    }

    private func barsRow(phase: TimeInterval?) -> some View {
        HStack(spacing: 2.5) {
            ForEach(0..<4, id: \.self) { index in
                let heightRatio: CGFloat = {
                    guard isActive, let phase else { return isActive ? 0.65 : 0.25 }
                    let wave = sin(phase * 3.6 + Double(index) * 1.15)
                    return CGFloat(0.40 + 0.55 * abs(wave))
                }()
                Capsule(style: .continuous)
                    .fill(isActive ? theme.accent : theme.textMuted.opacity(0.45))
                    .frame(width: 3, height: max(4, 16 * heightRatio))
            }
        }
        .frame(height: 16, alignment: .center)
        .accessibilityHidden(true)
    }
}

/// 【职责说明】：提供腕上设备连接状态的胶囊徽标（已连接 / 腕上独立 / 待补发条数）。
/// 【设计模式】：纯展示徽标视图（Status Badge Component）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct WatchConnectionStatusBadge: View {
    private let phase: WatchConnectionPhase
    private let queuedCount: Int
    private let language: WatchAppLanguage
    private let theme: any WatchThemeProtocol

    /// 【业务意图】：构造简洁清晰的腕上通信状态徽标。
    /// 【边界条件】：断连待补发时直观显示排队数量提示用户无需担心数据丢失。
    /// 【副作用】：纯只读展示。
    public init(
        phase: WatchConnectionPhase,
        queuedCount: Int,
        language: WatchAppLanguage,
        theme: any WatchThemeProtocol
    ) {
        self.phase = phase
        self.queuedCount = queuedCount
        self.language = language
        self.theme = theme
    }

    public var body: some View {
        let isLinked = (phase == .connected)
        let labelText: String = {
            if isLinked {
                return WatchL10n.text(.connConnected, language: language)
            } else if queuedCount > 0 {
                return WatchL10n.formatted(.connQueuedCount, language: language, queuedCount)
            } else {
                return WatchL10n.text(.connOffline, language: language)
            }
        }()

        HStack(spacing: 5) {
            Circle()
                .fill(isLinked ? theme.success : theme.accent)
                .frame(width: 6, height: 6)
            Text(labelText)
                .font(.system(.caption2, design: .rounded).weight(.medium))
                .foregroundStyle(theme.textSecondary)
                .lineLimit(1)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            Capsule(style: .continuous)
                .fill(theme.surface)
                .overlay(Capsule(style: .continuous).strokeBorder(theme.borderSubtle, lineWidth: 0.8))
        )
    }
}
