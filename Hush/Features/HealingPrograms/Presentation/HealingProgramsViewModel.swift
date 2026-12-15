import Foundation
import Observation

/// 【职责说明】：声景疗愈计划视图模型，管理多日课程筛选、加入计划、打卡/撤销、完成度统计与一键启动当日声景计时联动。
/// 【设计模式】：MVVM 视图模型（ViewModel）+ 依赖注入（DI）。
/// 【设计原则】：遵循单一职责原则(SRP)、依赖倒置原则(DIP)与迪米特法则(LoD)。
@MainActor
@Observable
public final class HealingProgramsViewModel {
    private let progressService: HealingProgramProgressService
    private let sensoryFeedback: SensoryFeedbackProviding?
    private let onLaunchDay: (HealingProgramLaunchPayload) -> Void

    /// 可选主题分类筛选（`nil` 代表全部课程）
    public var selectedCategory: HealingProgramCategory?
    /// 当前选中下钻查看详情的课程
    public var selectedProgram: HealingProgram?
    /// 全部内置结构化疗愈课程列表（含内容包扩容全量 9 套课程）
    public let programs: [HealingProgram] = BuiltInHealingProgramCatalog.expandedPrograms
    /// 各课程实时持久化档案映射
    public private(set) var recordsByProgramID: [String: ProgramEnrollmentRecord] = [:]
    /// 短时操作提示文本
    public private(set) var toastMessage: String?

    private var toastTask: Task<Void, Never>?

    /// 【业务意图】：注入疗愈计划进度服务、触觉引擎与当日启动闭环回调。
    /// 【边界条件】：启动回调允许异步带起声景并跳转计时器。
    /// 【副作用】：无初始化持久化写入，需调用 `loadRecords()`。
    public init(
        progressService: HealingProgramProgressService,
        sensoryFeedback: SensoryFeedbackProviding? = nil,
        onLaunchDay: @escaping (HealingProgramLaunchPayload) -> Void = { _ in }
    ) {
        self.progressService = progressService
        self.sensoryFeedback = sensoryFeedback
        self.onLaunchDay = onLaunchDay
    }

    // MARK: - 派生查询

    /// 过滤后的课程集合
    public var filteredPrograms: [HealingProgram] {
        guard let selectedCategory else { return programs }
        return programs.filter { $0.category == selectedCategory }
    }

    /// 获取指定课程实时完成度统计快照
    public func stats(for program: HealingProgram) -> HealingProgramStats {
        HealingProgramProgressService.computeStats(
            for: program,
            record: recordsByProgramID[program.id]
        )
    }

    /// 判断某课程是否已经加入
    public func isEnrolled(_ program: HealingProgram) -> Bool {
        recordsByProgramID[program.id] != nil
    }

    /// 判断课程某一天是否已打卡完成
    public func isDayCompleted(programID: String, dayIndex: Int) -> Bool {
        recordsByProgramID[programID]?.completedDayIndices.contains(dayIndex) ?? false
    }

    // MARK: - 用户操作命令

    /// 【业务意图】：加载全量 SwiftData 疗愈计划进度档案。
    /// 【边界条件】：仓储读取异常时不崩溃。
    /// 【副作用】：刷新 `recordsByProgramID`。
    public func loadRecords() async {
        do {
            recordsByProgramID = try await progressService.fetchRecordsByProgramID()
        } catch {
            showToast(error.localizedDescription)
        }
    }

    /// 【业务意图】：切换主题分类筛选胶囊。
    /// 【边界条件】：重复点击不触发冗余反馈。
    /// 【副作用】：更新 `selectedCategory`。
    public func selectCategory(_ category: HealingProgramCategory?) {
        guard selectedCategory != category else { return }
        selectedCategory = category
        sensoryFeedback?.trigger(.dockSwitch)
    }

    /// 【业务意图】：加入指定多日疗愈计划并立刻开始推进跟踪。
    /// 【边界条件】：已加入则静默保活。
    /// 【副作用】：持久化记录并弹出提示。
    public func enroll(in program: HealingProgram) async {
        do {
            let record = try await progressService.enroll(programID: program.id)
            recordsByProgramID[program.id] = record
            sensoryFeedback?.trigger(.sessionBoundary)
            showToast("已加入「\(program.title)」")
        } catch {
            showToast(error.localizedDescription)
        }
    }

    /// 【业务意图】：切换某一课程日打卡状态（打勾 / 取消打勾）。
    /// 【边界条件】：未加入的课程会在打卡时自动加入。
    /// 【副作用】：写入 SwiftData 仓储、触发 `.programDayCompleted` 并刷新列表状态。
    public func toggleDayCompletion(program: HealingProgram, day: HealingProgramDay) async {
        let alreadyDone = isDayCompleted(programID: program.id, dayIndex: day.dayIndex)
        do {
            if alreadyDone {
                if let updated = try await progressService.undoCheckInDay(programID: program.id, dayIndex: day.dayIndex) {
                    recordsByProgramID[program.id] = updated
                }
                sensoryFeedback?.trigger(.layerToggle)
                showToast("已取消第 \(day.dayIndex) 日打卡")
            } else {
                let updated = try await progressService.checkInDay(programID: program.id, dayIndex: day.dayIndex)
                recordsByProgramID[program.id] = updated
                sensoryFeedback?.trigger(.sessionBoundary)
                showToast("第 \(day.dayIndex) 日疗愈打卡完成")
            }
        } catch {
            showToast(error.localizedDescription)
        }
    }

    /// 【业务意图】：重置指定计划的所有进度，回到第 1 天重新起修。
    /// 【边界条件】：清理磁盘进度条目。
    /// 【副作用】：更新仓储与 UI 字典。
    public func resetProgram(_ program: HealingProgram) async {
        do {
            try await progressService.resetProgram(programID: program.id)
            recordsByProgramID.removeValue(forKey: program.id)
            sensoryFeedback?.trigger(.layerToggle)
            showToast("已重置「\(program.title)」进度")
        } catch {
            showToast(error.localizedDescription)
        }
    }

    /// 【业务意图】：一键启动指定课程日的声景编排与专注/睡眠计时器，并在点击前确保课程已入驻建档。
    /// 【边界条件】：将当日推荐声层与混响封装为 `HealingProgramLaunchPayload` 透传给专注计时协调器。
    /// 【副作用】：持久化入驻态并触发启动回调。
    public func launchDay(program: HealingProgram, day: HealingProgramDay) async {
        if !isEnrolled(program) {
            if let record = try? await progressService.enroll(programID: program.id) {
                recordsByProgramID[program.id] = record
            }
        }
        sensoryFeedback?.trigger(.sessionBoundary)
        let payload = HealingProgramLaunchPayload(
            programID: program.id,
            programTitle: program.title,
            day: day
        )
        onLaunchDay(payload)
    }

    private func showToast(_ text: String) {
        toastTask?.cancel()
        toastMessage = text
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.2))
            guard !Task.isCancelled else { return }
            self?.toastMessage = nil
        }
    }
}
