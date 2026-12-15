import SwiftUI

/// 【职责说明】：单套多日疗愈计划详情页，展示总进度环、每日引导文案、声层配方标签、手动打卡开关及「一键启动今日疗愈」入口。
/// 【设计模式】：纯表现层详情视图（Program Curriculum Detail View）。
/// 【设计原则】：遵循单一职责原则(SRP)与迪米特法则(LoD)。
public struct HealingProgramDetailView: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.dismiss) private var dismiss

    private let program: HealingProgram
    private let viewModel: HealingProgramsViewModel
    private let onDismissAllAfterLaunch: () -> Void

    @State private var isResetConfirmPresented: Bool = false

    /// 【业务意图】：构建疗愈计划详情及单日日程操控页。
    /// 【边界条件】：点击启动每日课程时立即通知顶层收起抽屉进入计时播放。
    /// 【副作用】：纯声明式渲染，读写动作透传 `HealingProgramsViewModel`。
    public init(
        program: HealingProgram,
        viewModel: HealingProgramsViewModel,
        onDismissAllAfterLaunch: @escaping () -> Void
    ) {
        self.program = program
        self.viewModel = viewModel
        self.onDismissAllAfterLaunch = onDismissAllAfterLaunch
    }

    public var body: some View {
        let stats = viewModel.stats(for: program)
        let accent = Color(hex: program.accentHex)
        let enrolled = viewModel.isEnrolled(program)

        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: theme.spacing.lg) {
                headerBar(accent: accent)

                ProgramProgressRingCard(
                    progress: stats.completionRatio,
                    completedCount: stats.completedDaysCount,
                    totalCount: program.totalDays,
                    streakDays: stats.consecutiveCheckInDays,
                    accentColor: accent
                )

                Text(program.overviewCopy)
                    .font(theme.typography.body)
                    .foregroundStyle(theme.colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                primaryActionsRow(stats: stats, enrolled: enrolled, accent: accent)

                LazyVStack(spacing: theme.spacing.md) {
                    ForEach(program.days) { day in
                        dayCard(
                            day: day,
                            isRecommended: day.dayIndex == stats.nextRecommendedDayIndex && !stats.isFinished,
                            isCompleted: viewModel.isDayCompleted(programID: program.id, dayIndex: day.dayIndex),
                            accent: accent
                        )
                    }
                }
            }
            .padding(theme.spacing.lg)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .acousticCanvasBackground()
        .preferredColorScheme(theme.preferredColorScheme)
        .confirmationDialog("确定重置「\(program.title)」的打卡记录？", isPresented: $isResetConfirmPresented, titleVisibility: .visible) {
            Button("清空进度重修", role: .destructive) {
                Task { await viewModel.resetProgram(program) }
            }
            Button("取消", role: .cancel) {}
        }
    }

    private func headerBar(accent: Color) -> some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Image(systemName: program.category.symbolName)
                        .foregroundStyle(accent)
                    Text(program.category.displayName.uppercased())
                        .font(theme.typography.eyebrow)
                        .foregroundStyle(accent)
                }
                Text(program.title)
                    .font(theme.typography.displayTitle)
                    .foregroundStyle(theme.colors.textPrimary)
                Text(program.subtitle)
                    .font(theme.typography.caption)
                    .foregroundStyle(theme.colors.textSecondary)
            }
            Spacer()
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(theme.colors.textSecondary)
                    .frame(width: 44, height: 44)
                    .acousticRecessedWell()
            }
            .buttonStyle(.plain)
            .accessibilityLabel("关闭课程详情")
        }
    }

    private func primaryActionsRow(stats: HealingProgramStats, enrolled: Bool, accent: Color) -> some View {
        let nextDay = program.days.first(where: { $0.dayIndex == stats.nextRecommendedDayIndex }) ?? program.days.first

        return HStack(spacing: theme.spacing.sm) {
            if let nextDay {
                Button {
                    Task {
                        await viewModel.launchDay(program: program, day: nextDay)
                        onDismissAllAfterLaunch()
                    }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "play.fill")
                        Text(enrolled ? "启动第 \(nextDay.dayIndex) 天" : "加入并开启第 1 天")
                    }
                    .font(theme.typography.sectionTitle)
                    .foregroundStyle(theme.colors.onAccentText)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 48)
                    .background {
                        RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                            .fill(accent)
                    }
                }
                .buttonStyle(.plain)
            }

            if enrolled {
                Button {
                    isResetConfirmPresented = true
                } label: {
                    Text("重置")
                        .font(theme.typography.caption.weight(.semibold))
                        .foregroundStyle(theme.colors.textSecondary)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 48)
                        .acousticRecessedWell()
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func dayCard(
        day: HealingProgramDay,
        isRecommended: Bool,
        isCompleted: Bool,
        accent: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: theme.spacing.sm) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(day.title)
                            .font(theme.typography.sectionTitle)
                            .foregroundStyle(theme.colors.textPrimary)
                        if isRecommended {
                            AcousticBadge(text: "今日推荐", tone: .amber, showsIndicatorDot: true)
                        }
                    }
                    Text("\(day.subtitle) · \(day.suggestedDurationMinutes) 分钟 · \(day.isSleepSession ? "睡眠淡出" : "专注计时")")
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textMuted)
                }

                Spacer()

                Button {
                    Task { await viewModel.toggleDayCompletion(program: program, day: day) }
                } label: {
                    Image(systemName: isCompleted ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 24, weight: .medium))
                        .foregroundStyle(isCompleted ? accent : theme.colors.textMuted)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isCompleted ? "取消第 \(day.dayIndex) 天打卡" : "标记第 \(day.dayIndex) 天已完成")
            }

            Text(day.guidanceCopy)
                .font(theme.typography.caption)
                .foregroundStyle(theme.colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(day.layerSpecs, id: \.kind) { spec in
                        HStack(spacing: 4) {
                            Image(systemName: spec.kind.semanticSymbolName)
                                .font(.system(size: 10))
                                .foregroundStyle(accent)
                            Text("\(spec.kind.displayName) \(Int((spec.volume * 100).rounded()))%")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(theme.colors.textPrimary)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .acousticRecessedWell()
                    }
                }
            }

            Button {
                Task {
                    await viewModel.launchDay(program: program, day: day)
                    onDismissAllAfterLaunch()
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: day.isSleepSession ? "moon.stars.fill" : "play.circle.fill")
                    Text("一键配置声景并开始 \(day.suggestedDurationMinutes) 分钟")
                }
                .font(theme.typography.caption.weight(.semibold))
                .foregroundStyle(accent)
                .frame(maxWidth: .infinity)
                .frame(minHeight: 40)
                .background {
                    RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                        .fill(accent.opacity(0.12))
                        .overlay {
                            RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                                .strokeBorder(accent.opacity(0.35), lineWidth: 1)
                        }
                }
            }
            .buttonStyle(.plain)
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: isRecommended)
    }
}
