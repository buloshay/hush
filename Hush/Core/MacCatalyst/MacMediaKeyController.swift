import Foundation
#if canImport(MediaPlayer)
import MediaPlayer
#endif

/// 【职责说明】：统一描述外部硬件媒体键事件（macOS 键盘 F7 上一曲 / F8 播放暂停 / F9 下一曲，以及耳机线控/锁屏控制中心指令）。
/// 【设计模式】：领域命令值枚举（Media Key Command Event）。
/// 【设计原则】：遵循单一职责原则(SRP)与零系统框架耦合可测性原则。
public enum MediaRemoteCommandEvent: String, CaseIterable, Equatable, Sendable {
    case play
    case pause
    case togglePlayPause
    case nextTrack
    case previousTrack
    case stop
}

/// 【职责说明】：同步到 macOS 控制中心（Now Playing）与系统菜单条的现正播放曲目元数据快照。
/// 【设计模式】：不可变值对象（Now Playing Metadata DTO）。
/// 【设计原则】：遵循单一职责原则(SRP)与 `Sendable`。
public struct MediaRemoteNowPlayingMetadata: Equatable, Sendable {
    public let title: String
    public let artistOrSubtitle: String
    public let isPlaying: Bool
    public let playbackRate: Double

    public init(
        title: String,
        artistOrSubtitle: String,
        isPlaying: Bool
    ) {
        self.title = title
        self.artistOrSubtitle = artistOrSubtitle
        self.isPlaying = isPlaying
        self.playbackRate = isPlaying ? 1.0 : 0.0
    }
}

/// 【职责说明】：纯粹、可单测的媒体键路由器，将硬件按键事件映射为标准的 `HushAppCommand` 动作或控制响应。
/// 【设计模式】：纯函数事件路由器（Stateless Event Router）。
/// 【设计原则】：遵循单一职责原则(SRP)与开闭原则(OCP)。
public enum MediaRemoteEventRouter: Sendable {
    /// 【业务意图】：将硬件媒体键事件精准映射至全局快捷键命令枚举（根据当前是否正在播放区分 `.play` 与 `.pause` 幂等语义）。
    /// 【边界条件】：重复按下 `.play` 但已在播放时忽略（返回 `nil`），避免产生误暂停；反之已在待机时按下 `.pause` 亦安全忽略。
    /// 【副作用】：纯映射计算，无副作用。
    public static func mapEventToCommand(
        _ event: MediaRemoteCommandEvent,
        isCurrentlyPlaying: Bool
    ) -> HushAppCommand? {
        switch event {
        case .play:
            return isCurrentlyPlaying ? nil : .togglePlayback
        case .pause:
            return isCurrentlyPlaying ? .togglePlayback : nil
        case .togglePlayPause:
            return .togglePlayback
        case .nextTrack:
            return .nextSoundscape
        case .previousTrack:
            return .previousSoundscape
        case .stop:
            return isCurrentlyPlaying ? .stopPlayback : nil
        }
    }
}

/// 【职责说明】：原生对接 `MPRemoteCommandCenter` 与 `MPNowPlayingInfoCenter`，在 macOS（含外接键盘媒体键）及 iOS 控制中心响应播放/暂停/切声景指令。
/// 【设计模式】：系统媒体中心适配器（MediaPlayer Remote Control Adapter）。
/// 【设计原则】：遵循单一职责原则(SRP)与显式状态协调原则。
@MainActor
public final class HushMediaRemoteController {
    private let dispatcher: HushCommandDispatcher
    private var isCurrentlyPlayingProvider: () -> Bool = { false }
    private var hasRegisteredCommands: Bool = false

    public init(dispatcher: HushCommandDispatcher) {
        self.dispatcher = dispatcher
    }

    /// 【业务意图】：注册系统硬件媒体键监听回调，并将实时播放状态判定闭包接入路由器。
    /// 【边界条件】：多次调用保持幂等，避免重复挂接多个 Target。
    /// 【副作用】：激活 `MPRemoteCommandCenter.shared()` 上 6 个媒体命令句柄。
    public func registerIfNeeded(isPlayingProvider: @escaping @MainActor () -> Bool) {
        self.isCurrentlyPlayingProvider = isPlayingProvider
        guard !hasRegisteredCommands else { return }
        hasRegisteredCommands = true

        #if canImport(MediaPlayer)
        let center = MPRemoteCommandCenter.shared()

        center.playCommand.isEnabled = true
        center.playCommand.addTarget { [weak self] _ in
            self?.handleSystemEvent(.play)
            return .success
        }

        center.pauseCommand.isEnabled = true
        center.pauseCommand.addTarget { [weak self] _ in
            self?.handleSystemEvent(.pause)
            return .success
        }

        center.togglePlayPauseCommand.isEnabled = true
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            self?.handleSystemEvent(.togglePlayPause)
            return .success
        }

        center.nextTrackCommand.isEnabled = true
        center.nextTrackCommand.addTarget { [weak self] _ in
            self?.handleSystemEvent(.nextTrack)
            return .success
        }

        center.previousTrackCommand.isEnabled = true
        center.previousTrackCommand.addTarget { [weak self] _ in
            self?.handleSystemEvent(.previousTrack)
            return .success
        }

        center.stopCommand.isEnabled = true
        center.stopCommand.addTarget { [weak self] _ in
            self?.handleSystemEvent(.stop)
            return .success
        }
        #endif
    }

    /// 【业务意图】：同步最新活跃声景名称、副标题与播控倍速至 macOS 控制中心 Now Playing 卡片。
    /// 【边界条件】：任何线程状态安全写回主线程系统中心。
    /// 【副作用】：更新 `MPNowPlayingInfoCenter.default().nowPlayingInfo`。
    public func updateNowPlaying(_ metadata: MediaRemoteNowPlayingMetadata) {
        #if canImport(MediaPlayer)
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: metadata.title,
            MPMediaItemPropertyArtist: metadata.artistOrSubtitle,
            MPMediaItemPropertyAlbumTitle: "Hush · Sonic Sanctuary",
            MPNowPlayingInfoPropertyPlaybackRate: metadata.playbackRate,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: 0.0
        ]
        #endif
    }

    private func handleSystemEvent(_ event: MediaRemoteCommandEvent) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            let playing = self.isCurrentlyPlayingProvider()
            if let mapped = MediaRemoteEventRouter.mapEventToCommand(event, isCurrentlyPlaying: playing) {
                _ = await self.dispatcher.dispatch(mapped)
            }
        }
    }
}
