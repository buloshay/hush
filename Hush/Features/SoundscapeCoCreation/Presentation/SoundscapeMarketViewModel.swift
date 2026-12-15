import Foundation
import Observation

/// 【职责说明】：统筹「声景共创市场」的策展合集浏览、三路排序/多维过滤、实时声场试听、一键收藏/导入、Remix 派生及分享码弹层。
/// 【设计模式】：MVVM 视图模型（ViewModel）+ 依赖注入。
/// 【设计原则】：遵循单一职责原则(SRP)与依赖倒置原则(DIP)。
@MainActor
@Observable
public final class SoundscapeMarketViewModel {
    private let libraryService: SoundscapeLibraryManaging
    private let audioEngine: AudioEngineControlling
    private let synthesizerRegistry: SoundSynthesizerRegistry
    private let preferencesRepository: PreferencesRepository
    private let favoritesStore: SoundscapeMarketFavoritesStoring
    private let sensoryFeedback: SensoryFeedbackProviding?
    private let onActivateSoundscape: ((Soundscape, Bool) async -> Void)?
    private let onRequestRemix: ((Soundscape) async -> Void)?

    public var selectedCategory: SoundscapeMarketCategory = .all
    public var selectedCollectionID: String?
    public var selectedSoundKind: SoundKind?
    public var sortOrder: SoundscapeMarketSortOrder = .popular
    public var searchQuery: String = ""
    public var favoritesOnly: Bool = false

    public private(set) var favoriteIDs: Set<UUID>
    public private(set) var importedIDs: Set<UUID>
    public private(set) var auditioningListingID: UUID?
    public private(set) var toastMessage: String?

    public var activeShareViewModel: SoundscapeShareSheetViewModel?
    public var activeImportViewModel: SoundscapeImportSheetViewModel?

    private var toastTask: Task<Void, Never>?

    /// 全量策展合集
    public var collections: [SoundscapeMarketCollection] {
        SoundscapeMarketCatalog.curatedCollections
    }

    /// 过滤并排序后的声景市场实时清单
    public var filteredListings: [SoundscapeMarketListing] {
        SoundscapeMarketCatalog.filterAndSort(
            category: selectedCategory,
            collectionID: selectedCollectionID,
            requiredSoundKind: selectedSoundKind,
            searchQuery: searchQuery,
            favoritesOnly: favoritesOnly,
            favoriteIDs: favoriteIDs,
            sortOrder: sortOrder
        )
    }

    /// 【业务意图】：构建声景共创市场视图模型。
    /// 【边界条件】：无任何网络请求，全部基于内置策展目录与本地 `UserDefaults`/SwiftData 闭环。
    /// 【副作用】：初始化载入本地收藏集与已导入记录。
    public init(
        libraryService: SoundscapeLibraryManaging,
        audioEngine: AudioEngineControlling,
        synthesizerRegistry: SoundSynthesizerRegistry = SoundSynthesizerRegistry(),
        preferencesRepository: PreferencesRepository,
        favoritesStore: SoundscapeMarketFavoritesStoring = UserDefaultsSoundscapeMarketFavoritesStore(),
        sensoryFeedback: SensoryFeedbackProviding? = nil,
        onActivateSoundscape: ((Soundscape, Bool) async -> Void)? = nil,
        onRequestRemix: ((Soundscape) async -> Void)? = nil
    ) {
        self.libraryService = libraryService
        self.audioEngine = audioEngine
        self.synthesizerRegistry = synthesizerRegistry
        self.preferencesRepository = preferencesRepository
        self.favoritesStore = favoritesStore
        self.sensoryFeedback = sensoryFeedback
        self.onActivateSoundscape = onActivateSoundscape
        self.onRequestRemix = onRequestRemix
        self.favoriteIDs = favoritesStore.favoriteListingIDs()
        self.importedIDs = favoritesStore.importedListingIDs()
    }

    public func isFavorite(_ listing: SoundscapeMarketListing) -> Bool {
        favoriteIDs.contains(listing.id)
    }

    public func isImported(_ listing: SoundscapeMarketListing) -> Bool {
        importedIDs.contains(listing.id)
    }

    public func toggleCollectionSelection(_ collectionID: String) {
        sensoryFeedback?.trigger(.layerToggle)
        if selectedCollectionID == collectionID {
            selectedCollectionID = nil
        } else {
            selectedCollectionID = collectionID
        }
    }

    public func toggleFavorite(_ listing: SoundscapeMarketListing, isEnglish: Bool) {
        let nowFav = favoritesStore.toggleFavorite(listingID: listing.id)
        favoriteIDs = favoritesStore.favoriteListingIDs()
        sensoryFeedback?.trigger(.layerToggle)
        showToast(
            nowFav
                ? (isEnglish ? "Saved to Market Favorites" : "已收藏到市场清单")
                : (isEnglish ? "Removed from Favorites" : "已取消市场收藏")
        )
    }

    /// 一键试听市场中的声景配方（立即调用主音频引擎实时合成发声）
    public func toggleAudition(_ listing: SoundscapeMarketListing, isEnglish: Bool) async {
        let currentState = await audioEngine.currentSnapshot().state
        if auditioningListingID == listing.id && currentState == .playing {
            await audioEngine.pause()
            auditioningListingID = nil
            return
        }

        auditioningListingID = listing.id
        let soundscape = listing.asSoundscape(isEnglish: isEnglish)
        await audioEngine.setReverbConfig(soundscape.resolvedReverbConfig)
        await audioEngine.applyLayers(soundscape.layers)
        try? await audioEngine.start()
        sensoryFeedback?.trigger(.sessionBoundary)
        showToast(isEnglish ? "Auditioning “\(soundscape.name)”" : "正在实时试听「\(soundscape.name)」")
    }

    /// 一键导入市场配方进入本地声景库并可选立即生效
    public func importListing(_ listing: SoundscapeMarketListing, autoPlay: Bool, isEnglish: Bool) async {
        let existing = (try? await libraryService.fetchAllSoundscapes()) ?? []
        let incoming = listing.asSoundscape(isEnglish: isEnglish)
        let resolution = SoundscapeImportConflictResolver.resolve(
            incoming: incoming,
            existingSoundscapes: existing,
            strategy: .overwriteExisting
        )
        do {
            let saved = try await libraryService.saveImportedSoundscape(resolution.resolvedSoundscape)
            favoritesStore.markImported(listingID: listing.id)
            importedIDs = favoritesStore.importedListingIDs()
            sensoryFeedback?.trigger(.sessionBoundary)
            await onActivateSoundscape?(saved, autoPlay)
            showToast(isEnglish ? "Imported “\(saved.name)”" : "已导入声景「\(saved.name)」")
        } catch {
            showToast(error.localizedDescription)
        }
    }

    /// 将市场作品「复制为我的」并保留原作者署名轨迹，跳入工作室自由编辑
    public func remixListing(_ listing: SoundscapeMarketListing, isEnglish: Bool) async {
        let prefs = preferencesRepository.load()
        let alias = prefs.creatorAlias ?? favoritesStore.loadCreatorAlias()
        let remixed = SoundscapeImportConflictResolver.makeRemix(
            from: listing.asSoundscape(isEnglish: isEnglish),
            sourceCreatorAlias: listing.creatorAlias,
            remixerAlias: alias
        )
        do {
            let saved = try await libraryService.saveImportedSoundscape(remixed)
            favoritesStore.markImported(listingID: listing.id)
            importedIDs = favoritesStore.importedListingIDs()
            sensoryFeedback?.trigger(.sessionBoundary)
            await onRequestRemix?(saved)
            showToast(isEnglish ? "Remixed to Studio with attribution" : "已生成保留署名的我的 Remix")
        } catch {
            showToast(error.localizedDescription)
        }
    }

    public func openShareSheet(for listing: SoundscapeMarketListing, isEnglish: Bool) {
        let sc = listing.asSoundscape(isEnglish: isEnglish)
        activeShareViewModel = SoundscapeShareSheetViewModel(
            soundscape: sc,
            sensoryFeedback: sensoryFeedback,
            onRequestRemix: { [weak self] _ in
                await self?.remixListing(listing, isEnglish: isEnglish)
            }
        )
    }

    public func openImportSheet(isEnglish: Bool) {
        activeImportViewModel = SoundscapeImportSheetViewModel(
            libraryService: libraryService,
            preferencesRepository: preferencesRepository,
            sensoryFeedback: sensoryFeedback,
            isEnglish: isEnglish,
            onImported: { [weak self] soundscape, autoPlay in
                await self?.onActivateSoundscape?(soundscape, autoPlay)
            }
        )
    }

    public func resetFilters() {
        selectedCategory = .all
        selectedCollectionID = nil
        selectedSoundKind = nil
        searchQuery = ""
        favoritesOnly = false
    }

    private func showToast(_ text: String) {
        toastMessage = text
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.2))
            guard !Task.isCancelled else { return }
            self?.toastMessage = nil
        }
    }
}
