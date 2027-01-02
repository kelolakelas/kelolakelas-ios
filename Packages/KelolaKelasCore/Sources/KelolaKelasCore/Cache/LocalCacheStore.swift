import Foundation

public protocol LocalCacheStoreProtocol: Sendable {
    func get(_ key: String) async -> Data?
    func set(_ key: String, value: Data) async
    func remove(_ key: String) async
    func clearAll() async
}

public actor InMemoryLocalCacheStore: LocalCacheStoreProtocol {
    private var storage: [String: Data] = [:]

    public init() {}

    public func get(_ key: String) -> Data? { storage[key] }
    public func set(_ key: String, value: Data) { storage[key] = value }
    public func remove(_ key: String) { storage.removeValue(forKey: key) }
    public func clearAll() { storage.removeAll() }
}

public actor FileLocalCacheStore: LocalCacheStoreProtocol {
    private let directory: URL

    public init(directory: URL? = nil) {
        if let directory {
            self.directory = directory
        } else {
            let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSTemporaryDirectory())
            self.directory = base.appendingPathComponent("kelolakelas_cache", isDirectory: true)
        }
        try? FileManager.default.createDirectory(at: self.directory, withIntermediateDirectories: true)
    }

    private func fileURL(for key: String) -> URL {
        let safe = key.map { ($0.isLetter || $0.isNumber || $0 == "." || $0 == "-" || $0 == "_") ? $0 : "_" }
        return directory.appendingPathComponent(String(safe) + ".json")
    }

    public func get(_ key: String) -> Data? {
        try? Data(contentsOf: fileURL(for: key))
    }

    public func set(_ key: String, value: Data) {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? value.write(to: fileURL(for: key), options: .atomic)
    }

    public func remove(_ key: String) {
        try? FileManager.default.removeItem(at: fileURL(for: key))
    }

    public func clearAll() {
        let fm = FileManager.default
        guard let urls = try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) else { return }
        for url in urls {
            try? fm.removeItem(at: url)
        }
    }
}
