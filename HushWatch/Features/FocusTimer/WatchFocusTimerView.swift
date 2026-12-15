import SwiftUI

/// 【职责说明】：watchOS 端「专注计时」主界面，融合表冠精准选时、常亮息屏（Always-On）抬腕实时读秒以及手机联机双向镜像指示。
/// 【设计模式】：纯声明式渲染视图（Focus Timer Watch View）。
/// 【设计原则】：遵循单一职责原则(SRP)与 `isLuminanceReduced` 低功耗视觉对齐规范。
public struct WatchFocusTimerView: View {
    @Environment(\.hushWatchLanguage) private var language
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced

    @Bindable var viewModel: WatchFocusTimerViewModel
    let connectivity: WatchConnectivityCoordinator
    let theme: any WatchThemeProtocol

    @State private var crownMinutes: Double = 25

    public init(
        viewModel: WatchFocusTimerViewModel,
        connectivity: WatchConnectivityCoordinator,
        theme: any WatchThemeProtocol
    ) {
        self.viewModel = viewModel
        self.connectivity = connectivity
        self.theme = theme
    }

    public var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                TimelineView(.periodic(from: .now, by: isLuminanceReduced ? 15.0 : 1.0)) { context in
                    let phase = viewModel.displayPhase
                    let rem = viewModel.effectiveRemainingSeconds(at: context.date)
                    let prog = viewModel.progress(at: context.date)
                    let subtitle = subtitleForPhase(phase)

                    WatchCrownDialRing(
                        progress: prog,
                        centerHeadline: formatMMSS(rem),
                        centerSubtitle: subtitle,
                        theme: theme,
                        isPulsing: phase == .focusing
                    )
                    .frame(maxWidth: 148)
                }

                if viewModel.isMirroringPhoneSession {
                    Label(
                        WatchL10n.text(.focusMirroringPhone, language: language),
                        systemImage: "iphone.radiowaves.left.and.right"
                    )
                    .font(.system(.caption2, design: .rounded).weight(.medium))
                    .foregroundStyle(theme.secondaryAccent)
                } else if let banner = viewModel.completedBannerText {
                    Label(banner, systemImage: "checkmark.seal.fill")
                        .font(.system(.caption2, design: .rounded).weight(.semibold))
                        .foregroundStyle(theme.success)
                }

                actionControlsSection

                if !viewModel.displayPhase.isSessionActive {
                    presetMinutesGrid
                }
            }
            .padding(.horizontal, 6)
            .padding(.bottom, 12)
        }
        .background(theme.canvas.ignoresSafeArea())
        .navigationTitle(WatchL10n.text(.focusTitle, language: language))
        .focusable(!viewModel.displayPhase.isSessionActive)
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
            if !viewModel.displayPhase.isSessionActive {
                viewModel.setMinutes(Int(nextVal.rounded()))
            }
        }
    }

    @ViewBuilder
    private var actionControlsSection: some View {
        switch viewModel.displayPhase {
        case .idle, .completed:
            VStack(spacing: 6) {
                Button {
                    Task { await viewModel.startFocus() }
                } label: {
                    Label(WatchL10n.text(.focusStart, language: language), systemImage: "play.fill")
                }
                .buttonStyle(
                    WatchAcousticPillButtonStyle(
                        fillColor: theme.accent,
                        borderColor: theme.accentGlow,
                        foregroundColor: theme.canvas
                    )
                )

                if connectivity.connectionPhase == .connected {
                    Toggle(isOn: $viewModel.triggerPhoneAudioWhenConnected) {
                        Text(WatchL10n.text(.soundControlOnPhone, language: language))
                            .font(.system(.caption2, design: .rounded))
                            .foregroundStyle(theme.textSecondary)
                            .lineLimit(1)
                    }
                    .tint(theme.accent)
                    .padding(.horizontal, 6)
                }
            }

        case .focusing:
            HStack(spacing: 8) {
                Button {
                    Task { await viewModel.pause() }
                } label: {
                    Image(systemName: "pause.fill")
                }
                .buttonStyle(
                    WatchAcousticPillButtonStyle(
                        fillColor: theme.surfaceElevated,
                        borderColor: theme.accent.opacity(0.6),
                        foregroundColor: theme.accent
                    )
                )
                .accessibilityLabel(WatchL10n.text(.focusPause, language: language))

                Button {
                    Task { await viewModel.stop() }
                } label: {
                    Image(systemName: "stop.fill")
                }
                .buttonStyle(
                    WatchAcousticPillButtonStyle(
                        fillColor: theme.warning.opacity(0.18),
                        borderColor: theme.warning.opacity(0.5),
                        foregroundColor: theme.warning
                    )
                )
                .accessibilityLabel(WatchL10n.text(.focusStop, language: language))
            }

        case .paused:
            HStack(spacing: 8) {
                Button {
                    Task { await viewModel.resume() }
                } label: {
                    Image(systemName: "play.fill")
                }
                .buttonStyle(
                    WatchAcousticPillButtonStyle(
                        fillColor: theme.accent,
                        borderColor: theme.accentGlow,
                        foregroundColor: theme.canvas
                    )
                )
                .accessibilityLabel(WatchL10n.text(.focusResume, language: language))

                Button {
                    Task { await viewModel.stop() }
                } label: {
                    Image(systemName: "stop.fill")
                }
                .buttonStyle(
                    WatchAcousticPillButtonStyle(
                        fillColor: theme.warning.opacity(0.18),
                        borderColor: theme.warning.opacity(0.5),
                        foregroundColor: theme.warning
                    )
                )
                .accessibilityLabel(WatchL10n.text(.focusStop, language: language))
            }

        case .sleeping, .fadingOut:
            EmptyView()
        }
    }

    private var presetMinutesGrid: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(WatchFocusTimerViewModel.presetMinutes, id: \.self) { mins in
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
                                    .fill(isSelected ? theme.accent : theme.surface)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 2)
        }
    }

    private func subtitleForPhase(_ phase: WatchTimerPhase) -> String {
        switch phase {
        case .focusing:
            return WatchL10n.text(.focusFocusingLabel, language: language)
        case .paused:
            return WatchL10n.text(.focusPausedLabel, language: language)
        case .completed:
            return WatchL10n.text(.focusCompletedTitle, language: language)
        default:
            return WatchL10n.text(.focusCrownHint, language: language)
        }
    }

    private func formatMMSS(_ seconds: Int) -> String {
        let clamped = max(0, seconds)
        let mins = clamped / 60
        let secs = clamped % 60
        return String(format: "%02d:%02d", mins, secs)
    }
}
