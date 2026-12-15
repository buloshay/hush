import SwiftUI

/// 【职责说明】：首次启动产品介绍轮播全屏引导视图，延续「夜幕声屿」视觉语言并完整适配滑动翻页、跳过、动态字体与减弱动态效果。
/// 【设计模式】：纯表现层引导视图（Pure Presentational Onboarding View）。
/// 【设计原则】：遵循单一职责原则(SRP)与迪米特法则(LoD)，全部引导状态流转与完成标记持久化收口于 `OnboardingViewModel`。
public struct OnboardingView: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.hushLanguage) private var language
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let viewModel: OnboardingViewModel

    /// 【业务意图】：构建首次启动产品介绍轮播页面。
    /// 【边界条件】：强制深色方案与支持系统 Dynamic Type 纵向上下滚动，确保大字号下不发生文本截断。
    /// 【副作用】：纯声明式渲染，交互委托给 `OnboardingViewModel`。
    public init(viewModel: OnboardingViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        @Bindable var bindableVM = viewModel

        VStack(spacing: 0) {
            topNavigationBar

            TabView(selection: Binding(
                get: { bindableVM.currentIndex },
                set: { newValue in
                    viewModel.selectPage(newValue)
                }
            )) {
                ForEach(Array(viewModel.pages.enumerated()), id: \.element.id) { index, page in
                    onboardingPageCard(for: page)
                        .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))

            bottomActionDock
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .acousticCanvasBackground()
        .preferredColorScheme(theme.preferredColorScheme)
    }

    /// 【业务意图】：渲染顶部品牌标识与右上角可跳过按钮（保障 >= 44pt 触控热区）。
    /// 【边界条件】：无限制。
    /// 【副作用】：点击跳过触发 `viewModel.skip()`。
    private var topNavigationBar: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text(theme.themeID.englishSubtitle)
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.accentMist)
                    .tracking(1.6)
                Text(HushL10n.text(.appName, language: language))
                    .font(theme.typography.sectionTitle)
                    .foregroundStyle(theme.colors.textPrimary)
            }

            Spacer()

            Button {
                viewModel.skip()
            } label: {
                Text(HushL10n.text(.onboardingSkip, language: language))
                    .font(theme.typography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(theme.colors.textSecondary)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("跳过新手引导")
            .accessibilityHint("立即进入声景工作室，后续随时可开始专注或混音")
            .accessibilityIdentifier(HushAccessibilityID.Onboarding.skipButton)
        }
        .padding(.horizontal, theme.spacing.lg)
        .padding(.top, theme.spacing.sm)
    }

    /// 【业务意图】：渲染单页轮播内容（程序化动效插画、眉标、大标题、价值描述及亮点胶囊）。
    /// 【边界条件】：包裹在 `ScrollView` 内，保证超大地字体（Dynamic Type）在窄屏上完整可滚不裁剪。
    /// 【副作用】：纯声明式渲染。
    private func onboardingPageCard(for page: OnboardingPage) -> some View {
        let accentColor = page.accent == .amber ? theme.colors.accentAmber : theme.colors.accentMist

        return ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: theme.spacing.lg) {
                OnboardingIllustrationCanvas(
                    kind: page.illustration,
                    accent: page.accent
                )
                .padding(.top, theme.spacing.sm)

                VStack(alignment: .leading, spacing: theme.spacing.sm) {
                    Text(page.eyebrow)
                        .font(theme.typography.eyebrow)
                        .foregroundStyle(accentColor)
                        .tracking(1.6)

                    Text(localizedTitle(for: page))
                        .font(theme.typography.displayTitle)
                        .foregroundStyle(theme.colors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(localizedSubtitle(for: page))
                        .font(theme.typography.body)
                        .foregroundStyle(theme.colors.textSecondary)
                        .lineSpacing(4)
                        .fixedSize(horizontal: false, vertical: true)
                }

                VStack(alignment: .leading, spacing: theme.spacing.xs) {
                    ForEach(page.highlights, id: \.self) { highlight in
                        HStack(spacing: theme.spacing.xs) {
                            Circle()
                                .fill(accentColor)
                                .frame(width: 6, height: 6)
                            Text(highlight)
                                .font(theme.typography.caption)
                                .foregroundStyle(theme.colors.textPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .acousticRecessedWell()
                    }
                }
            }
            .padding(.horizontal, theme.spacing.lg)
            .padding(.vertical, theme.spacing.md)
        }
    }

    /// 【业务意图】：渲染底部自定义胶囊页码指示器与主推进行动按钮。
    /// 【边界条件】：末页切换为「进入声景工作室」高亮暖琥珀按钮，尊重 `reduceMotion`。
    /// 【副作用】：触发翻页或结束引导。
    private var bottomActionDock: some View {
        VStack(spacing: theme.spacing.md) {
            // 自定义胶囊页码指示条
            HStack(spacing: 8) {
                ForEach(0..<viewModel.pages.count, id: \.self) { index in
                    let isCurrent = index == viewModel.currentIndex
                    Capsule(style: .continuous)
                        .fill(isCurrent ? theme.colors.accentAmber : theme.colors.textMuted.opacity(0.45))
                        .frame(width: isCurrent ? 26 : 8, height: 7)
                        .animation(
                            reduceMotion ? nil : .spring(response: 0.30, dampingFraction: 0.78),
                            value: viewModel.currentIndex
                        )
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("引导进度：第 \(viewModel.currentIndex + 1) 页，共 \(viewModel.pages.count) 页")

            Button {
                if reduceMotion {
                    viewModel.advanceOrFinish()
                } else {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.80)) {
                        viewModel.advanceOrFinish()
                    }
                }
            } label: {
                HStack(spacing: 8) {
                    Text(
                        viewModel.isLastPage
                        ? HushL10n.text(.onboardingEnter, language: language)
                        : HushL10n.text(.onboardingNext, language: language)
                    )
                    .font(theme.typography.sectionTitle)
                    Image(systemName: viewModel.isLastPage ? "waveform" : "arrow.right")
                        .font(.system(size: 14, weight: .semibold))
                }
                .foregroundStyle(theme.colors.onAccentText)
                .frame(maxWidth: .infinity)
                .frame(minHeight: 52)
                .background {
                    RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                        .fill(theme.colors.accentAmber)
                        .shadow(color: theme.colors.accentAmber.opacity(0.35), radius: 14, y: 4)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(viewModel.isLastPage ? "进入声景工作室" : "下一页引导")
            .accessibilityHint(viewModel.isLastPage ? "完成引导并进入主界面，默认声景已准备就绪" : "查看下一页产品特色介绍")
            .accessibilityIdentifier(viewModel.isLastPage ? HushAccessibilityID.Onboarding.finishButton : HushAccessibilityID.Onboarding.nextButton)
        }
        .padding(.horizontal, theme.spacing.lg)
        .padding(.top, theme.spacing.sm)
        .padding(.bottom, theme.spacing.lg)
    }

    private func localizedTitle(for page: OnboardingPage) -> String {
        switch page.illustration {
        case .proceduralSynth:
            return HushL10n.text(.onboardingPage1Title, language: language)
        case .focusSanctuary:
            return HushL10n.text(.onboardingPage2Title, language: language)
        case .systemEcosystem:
            return HushL10n.text(.onboardingPage3Title, language: language)
        }
    }

    private func localizedSubtitle(for page: OnboardingPage) -> String {
        switch page.illustration {
        case .proceduralSynth:
            return HushL10n.text(.onboardingPage1Body, language: language)
        case .focusSanctuary:
            return HushL10n.text(.onboardingPage2Body, language: language)
        case .systemEcosystem:
            return HushL10n.text(.onboardingPage3Body, language: language)
        }
    }
}
