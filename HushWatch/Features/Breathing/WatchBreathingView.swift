import SwiftUI

/// 【职责说明】：watchOS 端全屏呼吸引导工作室视图，自绘多瓣辉光呼吸球 Canvas、支持 Reduce Motion 静态缩放降级及数字表冠轮数调节。
/// 【设计模式】：纯声明式渲染视图（Breathing Coach Watch View）。
/// 【设计原则】：遵循单一职责原则(SRP)与 WCAG / Reduce Motion 无障碍安全原则。
public struct WatchBreathingView: View {
    @Environment(\.hushWatchLanguage) private var language
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced

    @Bindable var viewModel: WatchBreathingViewModel
    let theme: any WatchThemeProtocol

    @State private var crownCycles: Double = 6

    public init(viewModel: WatchBreathingViewModel, theme: any WatchThemeProtocol) {
        self.viewModel = viewModel
        self.theme = theme
    }

    public var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                if viewModel.isRunning {
                    activeSessionHalo
                } else {
                    idleSetupSection
                }
            }
            .padding(.horizontal, 6)
            .padding(.bottom, 12)
        }
        .background(theme.canvas.ignoresSafeArea())
        .navigationTitle(WatchL10n.text(.breathTitle, language: language))
        .focusable(!viewModel.isRunning)
        .digitalCrownRotation(
            $crownCycles,
            from: 2,
            through: 16,
            by: 1,
            sensitivity: .medium,
            isContinuous: false,
            isHapticFeedbackEnabled: true
        )
        .onAppear {
            crownCycles = Double(viewModel.targetCycles)
        }
        .onChange(of: crownCycles) { _, nextVal in
            if !viewModel.isRunning {
                viewModel.setTargetCycles(Int(nextVal.rounded()))
            }
        }
    }

    private var activeSessionHalo: some View {
        let eval = viewModel.evaluation
        let scale = reduceMotion ? 0.85 : CGFloat(eval.expansionFactor)
        let phaseColor: Color = switch eval.phase {
        case .inhale: theme.secondaryAccent
        case .holdAfterInhale, .holdAfterExhale: theme.accent
        case .exhale: theme.accentGlow.opacity(0.85)
        }

        return VStack(spacing: 8) {
            ZStack {
                Canvas { context, size in
                    let center = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
                    let maxR = min(size.width, size.height) * 0.44
                    let dynamicR = max(14, maxR * scale)

                    // 六瓣交叠几何呼吸花瓣
                    let petalCount = 6
                    for i in 0..<petalCount {
                        let angle = Angle.degrees(Double(i) * (360.0 / Double(petalCount)) + (reduceMotion ? 0 : eval.expansionFactor * 28.0))
                        let offsetDist = dynamicR * 0.34
                        let petalCenter = CGPoint(
                            x: center.x + cos(angle.radians) * offsetDist,
                            y: center.y + sin(angle.radians) * offsetDist
                        )
                        let petalRadius = dynamicR * 0.62
                        let rect = CGRect(
                            x: petalCenter.x - petalRadius,
                            y: petalCenter.y - petalRadius,
                            width: petalRadius * 2,
                            height: petalRadius * 2
                        )
                        context.fill(
                            Path(ellipseIn: rect),
                            with: .color(phaseColor.opacity(isLuminanceReduced ? 0.14 : 0.24))
                        )
                    }

                    // 中心核心轮廓环
                    let coreRect = CGRect(
                        x: center.x - dynamicR * 0.52,
                        y: center.y - dynamicR * 0.52,
                        width: dynamicR * 1.04,
                        height: dynamicR * 1.04
                    )
                    context.stroke(
                        Path(ellipseIn: coreRect),
                        with: .color(phaseColor.opacity(0.85)),
                        lineWidth: 2.0
                    )
                }
                .frame(height: 126)

                VStack(spacing: 2) {
                    Text(WatchL10n.text(eval.phase.localizationKey, language: language))
                        .font(.system(.headline, design: .rounded))
                        .foregroundStyle(theme.textPrimary)
                    Text("\(eval.phaseRemainingSeconds)s")
                        .font(.system(.caption, design: .monospaced).weight(.semibold))
                        .foregroundStyle(phaseColor)
                }
            }

            Text(WatchL10n.formatted(.breathCycleLabel, language: language, eval.currentCycle, eval.totalCycles))
                .font(.system(.caption2, design: .rounded).weight(.medium))
                .foregroundStyle(theme.textSecondary)

            Button {
                Task { await viewModel.stopSession() }
            } label: {
                Label(WatchL10n.text(.breathStop, language: language), systemImage: "stop.fill")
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

    private var idleSetupSection: some View {
        let isEng = language.effectiveLanguage() == .en

        return VStack(spacing: 8) {
            if viewModel.isCompleted {
                Label(WatchL10n.text(.breathCompletedLabel, language: language), systemImage: "checkmark.seal.fill")
                    .font(.system(.caption2, design: .rounded).weight(.semibold))
                    .foregroundStyle(theme.success)
            } else {
                Text(WatchL10n.text(.breathOfflineBadge, language: language))
                    .font(.system(.caption2, design: .rounded))
                    .foregroundStyle(theme.secondaryAccent)
            }

            ForEach(WatchBreathingTechnique.allCases) { tech in
                let isSelected = viewModel.selectedTechnique == tech
                Button {
                    viewModel.selectTechnique(tech)
                    crownCycles = Double(viewModel.targetCycles)
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(tech.localizedTitle(isEnglish: isEng))
                                .font(.system(.caption, design: .rounded).weight(.semibold))
                                .foregroundStyle(theme.textPrimary)
                            Text(tech.cadenceTag)
                                .font(.system(.caption2, design: .monospaced))
                                .foregroundStyle(isSelected ? theme.accent : theme.textMuted)
                        }
                        Spacer()
                        if isSelected {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(theme.accent)
                        }
                    }
                    .padding(.horizontal, 10)
                    .frame(minHeight: 44)
                    .background(
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .fill(isSelected ? theme.surfaceElevated : theme.surface)
                            .overlay(
                                RoundedRectangle(cornerRadius: 13, style: .continuous)
                                    .strokeBorder(isSelected ? theme.accent.opacity(0.65) : theme.borderSubtle, lineWidth: 1)
                            )
                    )
                }
                .buttonStyle(.plain)
            }

            HStack {
                Text(WatchL10n.formatted(.breathCycleLabel, language: language, viewModel.targetCycles, viewModel.targetCycles))
                    .font(.system(.caption2, design: .rounded))
                    .foregroundStyle(theme.textSecondary)
                Spacer()
                Text("⏱ \(Int(viewModel.selectedTechnique.cycleDurationSeconds * Double(viewModel.targetCycles) / 60.0))\(WatchL10n.text(.focusMinutesUnit, language: language))")
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundStyle(theme.accent)
            }
            .padding(.horizontal, 6)

            Button {
                viewModel.startSession()
            } label: {
                Label(WatchL10n.text(.breathStart, language: language), systemImage: "wind")
            }
            .buttonStyle(
                WatchAcousticPillButtonStyle(
                    fillColor: theme.accent,
                    borderColor: theme.accentGlow,
                    foregroundColor: theme.canvas
                )
            )
        }
    }
}
