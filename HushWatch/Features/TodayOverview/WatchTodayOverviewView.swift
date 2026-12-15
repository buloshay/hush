import SwiftUI

/// 【职责说明】：watchOS 端「今日概览」面板视图，整合今日专注目标弧、连续天数（Streak）、自绘七日 Canvas 微柱状图、近期记录与直写健康/语言控制区。
/// 【设计模式】：纯声明式渲染视图（Today Overview Watch View）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public struct WatchTodayOverviewView: View {
    @Environment(\.hushWatchLanguage) private var language

    @Bindable var viewModel: WatchTodayOverviewViewModel
    let connectivity: WatchConnectivityCoordinator
    let languageManager: WatchLanguageManager
    let theme: any WatchThemeProtocol

    public init(
        viewModel: WatchTodayOverviewViewModel,
        connectivity: WatchConnectivityCoordinator,
        languageManager: WatchLanguageManager,
        theme: any WatchThemeProtocol
    ) {
        self.viewModel = viewModel
        self.connectivity = connectivity
        self.languageManager = languageManager
        self.theme = theme
    }

    public var body: some View {
        let stats = viewModel.stats

        ScrollView {
            VStack(spacing: 10) {
                WatchConnectionStatusBadge(
                    phase: connectivity.connectionPhase,
                    queuedCount: connectivity.queuedCommandCount,
                    language: language,
                    theme: theme
                )

                watchSeasonalBanner

                // 今日圆环指标卡
                HStack(spacing: 10) {
                    WatchCrownDialRing(
                        progress: viewModel.goalProgress,
                        centerHeadline: "\(stats.todayFocusMinutes)m",
                        centerSubtitle: WatchL10n.text(.todayFocusMinutes, language: language),
                        theme: theme
                    )
                    .frame(width: 82, height: 82)

                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 4) {
                            Image(systemName: "flame.fill")
                                .font(.caption)
                                .foregroundStyle(theme.accent)
                            Text(WatchL10n.formatted(.todayStreakDays, language: language, stats.currentStreakDays))
                                .font(.system(.caption, design: .rounded).weight(.bold))
                                .foregroundStyle(theme.textPrimary)
                        }
                        Text(WatchL10n.formatted(.todayGoalLabel, language: language, stats.dailyGoalMinutes))
                            .font(.system(.caption2, design: .rounded))
                            .foregroundStyle(theme.textSecondary)
                        Text(stats.topSoundscapeName)
                            .font(.system(.caption2, design: .rounded))
                            .foregroundStyle(theme.secondaryAccent)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .padding(8)
                .background(
                    RoundedRectangle(cornerRadius: theme.cardCornerRadius, style: .continuous)
                        .fill(theme.surface)
                        .overlay(
                            RoundedRectangle(cornerRadius: theme.cardCornerRadius, style: .continuous)
                                .strokeBorder(theme.borderSubtle, lineWidth: 1)
                        )
                )

                // 七日节律自绘微柱图
                VStack(alignment: .leading, spacing: 6) {
                    Text(WatchL10n.text(.todayWeeklyChart, language: language))
                        .font(.system(.caption2, design: .rounded).weight(.bold))
                        .foregroundStyle(theme.textMuted)

                    Canvas { context, size in
                        let values = stats.weeklyMinutes
                        let maxVal = max(15, values.max() ?? 15)
                        let count = max(1, values.count)
                        let spacing: CGFloat = 6
                        let barWidth = max(4, (size.width - spacing * CGFloat(count - 1)) / CGFloat(count))

                        for (idx, val) in values.enumerated() {
                            let ratio = CGFloat(val) / CGFloat(maxVal)
                            let barH = max(4, (size.height - 4) * ratio)
                            let x = CGFloat(idx) * (barWidth + spacing)
                            let y = size.height - barH
                            let rect = CGRect(x: x, y: y, width: barWidth, height: barH)
                            let color = idx == count - 1 ? theme.accent : theme.secondaryAccent.opacity(0.65)
                            context.fill(
                                Path(roundedRect: rect, cornerRadius: 3),
                                with: .color(color)
                            )
                        }
                    }
                    .frame(height: 44)
                }
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: theme.cardCornerRadius, style: .continuous)
                        .fill(theme.surface)
                )

                // Watch 端 Apple Health 独立直写卡片
                healthSectionCard

                // 近期会话记录列表
                recentSessionsCard

                // 腕上中英双语即时切换
                languageSelectorCard
            }
            .padding(.horizontal, 6)
            .padding(.bottom, 14)
        }
        .background(theme.canvas.ignoresSafeArea())
        .navigationTitle(WatchL10n.text(.todayTitle, language: language))
        .task {
            await viewModel.refreshHealthAndSync()
        }
    }

    private var healthSectionCard: some View {
        let isAuthorized = viewModel.healthState == .authorized && viewModel.isHealthSyncEnabled
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "heart.text.square.fill")
                    .foregroundStyle(isAuthorized ? theme.success : theme.warning)
                Text(WatchL10n.text(.todayHealthTitle, language: language))
                    .font(.system(.caption, design: .rounded).weight(.semibold))
                    .foregroundStyle(theme.textPrimary)
            }
            if isAuthorized {
                Text(WatchL10n.text(.todayHealthEnabled, language: language))
                    .font(.system(.caption2, design: .rounded))
                    .foregroundStyle(theme.success)
            } else if viewModel.healthState != .unavailable {
                Button {
                    Task { await viewModel.authorizeHealth() }
                } label: {
                    Text(WatchL10n.text(.todayHealthAuthorize, language: language))
                }
                .buttonStyle(
                    WatchAcousticPillButtonStyle(
                        fillColor: theme.surfaceElevated,
                        borderColor: theme.accent.opacity(0.5),
                        foregroundColor: theme.accent
                    )
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: theme.cardCornerRadius, style: .continuous)
                .fill(theme.surface)
        )
    }

    private var recentSessionsCard: some View {
        let records = Array(viewModel.stats.recentSessions.prefix(4))
        return VStack(alignment: .leading, spacing: 6) {
            Text(WatchL10n.text(.todayRecentSessions, language: language))
                .font(.system(.caption2, design: .rounded).weight(.bold))
                .foregroundStyle(theme.textMuted)

            if records.isEmpty {
                Text(WatchL10n.text(.todayNoSessions, language: language))
                    .font(.system(.caption2, design: .rounded))
                    .foregroundStyle(theme.textSecondary)
            } else {
                ForEach(records) { item in
                    HStack {
                        Image(systemName: symbolForKind(item.kind))
                            .font(.caption2)
                            .foregroundStyle(item.kind == .sleep ? theme.secondaryAccent : theme.accent)
                            .frame(width: 16)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(item.title)
                                .font(.system(.caption2, design: .rounded).weight(.semibold))
                                .foregroundStyle(theme.textPrimary)
                                .lineLimit(1)
                            Text(item.origin == .watch ? "Apple Watch" : "iPhone")
                                .font(.system(size: 10, design: .rounded))
                                .foregroundStyle(theme.textMuted)
                        }
                        Spacer()
                        Text("\(max(1, item.durationSeconds / 60))\(WatchL10n.text(.focusMinutesUnit, language: language))")
                            .font(.system(.caption2, design: .monospaced).weight(.semibold))
                            .foregroundStyle(theme.textSecondary)
                    }
                    .padding(.vertical, 3)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: theme.cardCornerRadius, style: .continuous)
                .fill(theme.surface)
        )
    }

    private var languageSelectorCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(WatchL10n.text(.todayLanguageTitle, language: language))
                .font(.system(.caption2, design: .rounded).weight(.bold))
                .foregroundStyle(theme.textMuted)

            ForEach(WatchAppLanguage.allCases) { option in
                let isSelected = languageManager.selectedLanguage == option
                let labelKey: WatchStringKey = switch option {
                case .system: .todayLanguageSystem
                case .zhHans: .todayLanguageChinese
                case .en: .todayLanguageEnglish
                }
                Button {
                    viewModel.selectLanguage(option)
                } label: {
                    HStack {
                        Text(WatchL10n.text(labelKey, language: language))
                            .font(.system(.caption2, design: .rounded).weight(.medium))
                            .foregroundStyle(theme.textPrimary)
                        Spacer()
                        if isSelected {
                            Image(systemName: "checkmark")
                                .font(.caption2.bold())
                                .foregroundStyle(theme.accent)
                        }
                    }
                    .padding(.horizontal, 8)
                    .frame(minHeight: 34)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(isSelected ? theme.surfaceElevated : Color.clear)
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: theme.cardCornerRadius, style: .continuous)
                .fill(theme.surface)
        )
    }

    private func symbolForKind(_ kind: WatchSessionKind) -> String {
        switch kind {
        case .focus: return "timer"
        case .sleep: return "moon.stars.fill"
        case .breathing: return "wind"
        }
    }

    private var watchSeasonalBanner: some View {
        let month = Calendar(identifier: .gregorian).component(.month, from: Date())
        let isEn = language.effectiveLanguage() == .en
        let (symbol, titleZH, titleEN): (String, String, String) = switch month {
        case 3, 4, 5: ("leaf.fill", "春令 · 谷雨苔径", "Spring · Grain Rain")
        case 6, 7, 8: ("sparkles", "夏令 · 萤河夜风", "Summer · Firefly Creek")
        case 9, 10, 11: ("wind", "秋令 · 红叶风谣", "Autumn · Maple Wind")
        default: ("snowflake", "冬令 · 初雪围炉", "Winter · First Snow")
        }

        return HStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(theme.accent)
            Text(isEn ? titleEN : titleZH)
                .font(.system(.caption2, design: .rounded).weight(.semibold))
                .foregroundStyle(theme.textPrimary)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: theme.cardCornerRadius, style: .continuous)
                .fill(theme.surface)
                .overlay(
                    RoundedRectangle(cornerRadius: theme.cardCornerRadius, style: .continuous)
                        .strokeBorder(theme.borderSubtle, lineWidth: 1)
                )
        )
    }
}
