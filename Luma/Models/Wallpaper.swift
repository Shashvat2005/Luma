import Foundation
import SwiftData

@Model
final class Wallpaper {
    @Attribute(.unique) var id: UUID
    var title: String
    var added: Date
    var lastUsed: Date?
    var favourite: Bool
    var digest: String
    var metadata: VideoMetadata
    @Attribute(.externalStorage) var thumbnail: Data
    var ext: String
    var bookmark: Data?
    var sample: String?

    init(_ item: LibraryItem) {
        id = item.id
        title = item.title
        added = .now
        favourite = false
        metadata = item.metadata
        thumbnail = item.thumbnail
        digest = item.digest
        ext = item.ext
        bookmark = item.bookmark
        sample = item.sample
    }
}

@Model
final class Playlist {
    @Attribute(.unique) var id: UUID
    var title: String
    var members: [UUID]
    var minutes: Int
    var shuffle: Bool
    var dayNight: Bool

    init(title: String, members: [UUID] = []) {
        id = UUID()
        self.title = title
        self.members = members
        minutes = 30
        shuffle = false
        dayNight = false
    }
}

nonisolated struct Preferences: Codable, Equatable {
    var menuBar = true
    var scaling = Scaling.fill
    var mode = PerformanceMode.balanced
    var speed = 1.0
    var fade = true
    var pauseLowPower = true
    var pauseBattery = false
    var batteryLimit = 15
    var pauseCovered = false
    var appearance = "system"
    var referenceFiles = false
    var experiment = false
    // Match the physically verified short-clip profile for new installations.
    // Decoding saved preferences preserves an existing opt-out.
    var extendLock = true
    var lockMinimumDuration: Double { extendLock ? 180 : 0 }
    var paused = false
    var displays: [String: DisplayConfiguration] = [:]
    var rotation: UUID?
    var nextChange: Date?

    static let key = "luma.preferences.v1"
    static func load(_ defaults: UserDefaults = .standard) throws -> Preferences {
        guard let value = defaults.data(forKey: key) else { return Preferences() }
        return try JSONDecoder().decode(Preferences.self, from: value)
    }

    func save(_ defaults: UserDefaults = .standard) throws {
        defaults.set(try JSONEncoder().encode(self), forKey: Self.key)
    }
}
