import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// 【职责说明】：根据当前声景、播放状态、专注/伴眠倒计时及界面主题/语言，生成符合 macOS 人机规范的动态窗口标题与副标题。
/// 【设计模式】：纯函数格式化器（Window Title Formatter）。
/// 【设计原则】：遵循单一职责原则(SRP)与零 AppKit 耦合可测性原则。
public struct MacWindowTitleSnapshot: Equatable, Sendable {
    public let title: String
    public let subtitle: String
    public let representativeSymbolName: String

    public init(title: String, subtitle: String, representativeSymbolName: String) {
        self.title = title
        self.subtitle = subtitle
        self.representativeSymbolName = representativeSymbolName
    }
}

public enum MacWindowTitleFormatter: Sendable {
    /// 【业务意图】：计算窗口标题栏主标题与副标题（例如播放中展示当前声景名称与剩余定时，待机时展示活跃工作区）。
    /// 【边界条件】：自动适配中英文界面；倒计时文案精简清晰避免在窄窗截断。
    /// 【副作用】：纯计算，无副作用。
    public static func format(
        soundscapeTitle: String,
        isPlaying: Bool,
        activeLayerCount: Int,
        focusRemainingText: String?,
        sleepRemainingText: String?,
        destination: IPadWorkspaceDestination,
        language: HushAppLanguage
    ) -> MacWindowTitleSnapshot {
        let isEn = language.effectiveLanguage() == .en
        let trimmedSound = soundscapeTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let soundLabel = trimmedSound.isEmpty ? (isEn ? "Free Mix" : "自由混音") : trimmedSound

        if let focusText = focusRemainingText, !focusText.isEmpty {
            return MacWindowTitleSnapshot(
                title: isEn ? "Hush · Focus \(focusText)" : "Hush · 专注 \(focusText)",
                subtitle: isPlaying ? soundLabel : (isEn ? "Focus Paused" : "专注已暂停"),
                representativeSymbolName: "timer"
            )
        }

        if let sleepText = sleepRemainingText, !sleepText.isEmpty {
            return MacWindowTitleSnapshot(
                title: isEn ? "Hush · Sleep \(sleepText)" : "Hush · 助眠 \(sleepText)",
                subtitle: soundLabel,
                representativeSymbolName: "moon.stars.fill"
            )
        }

        if isPlaying {
            let sub = isEn
                ? "\(soundLabel) · \(activeLayerCount) Active Layers"
                : "\(soundLabel) · \(activeLayerCount) 路声层正在播放"
            return MacWindowTitleSnapshot(
                title: soundLabel,
                subtitle: sub,
                representativeSymbolName: "waveform"
            )
        }

        let destTitle = destinationDisplayTitle(destination, isEn: isEn)
        return MacWindowTitleSnapshot(
            title: isEn ? "Hush · Sonic Sanctuary" : "Hush · 声屿",
            subtitle: destTitle,
            representativeSymbolName: destination.symbolName
        )
    }

    private static func destinationDisplayTitle(_ dest: IPadWorkspaceDestination, isEn: Bool) -> String {
        guard isEn else { return dest.title }
        switch dest {
        case .studio: return "Soundscape Studio"
        case .explore: return "Explore Sanctuary"
        case .stories: return "Bedtime Stories & Guides"
        case .focus: return "Focus & Slumber"
        case .profile: return "Statistics & Archive"
        case .visualizer: return "Full-Screen Visualizer"
        case .compareAB: return "A/B Mix Compare"
        case .metronome: return "Metronome & Rhythm Lab"
        case .radio: return "Daily Mix Radio"
        case .soundBath: return "Sound Bath & Tuning Healing"
        case .soundscapeMarket: return "Co-Creation Market"
        case .focusGrowth: return "Focus Score & Growth"
        case .seasonal: return "Seasonal Showcase"
        case .yearInReview: return "Year in Review"
        case .helpCenter: return "Help Center"
        case .soundDesign: return "Sound Design Lab"
        case .achievements: return "Achievement Vault"
        case .themeCenter: return "Theme Center"
        case .settings: return "Preferences"
        case .shortcuts: return "Keyboard Shortcuts"
        }
    }
}

/// 【职责说明】：将 SwiftUI 窗口标题、副标题、最小尺寸与 Mac Catalyst 原生标题栏风格（浅/深色外观同步与标题可见性）绑定到当前根窗口。
/// 【设计模式】：视图修饰器（Window Chrome ViewModifier）。
/// 【设计原则】：遵循单一职责原则(SRP)与 iOS 零侵入原则。
public struct HushMacWindowChromeModifier: ViewModifier {
    private let titleSnapshot: MacWindowTitleSnapshot
    private let theme: HushTheme

    public init(titleSnapshot: MacWindowTitleSnapshot, theme: HushTheme) {
        self.titleSnapshot = titleSnapshot
        self.theme = theme
    }

    public func body(content: Content) -> some View {
        content
            .navigationTitle(titleSnapshot.title)
        #if targetEnvironment(macCatalyst)
            .background(
                MacCatalystWindowBridgeView(
                    title: titleSnapshot.title,
                    subtitle: titleSnapshot.subtitle,
                    colorScheme: theme.preferredColorScheme
                )
                .frame(width: 0, height: 0)
            )
        #endif
    }
}

#if targetEnvironment(macCatalyst)
private struct MacCatalystWindowBridgeView: UIViewRepresentable {
    let title: String
    let subtitle: String
    let colorScheme: ColorScheme

    func makeUIView(context: Context) -> UIView {
        let view = UIView(frame: .zero)
        view.isHidden = true
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        DispatchQueue.main.async {
            guard let window = uiView.window,
                  let scene = window.windowScene else { return }

            scene.title = title
            scene.subtitle = subtitle
            scene.sizeRestrictions?.minimumSize = CGSize(width: 760, height: 600)

            if let titlebar = scene.titlebar {
                titlebar.titleVisibility = .visible
                titlebar.toolbarStyle = .unified
            }

            window.overrideUserInterfaceStyle = (colorScheme == .light) ? .light : .dark
        }
    }
}
#endif

public extension View {
    /// 【业务意图】：挂载 Mac Catalyst 窗口标题栏标题、副标题、最小尺寸约束与主题深浅适配。
    /// 【边界条件】：在 iPhone / iPad 上仅设置安全无害的 `.navigationTitle`，保持三端零回退。
    /// 【副作用】：配置宿主 `UIWindowScene.titlebar` 与外观风格。
    func hushMacWindowChrome(
        titleSnapshot: MacWindowTitleSnapshot,
        theme: HushTheme
    ) -> some View {
        modifier(HushMacWindowChromeModifier(titleSnapshot: titleSnapshot, theme: theme))
    }
}
