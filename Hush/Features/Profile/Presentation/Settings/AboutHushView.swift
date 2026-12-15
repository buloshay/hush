import SwiftUI

/// 【职责说明】：「关于 Hush · 声屿」应用内静态展示页，呈现版本号、纯程序化声学设计理念及开源致谢位。
/// 【设计模式】：纯渲染子页面视图（Pure Informational View）。
/// 【设计原则】：遵循单一职责原则(SRP)与去系统默认 Form 外观原则。
public struct AboutHushView: View {
    @Environment(\.hushTheme) private var theme

    private let onBack: () -> Void

    /// 【业务意图】：构建关于页面并支持返回设置主视图。
    /// 【边界条件】：版本号直接从 `Bundle.main` 读取，缺失时安全回退 `"1.0.0 (1)"`。
    /// 【副作用】：纯声明式渲染。
    public init(onBack: @escaping () -> Void) {
        self.onBack = onBack
    }

    public var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: theme.spacing.lg) {
                headerBar

                // 品牌铭牌卡片
                VStack(alignment: .leading, spacing: theme.spacing.md) {
                    HStack(spacing: theme.spacing.sm) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(theme.colors.accentAmber.opacity(0.16))
                                .frame(width: 54, height: 54)
                                .overlay {
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .strokeBorder(theme.colors.accentAmber.opacity(0.45), lineWidth: 1)
                                }
                            Image(systemName: "waveform.path.ecg")
                                .font(.system(size: 22, weight: .semibold))
                                .foregroundStyle(theme.colors.accentAmber)
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text("Hush · 声屿")
                                .font(theme.typography.displayTitle)
                                .foregroundStyle(theme.colors.textPrimary)
                            Text("版本 \(versionDisplayText)")
                                .font(theme.typography.telemetryMono)
                                .foregroundStyle(theme.colors.textSecondary)
                        }
                    }

                    Text("一座只属于你自己的深夜声学工作室。没有喧嚣的信息流、没有打扰注意力的账号弹窗，只有由纯数学与物理声学算法实时编织的自然声景。")
                        .font(theme.typography.body)
                        .foregroundStyle(theme.colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(theme.spacing.md)
                .acousticPanel(isHighlighted: true)

                // 核心声学理念
                VStack(alignment: .leading, spacing: theme.spacing.sm) {
                    Text("设计哲学")
                        .font(theme.typography.sectionTitle)
                        .foregroundStyle(theme.colors.textPrimary)

                    philosophyRow(
                        title: "零音频素材，100% 实时合成",
                        detail: "全部 9 种环境声源与完成钵铃均基于 Apple AVAudioEngine 实时 DSP 生成，没有机械的音频循环接缝。"
                    )
                    philosophyRow(
                        title: "夜幕声屿，克制不打扰",
                        detail: "低对比玄武岩暗底配合暖琥珀真空管光效，在深夜工作与床头入眠时减少视觉眩光。"
                    )
                    philosophyRow(
                        title: "专注记录完全本地保存",
                        detail: "由 SwiftData 驱动全部声景与计时档案，数据只属于你的设备。"
                    )
                }
                .padding(theme.spacing.md)
                .acousticPanel(isHighlighted: false)

                // 开源与技术致谢位
                VStack(alignment: .leading, spacing: theme.spacing.sm) {
                    Text("技术架构与致谢")
                        .font(theme.typography.sectionTitle)
                        .foregroundStyle(theme.colors.textPrimary)

                    Text("• 零第三方运行时依赖：全栈构建于 Swift 6、SwiftUI、SwiftData、AVFoundation 与 CoreHaptics。\n• 声学算法参考：Paul Kellet 粉红噪声滤波模型、Minnaert 气泡谐振物理近似、RBJ 双二阶滤波方程及模态管钟谐振理论。\n• 开源许可声明预留位：当前版本未引入外部开源代码库；后续如接入开源组件将在此同步完整 License 文本。")
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textSecondary)
                        .lineSpacing(5)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(theme.spacing.md)
                .acousticPanel(isHighlighted: false)
            }
            .padding(theme.spacing.lg)
        }
        .acousticCanvasBackground()
    }

    /// 【业务意图】：读取应用版本与 Build 号。
    /// 【边界条件】：从 `Info.plist` 安全读取并兜底默认值。
    /// 【副作用】：纯只读。
    private var versionDisplayText: String {
        let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }

    /// 【业务意图】：构建自定义顶部返回条。
    /// 【边界条件】：最小 44pt 触控区域。
    /// 【副作用】：点击回调 `onBack`。
    private var headerBar: some View {
        HStack {
            Button(action: onBack) {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 13, weight: .semibold))
                    Text("返回设置")
                        .font(theme.typography.caption)
                        .fontWeight(.semibold)
                }
                .foregroundStyle(theme.colors.textPrimary)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .acousticRecessedWell()
            }
            .buttonStyle(.plain)
            Spacer()
            Text("ABOUT HUSH")
                .font(theme.typography.eyebrow)
                .foregroundStyle(theme.colors.accentMist)
        }
    }

    /// 【业务意图】：渲染单条产品理念说明块。
    /// 【边界条件】：支持多行自适应。
    /// 【副作用】：纯视图拼装。
    private func philosophyRow(title: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(theme.typography.body)
                .fontWeight(.medium)
                .foregroundStyle(theme.colors.textPrimary)
            Text(detail)
                .font(theme.typography.caption)
                .foregroundStyle(theme.colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(theme.spacing.sm)
        .acousticRecessedWell()
    }
}
