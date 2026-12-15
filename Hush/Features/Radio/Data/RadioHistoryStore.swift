import Foundation

/// 【职责说明】：抽象电台收听历史与收藏手动电台的轻量持久化读写契约。
/// 【设计模式】：仓储端口协议（Repository Port Protocol）。
/// 【设计原则】：遵循依赖倒置原则(DIP)与里氏替换原则(LSP)。
public protocol RadioHistoryStoring: Sendable {
    func loadHistory() -> [RadioListeningRecord]
    func appendHistory(_ record: RadioListeningRecord)
    func loadSavedStations() -> [SavedRadioStation]
    func saveStation(_ station: SavedRadioStation)
    func removeStation(id: UUID)
}

/// 【职责说明】：基于 `UserDefaults`（隔离 Suite 支持单测）的线程安全电台收听档案与收藏电台仓储实现。
/// 【设计模式】：持久化适配器（Persistence Adapter）。
/// 【设计原则】：遵循单一职责原则(SRP)与 `Sendable`。
public final class UserDefaultsRadioHistoryStore: RadioHistoryStoring, @unchecked Sendable {
    private let suiteName: String?
    private let historyKey = "com.hush.radio.listening_history.v1"
    private let stationsKey = "com.hush.radio.saved_stations.v1"
    private let lock = NSLock()

    public init(suiteName: String? = nil) {
        self.suiteName = suiteName
    }

    private var defaults: UserDefaults {
        if let suiteName, let custom = UserDefaults(suiteName: suiteName) {
            return custom
        }
        return .standard
    }

    public func loadHistory() -> [RadioListeningRecord] {
        lock.withLock {
            guard let data = defaults.data(forKey: historyKey) else { return [] }
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return (try? decoder.decode([RadioListeningRecord].self, from: data)) ?? []
        }
    }

    public func appendHistory(_ record: RadioListeningRecord) {
        lock.withLock {
            var current: [RadioListeningRecord] = []
            if let data = defaults.data(forKey: historyKey) {
                let decoder = JSONDecoder()
                decoder.dateDecodingStrategy = .iso8601
                current = (try? decoder.decode([RadioListeningRecord].self, from: data)) ?? []
            }
            current.insert(record, at: 0)
            if current.count > 120 {
                current = Array(current.prefix(120))
            }
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            if let encoded = try? encoder.encode(current) {
                defaults.set(encoded, forKey: historyKey)
            }
        }
    }

    public func loadSavedStations() -> [SavedRadioStation] {
        lock.withLock {
            guard let data = defaults.data(forKey: stationsKey) else { return [] }
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return (try? decoder.decode([SavedRadioStation].self, from: data)) ?? []
        }
    }

    public func saveStation(_ station: SavedRadioStation) {
        lock.withLock {
            var current: [SavedRadioStation] = []
            if let data = defaults.data(forKey: stationsKey) {
                let decoder = JSONDecoder()
                decoder.dateDecodingStrategy = .iso8601
                current = (try? decoder.decode([SavedRadioStation].self, from: data)) ?? []
            }
            current.removeAll { $0.id == station.id }
            current.insert(station, at: 0)
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            if let encoded = try? encoder.encode(current) {
                defaults.set(encoded, forKey: stationsKey)
            }
        }
    }

    public func removeStation(id: UUID) {
        lock.withLock {
            guard let data = defaults.data(forKey: stationsKey) else { return }
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            var current = (try? decoder.decode([SavedRadioStation].self, from: data)) ?? []
            current.removeAll { $0.id == id }
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            if let encoded = try? encoder.encode(current) {
                defaults.set(encoded, forKey: stationsKey)
            }
        }
    }
}
