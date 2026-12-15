import Foundation

/// 【职责说明】：统一定义「Hush · 声屿」领域层与基础设施层的可预期错误类型，供 UI 友好提示与日志审计。
/// 【设计模式】：领域错误枚举（Domain Error），屏蔽底层框架异常细节。
/// 【设计原则】：遵循依赖倒置原则(DIP)与里氏替换原则(LSP)，所有仓储与引擎实现均应映射为此统一错误契约。
public enum HushError: Error, LocalizedError, Sendable, Equatable {
    /// 持久化读取或写入失败
    case persistenceFailure(String)
    /// 请求的目标实体不存在
    case entityNotFound(String)
    /// 传入的声学或计时参数越界
    case invalidParameter(String)
    /// 音频引擎尚未就绪或处于异常状态
    case audioEngineUnavailable(String)

    /// 【业务意图】：为上层展示或调试输出可读的简体中文错误说明。
    /// 【边界条件】：覆盖所有错误枚举分支。
    /// 【副作用】：纯计算属性，无副作用。
    public var errorDescription: String? {
        switch self {
        case .persistenceFailure(let detail):
            return "本地数据读写失败：\(detail)"
        case .entityNotFound(let identifier):
            return "未找到对应记录：\(identifier)"
        case .invalidParameter(let detail):
            return "参数校验未通过：\(detail)"
        case .audioEngineUnavailable(let detail):
            return "音频引擎暂不可用：\(detail)"
        }
    }
}
