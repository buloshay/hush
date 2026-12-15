import SwiftUI

/// 【职责说明】：专注顺利完成后的仪式感视觉庆祝卡片，配备暖琥珀扩展谐振光环动效、完成度摘要与后续引导操作。
/// 【设计模式】：纯渲染结果庆祝卡片（Completion Celebration View）。
/// 【设计原则】：遵循单一职责原则(SRP)与去同质化设计要求。
public struct FocusCompletionOverlayCard: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let summary: FocusCompletionSummary
    private let onStartAnother: () -> Void
    private let onDismiss: () -> Void
    private let onShareSummary: (() -> Void)?

    /// 【业务意图】：构建专注完成后的庆祝反馈卡片。
    /// 【边界条件】：展示本次实际专注时长、关联声景名称与完成度百分比。
    /// 【副作用】：包含柔和的连续波纹庆祝动效。
    public init(
        summary: FocusCompletionSummary,
        onStartAnother: @escaping () -> Void,
        onDismiss: @escaping () -> Void,
        onShareSummary: (() -> Void)? = nil
    ) {
        self.summary = summary
        self.onStartAnother = onStartAnother
        self.onDismiss = onDismiss
        self.onShareSummary = onShareSummary
    }

    public var body: some View {
        VStack(spacing: theme.spacing.lg) {
            celebrationHalo

            VStack(spacing: 6) {
                Text("SESSION CRYSTALLIZED")
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.accentAmber)
                    .tracking(1.6)
                Text("专注完成")
                    .font(theme.typography.displayTitle)
                    .foregroundStyle(theme.colors.textPrimary)
                Text("伴随「\(summary.soundscapeName)」完成了一次沉浸专注")
                    .font(theme.typography.body)
                    .foregroundStyle(theme.colors.textSecondary)
                    .multilineTextAlignment(.center)
            }

            HStack(spacing: theme.spacing.sm) {
                metricWell(title: "有效时长", value: summary.formattedDurationText)
                metricWell(title: "目标达成", value: "\(summary.completionPercentage)%")
            }

            HStack(spacing: theme.spacing.sm) {
                Button(action: onDismiss) {
                    Text("返回待机")
                        .font(theme.typography.sectionTitle)
                        .foregroundStyle(theme.colors.textSecondary)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 48)
                        .acousticRecessedWell()
                }
                .buttonStyle(.plain)
                .accessibilityLabel("返回待机状态")
                .accessibilityIdentifier(HushAccessibilityID.Focus.completionDismissButton)

                Button(action: onStartAnother) {
                    Text("再来一轮")
                        .font(theme.typography.sectionTitle)
                        .foregroundStyle(theme.colors.onAccentText)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 48)
                        .background {
                            RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                                .fill(theme.colors.accentAmber)
                                .shadow(color: theme.colors.accentAmber.opacity(0.35), radius: 10)
                        }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("再来一轮专注")
            }

            if let onShareSummary {
                Button(action: onShareSummary) {
                    HStack(spacing: 6) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 13, weight: .semibold))
                        Text("生成专注成果海报")
                            .font(theme.typography.caption.weight(.semibold))
                    }
                    .foregroundStyle(theme.colors.accentMist)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 42)
                    .acousticRecessedWell()
                }
                .buttonStyle(.plain)
                .accessibilityLabel("生成专注成果分享海报")
            }
        }
        .padding(theme.spacing.lg)
        .acousticPanel(isHighlighted: true)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(HushAccessibilityID.Focus.completionCelebrationView)
    }

    /// 【业务意图】：程序化绘制完成态向外荡开的暖琥珀共振祝福光环。
    /// 【边界条件】：24fps 低功耗渲染。
    /// 【副作用】：纯 Canvas 视觉动效。
    private var celebrationHalo: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: reduceMotion)) { timeline in
            let t = reduceMotion ? 0.0 : timeline.date.timeIntervalSinceReferenceDate
            let amber = theme.colors.accentAmber
            let primary = theme.colors.textPrimary

            ZStack {
                Canvas { context, size in
                    let center = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
                    for ring in 0..<3 {
                        let phase = (t * 0.45 + Double(ring) * 0.33).truncatingRemainder(dividingBy: 1.0)
                        let radius = 22.0 + phase * 38.0
                        let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
                        context.stroke(
                            Path(ellipseIn: rect),
                            with: .color(amber.opacity((1.0 - phase) * 0.55)),
                            lineWidth: 1.6
                        )
                    }
                    let coreRect = CGRect(x: center.x - 24, y: center.y - 24, width: 48, height: 48)
                    context.fill(Path(ellipseIn: coreRect), with: .color(amber.opacity(0.20)))
                    context.stroke(Path(ellipseIn: coreRect), with: .color(amber.opacity(0.75)), lineWidth: 1.5)
                }

                Image(systemName: "sparkles")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(primary)
            }
            .frame(height: 120)
        }
        .accessibilityHidden(true)
    }

    /// 【业务意图】：构建凹槽式完成指标读数块。
    /// 【边界条件】：居中对齐展示。
    /// 【副作用】：纯视图拼装。
    private func metricWell(title: String, value: String) -> some View {
        VStack(spacing: 4) {
            Text(title)
                .font(theme.typography.caption)
                .foregroundStyle(theme.colors.textMuted)
            Text(value)
                .font(theme.typography.telemetryMono)
                .foregroundStyle(theme.colors.accentAmber)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .acousticRecessedWell()
    }
}
