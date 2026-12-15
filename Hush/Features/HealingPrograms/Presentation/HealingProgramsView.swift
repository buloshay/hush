import SwiftUI

/// 【职责说明】：声景疗愈计划总览工作台视图，展示多套 5~9 天结构化进阶计划、当前进度条、连续打卡与下钻详情页入口。
/// 【设计模式】：纯表现层主目录容器（Pure Presentational Catalog Sheet）。
/// 【设计原则】：遵循单一职责原则(SRP)与迪米特法则(LoD)。
public struct HealingProgramsView: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.dismiss) private var dismiss

    private let viewModel: HealingProgramsViewModel

    /// 【业务意图】：构建疗愈计划目录模态页。
    /// 【边界条件】：内部详情导航采用 `@Bindable` 弹窗或内联切换；启动每日疗愈任务自动关闭弹窗返回计时舱。
    /// 【副作用】：初次呈现时异步加载 SwiftData 进度记录。
    public init(viewModel: HealingProgramsViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        @Bindable var bindableVM = viewModel

        ZStack(alignment: .top) {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: theme.spacing.lg) {
                    headerBar
                    categoryFilterBar

                    LazyVStack(spacing: theme.spacing.md) {
                        ForEach(viewModel.filteredPrograms) { program in
                            programCard(program)
                        }
                    }
                }
                .padding(theme.spacing.lg)
            }

            if let toast = viewModel.toastMessage {
                AcousticBadge(text: toast, tone: .amber, showsIndicatorDot: true)
                    .padding(.top, theme.spacing.xs)
                    .shadow(color: Color.black.opacity(0.45), radius: 12, y: 6)
                    .allowsHitTesting(false)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .acousticCanvasBackground()
        .preferredColorScheme(theme.preferredColorScheme)
        .task {
            await viewModel.loadRecords()
        }
        .sheet(item: $bindableVM.selectedProgram) { program in
            HealingProgramDetailView(
                program: program,
                viewModel: viewModel,
                onDismissAllAfterLaunch: {
                    viewModel.selectedProgram = nil
                    dismiss()
                }
            )
            .environment(\.hushTheme, theme)
            .preferredColorScheme(theme.preferredColorScheme)
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
    }

    private var headerBar: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 3) {
                Text("CURATED · PROGRAMS")
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.accentMist)
                    .tracking(1.6)
                Text("声景疗愈计划")
                    .font(theme.typography.displayTitle)
                    .foregroundStyle(theme.colors.textPrimary)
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
            .accessibilityLabel("关闭疗愈计划")
        }
    }

    private var categoryFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: theme.spacing.xs) {
                filterPill(title: "全部", isSelected: viewModel.selectedCategory == nil) {
                    viewModel.selectCategory(nil)
                }
                ForEach(HealingProgramCategory.allCases) { category in
                    filterPill(title: category.displayName, isSelected: viewModel.selectedCategory == category) {
                        viewModel.selectCategory(category)
                    }
                }
            }
        }
    }

    private func filterPill(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(theme.typography.caption)
                .fontWeight(isSelected ? .semibold : .regular)
                .foregroundStyle(isSelected ? theme.colors.onAccentText : theme.colors.textSecondary)
                .padding(.horizontal, 14)
                .frame(minHeight: 36)
                .background {
                    Capsule(style: .continuous)
                        .fill(isSelected ? theme.colors.accentAmber : theme.colors.surfacePrimary)
                        .overlay {
                            if !isSelected {
                                Capsule(style: .continuous)
                                    .strokeBorder(theme.colors.borderSubtle, lineWidth: 1)
                            }
                        }
                }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    private func programCard(_ program: HealingProgram) -> some View {
        let stats = viewModel.stats(for: program)
        let accent = Color(hex: program.accentHex)
        let enrolled = viewModel.isEnrolled(program)

        return Button {
            viewModel.selectedProgram = program
        } label: {
            VStack(alignment: .leading, spacing: theme.spacing.md) {
                HStack(alignment: .top) {
                    HStack(spacing: 8) {
                        Image(systemName: program.category.symbolName)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(accent)
                            .frame(width: 34, height: 34)
                            .background(Circle().fill(accent.opacity(0.16)))

                        VStack(alignment: .leading, spacing: 2) {
                            Text(program.title)
                                .font(theme.typography.sectionTitle)
                                .foregroundStyle(theme.colors.textPrimary)
                            Text(program.subtitle)
                                .font(theme.typography.caption)
                                .foregroundStyle(theme.colors.textSecondary)
                                .lineLimit(1)
                        }
                    }

                    Spacer()

                    AcousticBadge(
                        text: enrolled ? "\(stats.completedDaysCount)/\(program.totalDays) 天" : "\(program.totalDays) 日课程",
                        tone: enrolled ? .amber : .neutral,
                        showsIndicatorDot: enrolled && !stats.isFinished
                    )
                }

                Text(program.overviewCopy)
                    .font(theme.typography.caption)
                    .foregroundStyle(theme.colors.textMuted)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                // 进度条可视化
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule(style: .continuous)
                            .fill(theme.colors.surfaceRecessed)
                            .frame(height: 6)
                        Capsule(style: .continuous)
                            .fill(accent)
                            .frame(width: max(enrolled ? 8 : 0, proxy.size.width * stats.completionRatio), height: 6)
                    }
                }
                .frame(height: 6)

                HStack {
                    if enrolled {
                        Text(stats.isFinished ? "已完成全部课程" : "下一课 · 第 \(stats.nextRecommendedDayIndex) 天")
                            .font(theme.typography.caption)
                            .foregroundStyle(accent)
                    } else {
                        Text("点击查看全部日程并加入")
                            .font(theme.typography.caption)
                            .foregroundStyle(theme.colors.textSecondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(theme.colors.textMuted)
                }
            }
            .padding(theme.spacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .acousticPanel(isHighlighted: enrolled && !stats.isFinished)
        }
        .buttonStyle(.plain)
    }
}
