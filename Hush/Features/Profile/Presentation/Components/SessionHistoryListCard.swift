import SwiftUI

/// 【职责说明】：按自然日分组的专注与伴眠会话历史明细卡片，支持单条安全删除。
/// 【设计模式】：纯渲染分组列表组件（Presentational History Card）。
/// 【设计原则】：遵循单一职责原则(SRP)与去系统默认 `List` 样式原则。
public struct SessionHistoryListCard: View {
    @Environment(\.hushTheme) private var theme
    @Environment(\.hushLanguage) private var language
    @Environment(\.locale) private var locale

    private let groups: [SessionHistoryDayGroup]
    private let onDeleteSession: (UUID) -> Void

    /// 【业务意图】：构建历史会话记录明细列表卡。
    /// 【边界条件】：无记录时显示友好空状态占位。
    /// 【副作用】：删除单条时透传会话 ID 至外部 ViewModel。
    public init(
        groups: [SessionHistoryDayGroup],
        onDeleteSession: @escaping (UUID) -> Void
    ) {
        self.groups = groups
        self.onDeleteSession = onDeleteSession
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.md) {
            HStack {
                Text(HushL10n.text(.profileHistoryTitle, language: language))
                    .font(theme.typography.sectionTitle)
                    .foregroundStyle(theme.colors.textPrimary)
                Spacer()
                let totalCount = groups.reduce(0) { $0 + $1.sessions.count }
                Text(HushLocaleFormatter.formatInteger(totalCount, locale: locale))
                    .font(theme.typography.telemetryMono)
                    .foregroundStyle(theme.colors.textMuted)
            }

            if groups.isEmpty {
                HStack(spacing: theme.spacing.sm) {
                    ZStack {
                        Circle()
                            .fill(theme.colors.accentAmber.opacity(0.14))
                            .frame(width: 40, height: 40)
                        Image(systemName: "clock.arrow.circlepath")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(theme.colors.accentAmber)
                    }
                    .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("尚无时间胶囊记录")
                            .font(theme.typography.body)
                            .foregroundStyle(theme.colors.textPrimary)
                        Text("在「专注计时」完成或提前结束一次练习后，全部记录都会安静存放在你的本机档案库。")
                            .font(theme.typography.caption)
                            .foregroundStyle(theme.colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(theme.spacing.sm)
                .frame(maxWidth: .infinity, alignment: .leading)
                .acousticRecessedWell()
            } else {
                LazyVStack(alignment: .leading, spacing: theme.spacing.md) {
                    ForEach(groups) { group in
                        VStack(alignment: .leading, spacing: theme.spacing.xs) {
                            Text(HushLocaleFormatter.formatDayGroupTitle(dayStart: group.dayStart, locale: locale))
                                .font(theme.typography.eyebrow)
                                .foregroundStyle(theme.colors.accentMist)
                                .padding(.leading, 2)

                            ForEach(group.sessions) { session in
                                sessionRow(session)
                            }
                        }
                    }
                }
            }
        }
        .padding(theme.spacing.md)
        .acousticPanel(isHighlighted: false)
    }

    /// 【业务意图】：渲染单条会话记录行（模式图标、声景名、开始时间、持续时长、状态徽章与删除按钮）。
    /// 【边界条件】：保留 >= 44pt 行高便于手指点击删除。
    /// 【副作用】：点击删除按钮触发 `onDeleteSession`。
    private func sessionRow(_ session: FocusSession) -> some View {
        let isCompleted = session.status == .completed
        let modeColor: Color
        let symbolName: String
        switch session.mode {
        case .focus:
            modeColor = theme.colors.accentAmber
            symbolName = "scope"
        case .sleep:
            modeColor = theme.colors.accentMist
            symbolName = "moon.stars.fill"
        case .breathing:
            modeColor = theme.colors.accentBotanical
            symbolName = "wind"
        case .rhythm:
            modeColor = theme.colors.accentAmber
            symbolName = "metronome.fill"
        case .soundBath:
            modeColor = theme.colors.accentMist
            symbolName = "tuningfork"
        }

        let subtitleSuffix: String = {
            if session.mode == .breathing, let cycles = session.breathingCycles, cycles > 0 {
                return "\(session.mode.displayName) · \(cycles) 轮 · \(formatTimeOfDay(session.startedAt))"
            }
            if session.mode == .rhythm {
                let bpmTag = session.rhythmBPM.map { "\($0) BPM" } ?? ""
                let accTag = session.rhythmAccuracyScore.map { "\($0)%" } ?? ""
                let detail = [bpmTag, accTag].filter { !$0.isEmpty }.joined(separator: " / ")
                if !detail.isEmpty {
                    return "\(session.mode.displayName) · \(detail) · \(formatTimeOfDay(session.startedAt))"
                }
            }
            if session.mode == .soundBath, let hz = session.soundBathTuningHz {
                return "\(session.mode.displayName) · \(hz) Hz · \(formatTimeOfDay(session.startedAt))"
            }
            return "\(session.mode.displayName) · \(formatTimeOfDay(session.startedAt))"
        }()

        return HStack(spacing: theme.spacing.sm) {
            Image(systemName: symbolName)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(modeColor)
                .frame(width: 28, height: 28)
                .background(Circle().fill(modeColor.opacity(0.14)))

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(session.soundscapeName)
                        .font(theme.typography.body)
                        .foregroundStyle(theme.colors.textPrimary)
                        .lineLimit(1)

                    Text(statusBadgeText(for: session))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(isCompleted ? modeColor : theme.colors.accentEmber)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background {
                            Capsule(style: .continuous)
                                .fill((isCompleted ? modeColor : theme.colors.accentEmber).opacity(0.14))
                        }
                }

                Text(subtitleSuffix)
                    .font(theme.typography.caption)
                    .foregroundStyle(theme.colors.textMuted)
            }

            Spacer()

            Text(ProfileAnalyticsService.formatDuration(seconds: session.actualDurationSeconds))
                .font(theme.typography.telemetryMono)
                .foregroundStyle(theme.colors.textSecondary)

            Button {
                onDeleteSession(session.id)
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 13))
                    .foregroundStyle(theme.colors.textMuted)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("删除该条\(session.soundscapeName)记录")
        }
        .padding(.horizontal, theme.spacing.sm)
        .padding(.vertical, 10)
        .acousticRecessedWell()
    }

    /// 【业务意图】：映射会话状态短标签。
    /// 【边界条件】：区分完成与放弃/中断。
    /// 【副作用】：纯字符串映射。
    private func statusBadgeText(for session: FocusSession) -> String {
        switch session.status {
        case .completed:
            return "已完成"
        case .cancelled:
            return "已放弃"
        case .interrupted:
            return "已中断"
        }
    }

    /// 【业务意图】：格式化本地时分 (`HH:mm`)。
    /// 【边界条件】：无限制。
    /// 【副作用】：纯日期格式化。
    private func formatTimeOfDay(_ date: Date) -> String {
        date.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits))
    }
}
