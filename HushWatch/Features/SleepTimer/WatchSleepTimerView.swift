import SwiftUI

/// 【职责说明】：watchOS 端「伴眠定时器」视图，提供昏暗不刺眼的深夜刻度盘、表冠快捷调分、渐弱收声窗口切换与单手起停按键。
/// 【设计模式】：纯声明式渲染视图（Declarative Sleep View）。
/// 【设计原则】：遵循单一职责原则(SRP)与夜间助眠低蓝光柔和美学。
public struct WatchSleepTimerView: View {
    @Environment(\.hushWatchLanguage) private var language
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced

    @Bindable var viewModel: WatchSleepTimerViewModel
    let theme: any WatchThemeProtocol

    @State private var crownMinutes: Double = 30

    public init(viewModel: WatchSleepTimerViewModel, theme: any WatchThemeProtocol) {
        self.viewModel = viewModel
        self.theme = theme
    }

    public var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                TimelineView(.periodic(from: .now, by: isLuminanceReduced ? 15.0 : 1.0)) { context in
                    let rem = viewModel.effectiveRemainingSeconds(at: context.date)
                    let prog = viewModel.progress(at: context.date)
                    let labelKey: WatchStringKey = switch viewModel.phase {
                    case .fadingOut: .sleepFadingLabel
                    case .sleeping: .sleepRunningLabel
                    default: .focusCrownHint
                    }

                    WatchCrownDialRing(
                        progress: prog,
                        centerHeadline: formatMMSS(rem),
                        centerSubtitle: WatchL10n.text(labelKey, language: language),
                        theme: theme,
                        accentOverride: theme.secondaryAccent,
                        isPulsing: viewModel.phase == .sleeping || viewModel.phase == .fadingOut
                    )
                    .frame(maxWidth: 146)
                }

                if viewModel.phase == .idle {
                    Button {
                        Task { await viewModel.startSleep() }
                    } label: {
                        Label(WatchL10n.text(.sleepStart, language: language), systemImage: "moon.stars.fill")
                    }
                    .buttonStyle(
                        WatchAcousticPillButtonStyle(
                            fillColor: theme.secondaryAccent,
                            borderColor: theme.secondaryAccent.opacity(0.75),
                            foregroundColor: theme.canvas
                        )
                    )

                    Button {
                        viewModel.cycleFadeMinutes()
                    } label: {
                        HStack {
                            Image(systemName: "waveform.path.ecg")
                                .font(.caption2)
                            Text(WatchL10n.formatted(.sleepFadeLabel, language: language, viewModel.fadeMinutes))
                                .font(.system(.caption2, design: .rounded).weight(.medium))
                        }
                        .foregroundStyle(theme.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: 34)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(theme.surface)
                        )
                    }
                    .buttonStyle(.plain)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(WatchSleepTimerViewModel.presetMinutes, id: \.self) { mins in
                                let isSelected = viewModel.selectedMinutes == mins
                                Button {
                                    crownMinutes = Double(mins)
                                    viewModel.setMinutes(mins)
                                } label: {
                                    Text("\(mins)\(WatchL10n.text(.focusMinutesUnit, language: language))")
                                        .font(.system(.caption2, design: .monospaced).weight(.semibold))
                                        .foregroundStyle(isSelected ? theme.canvas : theme.textSecondary)
                                        .padding(.horizontal, 10)
                                        .frame(minHeight: 34)
                                        .background(
                                            Capsule(style: .continuous)
                                                .fill(isSelected ? theme.secondaryAccent : theme.surface)
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                } else {
                    Button {
                        Task { await viewModel.cancelSleep() }
                    } label: {
                        Label(WatchL10n.text(.sleepCancel, language: language), systemImage: "xmark")
                    }
                    .buttonStyle(
                        WatchAcousticPillButtonStyle(
                            fillColor: theme.warning.opacity(0.18),
                            borderColor: theme.warning.opacity(0.5),
                            foregroundColor: theme.warning
                        )
                    )
                }
            }
            .padding(.horizontal, 6)
            .padding(.bottom, 12)
        }
        .background(theme.canvas.ignoresSafeArea())
        .navigationTitle(WatchL10n.text(.sleepTitle, language: language))
        .focusable(viewModel.phase == .idle)
        .digitalCrownRotation(
            $crownMinutes,
            from: 5,
            through: 90,
            by: 5,
            sensitivity: .medium,
            isContinuous: false,
            isHapticFeedbackEnabled: true
        )
        .onAppear {
            crownMinutes = Double(viewModel.selectedMinutes)
        }
        .onChange(of: crownMinutes) { _, nextVal in
            if viewModel.phase == .idle {
                viewModel.setMinutes(Int(nextVal.rounded()))
            }
        }
    }

    private func formatMMSS(_ seconds: Int) -> String {
        let clamped = max(0, seconds)
        return String(format: "%02d:%02d", clamped / 60, clamped % 60)
    }
}
