import Foundation
import Observation

/// 【职责说明】：标识手表「声景速播」页面的输出模式（手表本机程序化发声 / 遥控 iPhone 主音轨）。
/// 【设计模式】：模式枚举（Playback Target Mode）。
/// 【设计原则】：遵循单一职责原则(SRP)。
public enum WatchPlaybackTarget: String, CaseIterable, Identifiable, Sendable {
    /// 手表本机通过 `AVAudioEngine` 独立向扬声器或 AirPods 合成发声
    case watchLocal
    /// 经由 `WatchConnectivity` 遥控 iPhone 主应用切换与播放混音
    case phoneRemote

    public var id: String { rawValue }
}

/// 【职责说明】：watchOS「声景速播」模块视图模型，统筹内置与手机收藏声景目录、本机声层独立开关、音量表冠控制与双端遥控同步。
/// 【设计模式】：MVVM 视图模型（ViewModel）+ 策略分发器。
/// 【设计原则】：遵循单一职责原则(SRP)与依赖倒置原则(DIP)。
@MainActor
@Observable
public final class WatchSoundscapeViewModel {
    private let audioEngine: WatchAudioEngineProtocol
    private let sessionStore: WatchLocalSessionStore
    private let connectivity: WatchConnectivityCoordinator
    private let haptics: WatchHapticProviding
    private let languageManager: WatchLanguageManager

    /// 当前发声输出模式（默认本机独立发声，确保无手机同样完整体验）
    public var playbackTarget: WatchPlaybackTarget = .watchLocal
    /// 当前选中预览的声景详情对象
    public var selectedSoundscape: WatchSoundscapePresetDTO

    /// 【业务意图】：组装手表声景速播视图模型。
    /// 【边界条件】：冷启动默认定位第一个可用声景（通常为「深林雨夜」或从 iPhone 同步的置顶收藏）。
    /// 【副作用】：初始化本地状态。
    public init(
        audioEngine: WatchAudioEngineProtocol,
        sessionStore: WatchLocalSessionStore,
        connectivity: WatchConnectivityCoordinator,
        haptics: WatchHapticProviding,
        languageManager: WatchLanguageManager
    ) {
        self.audioEngine = audioEngine
        self.sessionStore = sessionStore
        self.connectivity = connectivity
        self.haptics = haptics
        self.languageManager = languageManager
        self.selectedSoundscape = sessionStore.soundscapes.first ?? WatchSoundscapeCatalog.builtInPresets[0]
    }

    /// 按「收藏优先」归类排列的完整声景列表
    public var favoriteSoundscapes: [WatchSoundscapePresetDTO] {
        sessionStore.soundscapes.filter(\.isFavorite)
    }

    /// 非收藏的其他精选与手机同步声景
    public var curatedSoundscapes: [WatchSoundscapePresetDTO] {
        sessionStore.soundscapes.filter { !$0.isFavorite }
    }

    /// 当前选定目标（手表本机或手机遥控）是否处于播放态
    public var isCurrentlyPlayingTarget: Bool {
        switch playbackTarget {
        case .watchLocal: return audioEngine.isPlaying
        case .phoneRemote: return connectivity.isPhonePlaying
        }
    }

    /// 当前活跃主音量（0.0 ~ 1.0）
    public var activeMasterVolume: Double {
        switch playbackTarget {
        case .watchLocal: return audioEngine.masterVolume
        case .phoneRemote: return connectivity.phoneMasterVolume
        }
    }

    /// 当前加载在本机音频引擎的声层列表
    public var watchLayers: [WatchSoundscapeLayerPreset] {
        audioEngine.currentLayers
    }

    /// 切换音频播放目标（手表扬声器/耳机 或 iPhone 遥控）
    public func switchTarget(_ target: WatchPlaybackTarget) {
        guard playbackTarget != target else { return }
        playbackTarget = target
        haptics.play(.crownDetent)
    }

    /// 【业务意图】：点选声景卡片时，根据当前目标立即在手表本机合成出声或向手机下发切歌并播指令。
    /// 【边界条件】：若点选正在发声的本机声景则切换播放/停止。
    /// 【副作用】：控制本机引擎或发送跨设备指令并刷新表盘快照。
    public func selectAndPlay(_ soundscape: WatchSoundscapePresetDTO) async {
        selectedSoundscape = soundscape
        haptics.play(.focusStarted)

        switch playbackTarget {
        case .watchLocal:
            if audioEngine.activeSoundscapeID == soundscape.id && audioEngine.isPlaying {
                await audioEngine.stopPlayback()
            } else {
                await audioEngine.loadSoundscape(soundscape, autoPlay: true)
            }
            publishComplication(soundscape: soundscape)

        case .phoneRemote:
            let name = soundscape.localizedName(isEnglish: languageManager.isEnglish)
            await connectivity.sendCommand(.playSoundscape(id: soundscape.id, name: name))
            publishComplication(soundscape: soundscape)
        }
    }

    /// 切换当前主输出播放/停止
    public func toggleMasterPlayback() async {
        haptics.play(.crownDetent)
        switch playbackTarget {
        case .watchLocal:
            if audioEngine.isPlaying {
                await audioEngine.stopPlayback()
            } else {
                if audioEngine.activeSoundscapeID != selectedSoundscape.id {
                    await audioEngine.loadSoundscape(selectedSoundscape, autoPlay: true)
                } else {
                    await audioEngine.startPlayback()
                }
            }
            publishComplication(soundscape: selectedSoundscape)

        case .phoneRemote:
            await connectivity.sendCommand(.togglePhonePlayback)
        }
    }

    /// 在手表本机实时开关某一条环境声层
    public func toggleWatchLayer(id: UUID) async {
        haptics.play(.crownDetent)
        if audioEngine.activeSoundscapeID != selectedSoundscape.id {
            await audioEngine.loadSoundscape(selectedSoundscape, autoPlay: false)
        }
        audioEngine.toggleLayer(id: id)
    }

    /// 响应数字表冠微调主音量（手表即时生效 / 手机节流透传）
    public func adjustMasterVolume(_ nextVolume: Double) async {
        let clamped = min(1.0, max(0.0, nextVolume))
        switch playbackTarget {
        case .watchLocal:
            audioEngine.setMasterVolume(clamped)
        case .phoneRemote:
            await connectivity.sendCommand(.setPhoneMasterVolume(clamped), queueIfOffline: false)
        }
    }

    private func publishComplication(soundscape: WatchSoundscapePresetDTO) {
        let title = soundscape.localizedName(isEnglish: languageManager.isEnglish)
        sessionStore.publishComplicationState(
            activeSoundscapeName: title,
            isAudioPlaying: isCurrentlyPlayingTarget,
            activeTimerPhase: connectivity.mirroredPhoneSession?.phase ?? .idle,
            activeTimerEndDate: connectivity.mirroredPhoneSession?.targetEndDate,
            preferredLanguageCode: languageManager.selectedLanguage.rawValue,
            reloadWidgets: true
        )
    }
}
