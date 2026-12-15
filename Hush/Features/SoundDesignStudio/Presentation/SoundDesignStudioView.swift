import SwiftUI

/// 【职责说明】：独立新模块「声音设计工作室」完整工作台，支撑合成器微观发声调节、通道三段 DSP 精修、A/B 瞬时对比试听、保存自定义声音与加入主混音。
/// 【设计模式】：纯表现层主容器视图（Pure Presentational Studio Sheet）。
/// 【设计原则】：遵循单一职责原则(SRP)与迪米特法则(LoD)，全部领域编排由 `SoundDesignStudioViewModel` 承接。
public struct SoundDesignStudioView: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.hushLayoutMetrics) private var layoutMetrics
    @Environment(\.dismiss) private var dismiss

    private let viewModel: SoundDesignStudioViewModel
    private let showsCloseButton: Bool

    @State private var isSaveSheetPresented: Bool = false
    @State private var renameNameInput: String = ""
    @State private var renameNotesInput: String = ""

    /// 【业务意图】：构建声音设计工作室主工作区。
    /// 【边界条件】：退出页面自动停掉临时试听播放；iPad 宽屏自动呈现双栏调音台布局。
    /// 【副作用】：纯声明式渲染。
    public init(viewModel: SoundDesignStudioViewModel, showsCloseButton: Bool = true) {
        self.viewModel = viewModel
        self.showsCloseButton = showsCloseButton
    }

    public var body: some View {
        @Bindable var bindableVM = viewModel

        ZStack(alignment: .top) {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: theme.spacing.lg) {
                    headerBar
                    if layoutMetrics.usesTwoColumnSoundDesign {
                        HStack(alignment: .top, spacing: theme.spacing.lg) {
                            VStack(alignment: .leading, spacing: theme.spacing.md) {
                                auditionAndABBar
                                baseKindSelector
                                savedLibraryPanel
                            }
                            .frame(maxWidth: .infinity)

                            VStack(alignment: .leading, spacing: theme.spacing.md) {
                                inspectorTabBar

                                switch viewModel.activeTab {
                                case .synthParams:
                                    synthParamsPanel
                                case .channelEQ, .dynamics, .spatialAndSend:
                                    ChannelDSPEditorSection(
                                        activeTab: viewModel.activeTab,
                                        dspConfig: $bindableVM.dspConfigB,
                                        onDetent: { viewModel.triggerDetentHaptic() },
                                        onCommitted: { Task { await viewModel.commitLiveEdit() } }
                                    )
                                case .savedLibrary:
                                    synthParamsPanel
                                }
                            }
                            .frame(maxWidth: .infinity)
                        }
                    } else {
                        auditionAndABBar
                        baseKindSelector
                        inspectorTabBar

                        switch viewModel.activeTab {
                        case .synthParams:
                            synthParamsPanel
                        case .channelEQ, .dynamics, .spatialAndSend:
                            ChannelDSPEditorSection(
                                activeTab: viewModel.activeTab,
                                dspConfig: $bindableVM.dspConfigB,
                                onDetent: { viewModel.triggerDetentHaptic() },
                                onCommitted: { Task { await viewModel.commitLiveEdit() } }
                            )
                        case .savedLibrary:
                            savedLibraryPanel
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
            await viewModel.loadInitialData()
        }
        .onDisappear {
            Task { await viewModel.stopAudition() }
        }
        .sheet(isPresented: $isSaveSheetPresented) {
            saveCustomSoundSheet
                .environment(\.hushTheme, theme)
                .preferredColorScheme(theme.preferredColorScheme)
        }
        .sheet(item: $bindableVM.renamingSound) { sound in
            renameCustomSoundSheet(sound)
                .environment(\.hushTheme, theme)
                .preferredColorScheme(theme.preferredColorScheme)
        }
    }

    private var headerBar: some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text("SOUND DESIGN LAB")
                    .font(theme.typography.eyebrow)
                    .foregroundStyle(theme.colors.accentMist)
                    .tracking(1.6)
                Text("声音设计工作室")
                    .font(theme.typography.displayTitle)
                    .foregroundStyle(theme.colors.textPrimary)
            }
            Spacer()
            if showsCloseButton {
                Button {
                    Task {
                        await viewModel.stopAudition()
                        dismiss()
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(theme.colors.textSecondary)
                        .frame(width: 44, height: 44)
                        .acousticRecessedWell()
                }
                .buttonStyle(.plain)
                .hushPillHoverEffect()
                .accessibilityLabel("关闭声音设计工作室")
            }
        }
    }

    private var auditionAndABBar: some View {
        VStack(alignment: .leading, spacing: theme.spacing.sm) {
            HStack(spacing: theme.spacing.xs) {
                Button {
                    Task { await viewModel.toggleAudition() }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: viewModel.isAuditioning ? "pause.fill" : "play.fill")
                            .font(.system(size: 12, weight: .bold))
                        Text(viewModel.isAuditioning ? "停止试听" : "实时试听")
                            .font(theme.typography.caption)
                            .fontWeight(.semibold)
                    }
                    .foregroundStyle(theme.colors.onAccentText)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 42)
                    .background(Capsule(style: .continuous).fill(theme.colors.accentAmber))
                }
                .buttonStyle(.plain)

                ForEach(ABCompareSlot.allCases) { slot in
                    let isSelected = viewModel.activeCompareSlot == slot
                    Button {
                        Task { await viewModel.selectCompareSlot(slot) }
                    } label: {
                        Text(slot.title)
                            .font(theme.typography.caption)
                            .fontWeight(isSelected ? .semibold : .regular)
                            .foregroundStyle(isSelected ? theme.colors.onAccentText : theme.colors.textSecondary)
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: 42)
                            .background {
                                Capsule(style: .continuous)
                                    .fill(isSelected ? theme.colors.accentMist : theme.colors.surfaceRecessed)
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? [.isSelected] : [])
                }
            }

            HStack(spacing: theme.spacing.xs) {
                Button {
                    isSaveSheetPresented = true
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "square.and.arrow.down")
                            .font(.system(size: 12, weight: .semibold))
                        Text(viewModel.editingCustomSoundID == nil ? "存为自定义声音" : "更新配方")
                            .font(theme.typography.caption)
                            .fontWeight(.semibold)
                    }
                    .foregroundStyle(theme.colors.accentAmber)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 40)
                    .acousticRecessedWell()
                }
                .buttonStyle(.plain)

                Button {
                    Task {
                        if let saved = await viewModel.saveCurrentAsCustomSound() {
                            await viewModel.applyToStudioMix(saved)
                            dismiss()
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "plus.circle.fill")
                            .font(.system(size: 12, weight: .semibold))
                        Text("应用到混音台")
                            .font(theme.typography.caption)
                            .fontWeight(.semibold)
                    }
                    .foregroundStyle(theme.colors.accentMist)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 40)
                    .acousticRecessedWell()
                }
                .buttonStyle(.plain)

                Button {
                    Task { await viewModel.resetTunedParameters() }
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(theme.colors.textSecondary)
                        .frame(width: 44, height: 40)
                        .acousticRecessedWell()
                }
                .buttonStyle(.plain)
                .accessibilityLabel("重置当前声音设计参数")
            }
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: viewModel.isAuditioning)
    }

    private var baseKindSelector: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: theme.spacing.xs) {
                ForEach(SoundKind.allCases) { kind in
                    let isSelected = kind == viewModel.selectedKind
                    Button {
                        Task { await viewModel.selectBaseKind(kind) }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: kind.semanticSymbolName)
                                .font(.system(size: 11, weight: .semibold))
                            Text(kind.displayName)
                                .font(theme.typography.caption)
                                .fontWeight(isSelected ? .semibold : .regular)
                        }
                        .foregroundStyle(isSelected ? theme.colors.onAccentText : theme.colors.textSecondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background {
                            Capsule(style: .continuous)
                                .fill(isSelected ? theme.colors.accentAmber : theme.colors.surfacePrimary)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? [.isSelected] : [])
                }
            }
        }
    }

    private var inspectorTabBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: theme.spacing.xs) {
                ForEach(SoundDesignInspectorTab.allCases) { tab in
                    let isSelected = viewModel.activeTab == tab
                    Button {
                        viewModel.activeTab = tab
                    } label: {
                        Text(tab.title)
                            .font(theme.typography.caption)
                            .fontWeight(isSelected ? .semibold : .regular)
                            .foregroundStyle(isSelected ? theme.colors.onAccentText : theme.colors.textSecondary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background {
                                Capsule(style: .continuous)
                                    .fill(isSelected ? theme.colors.accentMist : theme.colors.surfaceRecessed)
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? [.isSelected] : [])
                }
            }
        }
    }

    private var synthParamsPanel: some View {
        @Bindable var bindableVM = viewModel
        let descriptors = viewModel.currentDescriptors

        return VStack(alignment: .leading, spacing: theme.spacing.md) {
            HStack {
                Text("\(viewModel.selectedKind.displayName) · 物理发声旋钮矩阵")
                    .font(theme.typography.sectionTitle)
                    .foregroundStyle(theme.colors.textPrimary)
                Spacer()
                AcousticBadge(text: "4 维微观参数", tone: .amber)
            }

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: theme.spacing.sm) {
                ForEach(descriptors) { desc in
                    let val = viewModel.designParamsB[slot: desc.slotIndex]
                    AcousticRotaryKnob(
                        title: desc.title,
                        value: val,
                        minLabel: desc.minLabel,
                        maxLabel: desc.maxLabel,
                        valueText: "\(Int((val * 100).rounded()))%",
                        accentColor: desc.slotIndex % 2 == 0 ? theme.colors.accentAmber : theme.colors.accentMist,
                        onChanged: { next in
                            bindableVM.designParamsB[slot: desc.slotIndex] = next
                            Task { await viewModel.commitLiveEdit() }
                        },
                        onDetent: { viewModel.triggerDetentHaptic() },
                        onEditingEnded: { Task { await viewModel.commitLiveEdit() } }
                    )
                }
            }

            AcousticFader(
                title: "基音音量增益",
                value: viewModel.volumeB,
                accentColor: theme.colors.accentAmber,
                valueText: "\(Int((viewModel.volumeB * 100).rounded()))%",
                onChanged: { next in
                    bindableVM.volumeB = next
                    Task { await viewModel.commitLiveEdit() }
                },
                onDetent: { viewModel.triggerDetentHaptic() },
                onEditingEnded: { Task { await viewModel.commitLiveEdit() } }
            )

            AcousticFader(
                title: "音色明暗滤波",
                value: viewModel.toneB,
                accentColor: theme.colors.accentMist,
                valueText: "\(Int((viewModel.toneB * 100).rounded()))%",
                onChanged: { next in
                    bindableVM.toneB = next
                    Task { await viewModel.commitLiveEdit() }
                },
                onDetent: { viewModel.triggerDetentHaptic() },
                onEditingEnded: { Task { await viewModel.commitLiveEdit() } }
            )
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: false)
    }

    private var savedLibraryPanel: some View {
        VStack(alignment: .leading, spacing: theme.spacing.md) {
            HStack {
                Text("已保存自定义声音")
                    .font(theme.typography.sectionTitle)
                    .foregroundStyle(theme.colors.textPrimary)
                Spacer()
                Text("共 \(viewModel.savedSounds.count) 枚")
                    .font(theme.typography.telemetryMono)
                    .foregroundStyle(theme.colors.textMuted)
            }

            if viewModel.savedSounds.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("尚未保存个人调校声音")
                        .font(theme.typography.body)
                        .foregroundStyle(theme.colors.textPrimary)
                    Text("在上方自由调校发声旋钮、EQ 曲线与双耳定位后，点击「存为自定义声音」即可沉淀专属声音配方。")
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textSecondary)
                }
                .padding(theme.spacing.sm)
                .frame(maxWidth: .infinity, alignment: .leading)
                .acousticRecessedWell()
            } else {
                LazyVStack(spacing: theme.spacing.sm) {
                    ForEach(viewModel.savedSounds) { sound in
                        customSoundRow(sound)
                    }
                }
            }
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: false)
    }

    private func customSoundRow(_ sound: CustomSound) -> some View {
        VStack(alignment: .leading, spacing: theme.spacing.xs) {
            HStack {
                Image(systemName: sound.baseKind.semanticSymbolName)
                    .foregroundStyle(theme.colors.accentAmber)
                VStack(alignment: .leading, spacing: 2) {
                    Text(sound.name)
                        .font(theme.typography.sectionTitle)
                        .foregroundStyle(theme.colors.textPrimary)
                    Text("\(sound.baseKind.displayName)\(sound.dspConfig.hasActiveProcessing ? " · 已配置 DSP" : "")")
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textMuted)
                }
                Spacer()

                Button {
                    renameNameInput = sound.name
                    renameNotesInput = sound.notes
                    viewModel.renamingSound = sound
                } label: {
                    Image(systemName: "pencil")
                        .font(.system(size: 13))
                        .foregroundStyle(theme.colors.textSecondary)
                        .frame(width: 40, height: 40)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("重命名\(sound.name)")

                Button {
                    Task { await viewModel.deleteCustomSound(sound) }
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 13))
                        .foregroundStyle(theme.colors.textMuted)
                        .frame(width: 40, height: 40)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("删除\(sound.name)")
            }

            HStack(spacing: theme.spacing.xs) {
                Button {
                    Task { await viewModel.loadCustomSound(sound) }
                } label: {
                    Text("载入微调")
                        .font(theme.typography.caption)
                        .foregroundStyle(theme.colors.textPrimary)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 38)
                        .acousticRecessedWell()
                }
                .buttonStyle(.plain)

                Button {
                    Task {
                        await viewModel.applyToStudioMix(sound)
                        dismiss()
                    }
                } label: {
                    Text("加入主混音")
                        .font(theme.typography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(theme.colors.onAccentText)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 38)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(theme.colors.accentAmber))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(theme.spacing.sm)
        .acousticRecessedWell()
        .hushPointerHoverEffect(hoverScale: 1.008, cornerRadius: 14)
        .draggable(CustomSoundDragPayload(customSound: sound))
        .contextMenu {
            Button {
                Task { await viewModel.loadCustomSound(sound) }
            } label: {
                Label("载入编辑参数", systemImage: "slider.horizontal.3")
            }
            Button {
                Task {
                    await viewModel.applyToStudioMix(sound)
                    if showsCloseButton {
                        dismiss()
                    }
                }
            } label: {
                Label("直接加入主混音台", systemImage: "plus.circle")
            }
            Button(role: .destructive) {
                Task { await viewModel.deleteCustomSound(sound) }
            } label: {
                Label("删除配方", systemImage: "trash")
            }
        }
    }

    private var saveCustomSoundSheet: some View {
        @Bindable var bindableVM = viewModel
        return VStack(alignment: .leading, spacing: theme.spacing.md) {
            Text("保存自定义声音配方")
                .font(theme.typography.displayTitle)
                .foregroundStyle(theme.colors.textPrimary)

            TextField("例如：冬夜密雨重低频版", text: $bindableVM.customSoundNameInput)
                .font(theme.typography.body)
                .foregroundStyle(theme.colors.textPrimary)
                .padding(12)
                .acousticRecessedWell()

            TextField("调音备注（可选）", text: $bindableVM.customSoundNotesInput)
                .font(theme.typography.body)
                .foregroundStyle(theme.colors.textPrimary)
                .padding(12)
                .acousticRecessedWell()

            Spacer()

            Button {
                Task {
                    await viewModel.saveCurrentAsCustomSound()
                    isSaveSheetPresented = false
                }
            } label: {
                Text("确认保存")
                    .font(theme.typography.sectionTitle)
                    .foregroundStyle(theme.colors.onAccentText)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 48)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(theme.colors.accentAmber))
            }
            .buttonStyle(.plain)
        }
        .padding(theme.spacing.lg)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .acousticCanvasBackground()
        .presentationDetents([.medium])
    }

    private func renameCustomSoundSheet(_ sound: CustomSound) -> some View {
        VStack(alignment: .leading, spacing: theme.spacing.md) {
            Text("重命名「\(sound.name)」")
                .font(theme.typography.displayTitle)
                .foregroundStyle(theme.colors.textPrimary)

            TextField("新的声音名称", text: $renameNameInput)
                .font(theme.typography.body)
                .foregroundStyle(theme.colors.textPrimary)
                .padding(12)
                .acousticRecessedWell()

            TextField("备注（可选）", text: $renameNotesInput)
                .font(theme.typography.body)
                .foregroundStyle(theme.colors.textPrimary)
                .padding(12)
                .acousticRecessedWell()

            Spacer()

            Button {
                Task {
                    await viewModel.renameCustomSound(sound, newName: renameNameInput, newNotes: renameNotesInput)
                }
            } label: {
                Text("保存修改")
                    .font(theme.typography.sectionTitle)
                    .foregroundStyle(theme.colors.onAccentText)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 48)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(theme.colors.accentAmber))
            }
            .buttonStyle(.plain)
        }
        .padding(theme.spacing.lg)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .acousticCanvasBackground()
        .presentationDetents([.medium])
    }
}
