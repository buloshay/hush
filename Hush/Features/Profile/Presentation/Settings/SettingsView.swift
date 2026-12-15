import SwiftUI

/// 【职责说明】：全局设置中心抽屉视图，覆盖感官反馈、默认声景、时长预设管理、CSV 导出、清空记录、关于及隐私政策内页导航。
/// 【设计模式】：受控多子页容器视图（Controlled Settings Container View）。
/// 【设计原则】：遵循单一职责原则(SRP)与去系统默认 `Form`/`List` 样式原则，全页面采用夜幕声屿自定义控件。
public struct SettingsView: View {
    /// 设置抽屉内嵌导航子页面枚举
    private enum SubPage: Equatable {
        case root
        case themeCenter
        case purchases
        case dataManagement
        case defaultSoundscape
        case notifications
        case about
        case privacy
    }

    @Environment(\.hushTheme) private var theme
    @Environment(\.hushLanguage) private var language
    @Environment(\.hushLayoutMetrics) private var layoutMetrics
    @Environment(\.dismiss) private var dismiss

    private let viewModel: ProfileViewModel
    private let showsCloseButton: Bool

    @State private var currentPage: SubPage = .root
    @State private var newFocusPresetInput: String = ""
    @State private var newSleepPresetInput: String = ""

    /// 【业务意图】：装配全局设置页面并绑定 `ProfileViewModel`。
    /// 【边界条件】：全部偏好修改实时写回 `ProfileViewModel`；iPad 宽屏自动排布为双栏偏好驾驶舱。
    /// 【副作用】：本地管理子页面路由及自定义预设文本草稿。
    public init(viewModel: ProfileViewModel, showsCloseButton: Bool = true) {
        self.viewModel = viewModel
        self.showsCloseButton = showsCloseButton
    }

    public var body: some View {
        @Bindable var bindableVM = viewModel

        ZStack(alignment: .top) {
            Group {
                switch currentPage {
                case .root:
                    rootSettingsContent
                case .themeCenter:
                    if let themeVM = viewModel.makeThemeSelectionViewModelForSubPage() {
                        ThemeSelectionView(viewModel: themeVM, showsCloseButton: false)
                            .overlay(alignment: .topLeading) {
                                Button {
                                    withAnimation(.easeInOut(duration: 0.22)) {
                                        currentPage = .root
                                    }
                                } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: "chevron.left")
                                        Text("设置")
                                    }
                                    .font(theme.typography.caption.weight(.semibold))
                                    .foregroundStyle(theme.colors.accentAmber)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .acousticRecessedWell()
                                }
                                .buttonStyle(.plain)
                                .padding(.leading, theme.spacing.lg)
                                .padding(.top, 4)
                            }
                            .padding(.top, 26)
                    }
                case .purchases:
                    if let entitlementManager = viewModel.entitlementManager {
                        PurchaseManagementView(entitlementManager: entitlementManager, showsCloseButton: false) {
                            viewModel.isPaywallPresented = true
                        }
                        .overlay(alignment: .topLeading) {
                            Button {
                                withAnimation(.easeInOut(duration: 0.22)) {
                                    currentPage = .root
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "chevron.left")
                                    Text(HushL10n.text(.profileSettingsButton, language: language))
                                }
                                .font(theme.typography.caption.weight(.semibold))
                                .foregroundStyle(theme.colors.accentAmber)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .acousticRecessedWell()
                            }
                            .buttonStyle(.plain)
                            .padding(.leading, theme.spacing.lg)
                            .padding(.top, 4)
                        }
                        .padding(.top, 26)
                    }
                case .defaultSoundscape:
                    defaultSoundscapePickerPage
                case .dataManagement:
                    if let dataVM = viewModel.makeDataManagementViewModelForSubPage() {
                        DataManagementView(viewModel: dataVM, showsCloseButton: false)
                            .overlay(alignment: .topLeading) {
                                Button {
                                    withAnimation(.easeInOut(duration: 0.22)) {
                                        currentPage = .root
                                    }
                                } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: "chevron.left")
                                        Text(HushL10n.text(.profileSettingsButton, language: language))
                                    }
                                    .font(theme.typography.caption.weight(.semibold))
                                    .foregroundStyle(theme.colors.accentAmber)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .acousticRecessedWell()
                                }
                                .buttonStyle(.plain)
                                .padding(.leading, theme.spacing.lg)
                                .padding(.top, 4)
                            }
                            .padding(.top, 26)
                    }
                case .notifications:
                    if let notifVM = viewModel.makeNotificationSettingsViewModelForSubPage() {
                        NotificationSettingsView(viewModel: notifVM, showsCloseButton: false)
                            .overlay(alignment: .topLeading) {
                                Button {
                                    withAnimation(.easeInOut(duration: 0.22)) {
                                        currentPage = .root
                                    }
                                } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: "chevron.left")
                                        Text("设置")
                                    }
                                    .font(theme.typography.caption.weight(.semibold))
                                    .foregroundStyle(theme.colors.accentAmber)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .acousticRecessedWell()
                                }
                                .buttonStyle(.plain)
                                .padding(.leading, theme.spacing.lg)
                                .padding(.top, 4)
                            }
                            .padding(.top, 26)
                    }
                case .about:
                    AboutHushView {
                        withAnimation(.easeInOut(duration: 0.22)) {
                            currentPage = .root
                        }
                    }
                case .privacy:
                    PrivacyPolicyView {
                        withAnimation(.easeInOut(duration: 0.22)) {
                            currentPage = .root
                        }
                    }
                }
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
        .confirmationDialog(
            "确认清空全部历史记录？",
            isPresented: $bindableVM.isClearAllConfirmationPresented,
            titleVisibility: .visible
        ) {
            Button("永久清空全部记录", role: .destructive) {
                Task { await viewModel.confirmClearAllSessions() }
            }
            Button("取消", role: .cancel) {
                viewModel.cancelClearAllSessions()
            }
        } message: {
            Text("该操作将删除本机全部专注与伴眠历史记录（自定义声景预设与偏好设置保留），且不可恢复。")
        }
    }

    /// 【业务意图】：渲染全局设置主列表（感官提示、默认声景与时长、预设管理、数据管理、关于与隐私）。
    /// 【边界条件】：所有交互控件均为自定义组件。
    /// 【副作用】：纯视图拼装与事件透传。
    private var rootSettingsContent: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: theme.spacing.lg) {
                settingsHeader

                if layoutMetrics.usesTwoColumnSettings {
                    HStack(alignment: .top, spacing: theme.spacing.lg) {
                        VStack(alignment: .leading, spacing: theme.spacing.lg) {
                            languageSelectionSection
                            themeAppearanceSection
                            purchasesAndHealthSection
                            sensorySection
                        }
                        .frame(maxWidth: .infinity)

                        VStack(alignment: .leading, spacing: theme.spacing.lg) {
                            defaultsAndPresetsSection
                            dataManagementSection
                            aboutAndComplianceSection
                        }
                        .frame(maxWidth: .infinity)
                    }
                } else {
                    languageSelectionSection
                    themeAppearanceSection
                    purchasesAndHealthSection
                    sensorySection
                    defaultsAndPresetsSection
                    dataManagementSection
                    aboutAndComplianceSection
                }
            }
            .padding(theme.spacing.lg)
        }
    }

    /// 【业务意图】：设置抽屉顶部页眉与关闭按钮。
    /// 【边界条件】：无限制。
    /// 【副作用】：点击关闭抽屉。
    private var settingsHeader: some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text(HushL10n.text(.settingsEyebrow, language: language))
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.accentMist)
                    .tracking(1.6)
                Text(HushL10n.text(.settingsTitle, language: language))
                    .font(theme.typography.displayTitle)
                    .foregroundStyle(theme.colors.textPrimary)
            }
            Spacer()
            if showsCloseButton {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(theme.colors.textSecondary)
                        .frame(width: 36, height: 36)
                        .acousticRecessedWell()
                }
                .buttonStyle(.plain)
                .hushPillHoverEffect()
                .accessibilityLabel("关闭全局设置")
            }
        }
    }

    /// 【业务意图】：应用内语言切换卡片（跟随系统 / 简体中文 / English），即时切换生效并持久落盘。
    /// 【边界条件】：未注入 `languageManager` 时安全隐藏，不影响独立测试。
    /// 【副作用】：触发 `languageManager.selectLanguage(_:)`。
    @ViewBuilder
    private var languageSelectionSection: some View {
        if let languageManager = viewModel.languageManager {
            VStack(alignment: .leading, spacing: theme.spacing.sm) {
                Text(HushL10n.text(.settingsLanguageSection, language: language))
                    .font(theme.typography.sectionTitle)
                    .foregroundStyle(theme.colors.textPrimary)
                Text(HushL10n.text(.settingsLanguageSubtitle, language: language))
                    .font(theme.typography.caption)
                    .foregroundStyle(theme.colors.textMuted)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: theme.spacing.xs) {
                    ForEach(HushAppLanguage.allCases) { option in
                        let isSelected = languageManager.selectedLanguage == option
                        Button {
                            Task { await languageManager.selectLanguage(option) }
                        } label: {
                            Text(option.displayTitle(in: language))
                                .font(theme.typography.caption.weight(isSelected ? .semibold : .regular))
                                .foregroundStyle(isSelected ? theme.colors.onAccentText : theme.colors.textSecondary)
                                .frame(maxWidth: .infinity)
                                .frame(minHeight: 38)
                                .background {
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(isSelected ? theme.colors.accentAmber : theme.colors.surfaceRecessed)
                                }
                        }
                        .buttonStyle(.plain)
                        .hushPillHoverEffect()
                        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
                    }
                }
            }
            .padding(theme.spacing.md)
            .acousticPanel(isHighlighted: false)
        }
    }

    /// 【业务意图】：已购内容管理与 Apple 健康同步聚合入口卡片。
    /// 【边界条件】：无外部状态依赖，根据授权与订阅情况动态显示摘要标签。
    /// 【副作用】：进入已购内容管理子页或切换健康同步。
    @ViewBuilder
    private var purchasesAndHealthSection: some View {
        if viewModel.entitlementManager != nil || viewModel.healthSyncCoordinator != nil {
            VStack(alignment: .leading, spacing: theme.spacing.sm) {
                if let entitlementManager = viewModel.entitlementManager {
                    Button {
                        withAnimation(.easeInOut(duration: 0.22)) {
                            currentPage = .purchases
                        }
                    } label: {
                        HStack {
                            Image(systemName: entitlementManager.isCreatorUnlocked ? "checkmark.seal.fill" : "sparkles")
                                .foregroundStyle(theme.colors.accentAmber)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(HushL10n.text(.purchasesTitle, language: language))
                                    .font(theme.typography.sectionTitle)
                                    .foregroundStyle(theme.colors.textPrimary)
                                Text(
                                    entitlementManager.isCreatorUnlocked
                                    ? HushL10n.text(.purchasesTierCreator, language: language)
                                    : HushL10n.text(.purchasesTierFree, language: language)
                                )
                                .font(theme.typography.caption)
                                .foregroundStyle(theme.colors.textMuted)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(theme.colors.textMuted)
                        }
                        .padding(theme.spacing.sm)
                        .acousticRecessedWell()
                    }
                    .buttonStyle(.plain)
                    .hushPillHoverEffect()
                }

                if let healthCoord = viewModel.healthSyncCoordinator {
                    HStack {
                        Image(systemName: "heart.text.square.fill")
                            .foregroundStyle(theme.colors.accentMist)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(HushL10n.text(.healthTitle, language: language))
                                .font(theme.typography.sectionTitle)
                                .foregroundStyle(theme.colors.textPrimary)
                            Text(HushL10n.text(.healthMonthlyMinutes, language: language) + ": \(healthCoord.monthlySummary.mindfulMinutesThisMonth)")
                                .font(theme.typography.caption)
                                .foregroundStyle(theme.colors.textMuted)
                        }
                        Spacer()
                        AcousticToggleSwitch(
                            isOn: healthCoord.authorizationState == .authorized && healthCoord.isSyncEnabled,
                            accessibilityLabel: HushL10n.text(.healthTitle, language: language)
                        ) {
                            Task {
                                await healthCoord.setSyncEnabled(!(healthCoord.authorizationState == .authorized && healthCoord.isSyncEnabled))
                            }
                        }
                    }
                    .padding(theme.spacing.sm)
                    .acousticRecessedWell()
                }
            }
            .padding(theme.spacing.md)
            .acousticPanel(isHighlighted: false)
        }
    }

    /// 【业务意图】：视觉主题与质感零件入口卡片，直达 4 套实时主题预览与桌面图标同步切换。
    /// 【边界条件】：点击切入嵌入式 `.themeCenter` 子页面。
    /// 【副作用】：变更 `currentPage`。
    private var themeAppearanceSection: some View {
        let swatchDots = [
            theme.colors.canvasDeep,
            theme.colors.surfacePrimary,
            theme.colors.accentAmber,
            theme.colors.accentMist
        ]

        return Button {
            withAnimation(.easeInOut(duration: 0.22)) {
                currentPage = .themeCenter
            }
        } label: {
            HStack(spacing: theme.spacing.md) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("视觉主题与外观")
                        .font(theme.typography.sectionTitle)
                        .foregroundStyle(theme.colors.textPrimary)
                    Text("当前启用：\(theme.name)（\(theme.isLight ? "浅色" : "暗色") · 四套主题可选）")
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textMuted)
                }

                Spacer(minLength: 8)

                HStack(spacing: -4) {
                    ForEach(swatchDots.indices, id: \.self) { index in
                        Circle()
                            .fill(swatchDots[index])
                            .frame(width: 14, height: 14)
                            .overlay {
                                Circle()
                                    .strokeBorder(theme.colors.borderSubtle, lineWidth: 0.75)
                            }
                    }
                }

                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(theme.colors.textMuted)
            }
            .padding(theme.spacing.md)
            .acousticPanel(isHighlighted: false)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("视觉主题与外观，当前 \(theme.name)")
    }

    /// 【业务意图】：感官与声学提示偏好卡片（触觉开关、完成提示音开关、淡出斜率选项）。
    /// 【边界条件】：即时生效持久化。
    /// 【副作用】：写入偏好仓库。
    private var sensorySection: some View {
        VStack(alignment: .leading, spacing: theme.spacing.md) {
            Text("感官与声学提示")
                .font(theme.typography.sectionTitle)
                .foregroundStyle(theme.colors.textPrimary)

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("机械触觉反馈")
                        .font(theme.typography.body)
                        .foregroundStyle(theme.colors.textPrimary)
                    Text("推子刻度、拨动开关与计时节点震动")
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textMuted)
                }
                Spacer()
                AcousticToggleSwitch(
                    isOn: viewModel.preferences.hapticsEnabled,
                    accessibilityLabel: "机械触觉反馈开关"
                ) {
                    viewModel.setHapticsEnabled(!viewModel.preferences.hapticsEnabled)
                }
            }
            .padding(.horizontal, theme.spacing.sm)
            .padding(.vertical, 8)
            .acousticRecessedWell()

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("专注完成钵铃提示音")
                        .font(theme.typography.body)
                        .foregroundStyle(theme.colors.textPrimary)
                    Text("倒计时归零时合成三音阶余振提示")
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textMuted)
                }
                Spacer()
                AcousticToggleSwitch(
                    isOn: viewModel.preferences.completionChimeEnabled,
                    accessibilityLabel: "专注完成提示音开关"
                ) {
                    viewModel.setCompletionChimeEnabled(!viewModel.preferences.completionChimeEnabled)
                }
            }
            .padding(.horizontal, theme.spacing.sm)
            .padding(.vertical, 8)
            .acousticRecessedWell()

            VStack(alignment: .leading, spacing: theme.spacing.xs) {
                Text("定时结束淡出斜率")
                    .font(theme.typography.caption)
                    .foregroundStyle(theme.colors.textSecondary)

                HStack(spacing: theme.spacing.xs) {
                    ForEach(SleepTimerController.fadeOutOptions, id: \.self) { sec in
                        let isSelected = viewModel.preferences.defaultFadeOutSeconds == sec
                        Button {
                            viewModel.setDefaultFadeOutSeconds(sec)
                        } label: {
                            Text("\(sec) 秒")
                                .font(theme.typography.telemetryMono)
                                .foregroundStyle(isSelected ? theme.colors.onAccentText : theme.colors.textSecondary)
                                .frame(maxWidth: .infinity)
                                .frame(minHeight: 36)
                                .background {
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(isSelected ? theme.colors.accentMist : theme.colors.surfaceRecessed)
                                        .overlay {
                                            if !isSelected {
                                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                    .strokeBorder(theme.colors.borderSubtle, lineWidth: theme.spacing.hairlineWidth)
                                            }
                                        }
                                }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: false)
    }

    /// 【业务意图】：默认声景、默认专注/睡眠时长及自定义时长快捷预设管理卡片。
    /// 【边界条件】：禁止删除最后 1 个快捷预设；新增校验 `1...180` 分钟。
    /// 【副作用】：实时更新持久化配置。
    private var defaultsAndPresetsSection: some View {
        VStack(alignment: .leading, spacing: theme.spacing.md) {
            HStack {
                Text("声景与时长预设")
                    .font(theme.typography.sectionTitle)
                    .foregroundStyle(theme.colors.textPrimary)
                Spacer()
                Button("恢复默认") {
                    viewModel.resetDurationPresetsToDefault()
                }
                .font(theme.typography.caption)
                .foregroundStyle(theme.colors.accentMist)
                .buttonStyle(.plain)
            }

            navigationRow(
                symbol: "bell.badge.fill",
                title: "智能通知与提醒",
                subtitle: viewModel.preferences.resolvedNotificationConfig.isMasterEnabled ? "已开启智能排程" : "全部关闭"
            ) {
                withAnimation(.easeInOut(duration: 0.22)) {
                    currentPage = .notifications
                }
            }

            // 默认声景入口
            Button {
                withAnimation(.easeInOut(duration: 0.22)) {
                    currentPage = .defaultSoundscape
                }
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("新会话默认声景")
                            .font(theme.typography.body)
                            .foregroundStyle(theme.colors.textPrimary)
                        Text("冷启动或快速启动计时时优先带起")
                            .font(theme.typography.caption)
                            .foregroundStyle(theme.colors.textMuted)
                    }
                    Spacer()
                    Text(viewModel.defaultSoundscapeDisplayName)
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.accentAmber)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(theme.colors.textMuted)
                }
                .padding(theme.spacing.sm)
                .acousticRecessedWell()
            }
            .buttonStyle(.plain)

            AcousticFader(
                title: "默认专注时长",
                value: Double(viewModel.preferences.defaultFocusMinutes - 1) / 179.0,
                accentColor: theme.colors.accentAmber,
                valueText: "\(viewModel.preferences.defaultFocusMinutes) 分钟",
                onChanged: { ratio in
                    let mins = Int((ratio * 179.0).rounded()) + 1
                    viewModel.setDefaultFocusMinutes(mins)
                },
                onDetent: { viewModel.triggerDetentHaptic() },
                onEditingEnded: nil
            )

            presetChipsManager(
                title: "专注快捷预设（点击删除）",
                presets: viewModel.preferences.customFocusPresets,
                inputText: $newFocusPresetInput,
                accent: theme.colors.accentAmber,
                onRemove: { viewModel.removeCustomFocusPreset($0) },
                onAdd: { mins in
                    viewModel.addCustomFocusPreset(mins)
                    newFocusPresetInput = ""
                }
            )

            AcousticFader(
                title: "默认睡眠时长",
                value: Double(viewModel.preferences.defaultSleepMinutes - 1) / 179.0,
                accentColor: theme.colors.accentMist,
                valueText: "\(viewModel.preferences.defaultSleepMinutes) 分钟",
                onChanged: { ratio in
                    let mins = Int((ratio * 179.0).rounded()) + 1
                    viewModel.setDefaultSleepMinutes(mins)
                },
                onDetent: { viewModel.triggerDetentHaptic() },
                onEditingEnded: nil
            )

            presetChipsManager(
                title: "睡眠快捷预设（点击删除）",
                presets: viewModel.preferences.customSleepPresets,
                inputText: $newSleepPresetInput,
                accent: theme.colors.accentMist,
                onRemove: { viewModel.removeCustomSleepPreset($0) },
                onAdd: { mins in
                    viewModel.addCustomSleepPreset(mins)
                    newSleepPresetInput = ""
                }
            )
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: false)
    }

    /// 【业务意图】：构建预设时长胶囊增删小组件。
    /// 【边界条件】：数字输入框过滤非法非正整数，点击添加立即入库。
    /// 【副作用】：增删预设数组。
    private func presetChipsManager(
        title: String,
        presets: [Int],
        inputText: Binding<String>,
        accent: Color,
        onRemove: @escaping (Int) -> Void,
        onAdd: @escaping (Int) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(theme.typography.caption)
                .foregroundStyle(theme.colors.textMuted)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(presets, id: \.self) { mins in
                        Button {
                            onRemove(mins)
                        } label: {
                            HStack(spacing: 4) {
                                Text("\(mins)m")
                                    .font(theme.typography.telemetryMono)
                                Image(systemName: "xmark")
                                    .font(.system(size: 9, weight: .bold))
                                    .opacity(0.65)
                            }
                            .foregroundStyle(accent)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .acousticRecessedWell()
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            HStack(spacing: theme.spacing.xs) {
                TextField(
                    "",
                    text: inputText,
                    prompt: Text("输入分钟数 (1~180)").foregroundStyle(theme.colors.textMuted)
                )
                .keyboardType(.numberPad)
                .font(theme.typography.caption)
                .foregroundStyle(theme.colors.textPrimary)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .acousticRecessedWell()

                Button {
                    let parsed = Int(inputText.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines)) ?? -1
                    onAdd(parsed)
                } label: {
                    Text("添加")
                        .font(theme.typography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(theme.colors.onAccentText)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Capsule(style: .continuous).fill(accent))
                }
                .buttonStyle(.plain)
            }
        }
    }

    /// 【业务意图】：数据管理卡片，支持导出全部记录为 CSV 文件与危险操作二次确认清空记录。
    /// 【边界条件】：使用系统原生 `ShareLink` 唤起分享面板。
    /// 【副作用】：点击清空弹出确认框。
    private var dataManagementSection: some View {
        VStack(alignment: .leading, spacing: theme.spacing.md) {
            Text("数据与备份")
                .font(theme.typography.sectionTitle)
                .foregroundStyle(theme.colors.textPrimary)

            navigationRow(
                symbol: "externaldrive.badge.icloud",
                title: HushL10n.text(.dataManagementTitle, language: language),
                subtitle: HushL10n.text(.dataManagementSubtitle, language: language)
            ) {
                withAnimation(.easeInOut(duration: 0.22)) {
                    currentPage = .dataManagement
                }
            }

            if let csvURL = viewModel.csvExportURL, viewModel.hasExportableSessions {
                ShareLink(
                    item: csvURL,
                    preview: SharePreview("Hush 专注与伴眠记录.csv", image: Image(systemName: "tablecells"))
                ) {
                    HStack {
                        Image(systemName: "square.and.arrow.up")
                            .foregroundStyle(theme.colors.accentMist)
                        Text("导出专注记录为 CSV")
                            .font(theme.typography.body)
                            .foregroundStyle(theme.colors.textPrimary)
                        Spacer()
                        Text("\(viewModel.snapshot.totalSessions) 条")
                            .font(theme.typography.telemetryMono)
                            .foregroundStyle(theme.colors.textMuted)
                    }
                    .padding(theme.spacing.sm)
                    .acousticRecessedWell()
                }
            } else {
                HStack {
                    Image(systemName: "square.and.arrow.up")
                        .foregroundStyle(theme.colors.textMuted)
                    Text("导出专注记录为 CSV（暂无可导出记录）")
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textMuted)
                    Spacer()
                }
                .padding(theme.spacing.sm)
                .acousticRecessedWell()
            }

            Button {
                viewModel.requestClearAllSessions()
            } label: {
                HStack {
                    Image(systemName: "trash")
                        .foregroundStyle(theme.colors.accentEmber)
                    Text("清空全部专注与伴眠记录")
                        .font(theme.typography.body)
                        .foregroundStyle(theme.colors.accentEmber)
                    Spacer()
                }
                .padding(theme.spacing.sm)
                .background {
                    RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                        .fill(theme.colors.accentEmber.opacity(0.10))
                        .overlay {
                            RoundedRectangle(cornerRadius: theme.spacing.wellRadius, style: .continuous)
                                .strokeBorder(theme.colors.accentEmber.opacity(0.32), lineWidth: theme.spacing.hairlineWidth)
                        }
                }
            }
            .buttonStyle(.plain)
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: false)
    }

    /// 【业务意图】：关于与隐私政策导航卡片。
    /// 【边界条件】：点击平稳切入子页。
    /// 【副作用】：变更 `currentPage`。
    private var aboutAndComplianceSection: some View {
        VStack(alignment: .leading, spacing: theme.spacing.sm) {
            Text("关于与合规")
                .font(theme.typography.sectionTitle)
                .foregroundStyle(theme.colors.textPrimary)

            navigationRow(
                symbol: "questionmark.circle.fill",
                title: HushL10n.text(.helpCenterTitle, language: language),
                subtitle: HushL10n.text(.helpCenterSubtitle, language: language)
            ) {
                viewModel.isSettingsPresented = false
                viewModel.presentHelpCenter(anchor: nil)
            }

            if let supportURL = HelpCenterSearchEngine.makeSupportMailtoURL(isEnglish: language.effectiveLanguage() == .en) {
                Link(destination: supportURL) {
                    HStack(spacing: theme.spacing.sm) {
                        Image(systemName: "envelope.fill")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(theme.colors.accentAmber)
                            .frame(width: 24)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(HushL10n.text(.helpContactSupportAction, language: language))
                                .font(theme.typography.body)
                                .foregroundStyle(theme.colors.textPrimary)
                            Text(HelpCenterSearchEngine.supportEmailAddress)
                                .font(theme.typography.caption)
                                .foregroundStyle(theme.colors.textMuted)
                        }
                        Spacer()
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(theme.colors.textMuted)
                    }
                    .padding(theme.spacing.sm)
                    .acousticRecessedWell()
                }
            }

            navigationRow(symbol: "info.circle", title: "关于 Hush · 声屿", subtitle: "产品理念与技术致谢") {
                withAnimation(.easeInOut(duration: 0.22)) {
                    currentPage = .about
                }
            }

            navigationRow(symbol: "hand.raised.fill", title: "隐私政策", subtitle: "纯本地存储 · 无账号 · 零追踪") {
                withAnimation(.easeInOut(duration: 0.22)) {
                    currentPage = .privacy
                }
            }

            HStack(spacing: theme.spacing.sm) {
                Image(systemName: "square.grid.2x2")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(theme.colors.accentAmber)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text("桌面小组件、灵动岛与 Siri 捷径")
                        .font(theme.typography.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(theme.colors.textPrimary)
                    Text("长按主屏幕可添加「声景捷径」与「专注统计」小组件；专注与伴眠期间将自动点亮灵动岛。")
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textMuted)
                }
            }
            .padding(theme.spacing.sm)
            .frame(maxWidth: .infinity, alignment: .leading)
            .acousticRecessedWell()
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: false)
    }

    /// 【业务意图】：构造默认声景选择子页面，支持切换为「跟随工作室」或任意声景。
    /// 【边界条件】：点击任一项后自动保存并返回主设置页。
    /// 【副作用】：修改 `preferences.defaultSoundscapeID`。
    private var defaultSoundscapePickerPage: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: theme.spacing.md) {
                HStack {
                    Button {
                        withAnimation(.easeInOut(duration: 0.22)) {
                            currentPage = .root
                        }
                    } label: {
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
                    Text("DEFAULT SOUNDSCAPE")
                        .font(theme.typography.eyebrow)
                        .foregroundStyle(theme.colors.accentMist)
                }

                Text("选择默认伴随声景")
                    .font(theme.typography.displayTitle)
                    .foregroundStyle(theme.colors.textPrimary)

                Button {
                    viewModel.setDefaultSoundscape(id: nil)
                    withAnimation(.easeInOut(duration: 0.22)) {
                        currentPage = .root
                    }
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("跟随工作室当前混音")
                                .font(theme.typography.sectionTitle)
                                .foregroundStyle(theme.colors.textPrimary)
                            Text("优先继承你在工作室最后微调的声层配置")
                                .font(theme.typography.caption)
                                .foregroundStyle(theme.colors.textSecondary)
                        }
                        Spacer()
                        if viewModel.preferences.defaultSoundscapeID == nil {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(theme.colors.accentAmber)
                        }
                    }
                    .padding(theme.spacing.md)
                    .acousticPanel(isHighlighted: viewModel.preferences.defaultSoundscapeID == nil)
                }
                .buttonStyle(.plain)

                ForEach(viewModel.allSoundscapes) { soundscape in
                    let isSelected = viewModel.preferences.defaultSoundscapeID == soundscape.id
                    Button {
                        viewModel.setDefaultSoundscape(id: soundscape.id)
                        withAnimation(.easeInOut(duration: 0.22)) {
                            currentPage = .root
                        }
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(soundscape.name)
                                    .font(theme.typography.sectionTitle)
                                    .foregroundStyle(theme.colors.textPrimary)
                                Text(soundscape.subtitle)
                                    .font(theme.typography.caption)
                                    .foregroundStyle(theme.colors.textSecondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            if isSelected {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(theme.colors.accentAmber)
                            }
                        }
                        .padding(theme.spacing.md)
                        .acousticPanel(isHighlighted: isSelected)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(theme.spacing.lg)
        }
    }

    /// 【业务意图】：渲染统一风格子页跳转行。
    /// 【边界条件】：满足 >= 48pt 触控高度。
    /// 【副作用】：触发点击回调。
    private func navigationRow(
        symbol: String,
        title: String,
        subtitle: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: theme.spacing.sm) {
                Image(systemName: symbol)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(theme.colors.accentMist)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(theme.typography.body)
                        .foregroundStyle(theme.colors.textPrimary)
                    Text(subtitle)
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textMuted)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(theme.colors.textMuted)
            }
            .padding(theme.spacing.sm)
            .acousticRecessedWell()
        }
        .buttonStyle(.plain)
    }
}
