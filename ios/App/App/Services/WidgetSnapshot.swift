// WidgetSnapshot.swift The week the Home Screen widget shows: written by the
// app into the shared App Group, read by the widget. Shared by both targets.

import Foundation

struct WidgetSnapshot: Codable {
    struct Item: Codable {
        let name: String
        let meal: Bool
        /// "Ready", "2 swaps": the verdict as the app words it.
        let verdict: String
        let ready: Bool
        /// A thumbnail in the shared folder, when there is a photo.
        let image: String?
    }

    struct Day: Codable {
        let date: Date
        let items: [Item]
    }

    let childName: String
    let premium: Bool
    let days: [Day]

    static let group = "group.ca.nummly.app"

    /// Nil when the App Group is not in the signing profile.
    static var directory: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?
            .appendingPathComponent("Widget", isDirectory: true)
    }

    static func load() -> WidgetSnapshot? {
        guard let url = directory?.appendingPathComponent("snapshot.json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }

    func write() {
        guard let dir = Self.directory, let data = try? JSONEncoder().encode(self) else { return }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? data.write(to: dir.appendingPathComponent("snapshot.json"), options: .atomic)
    }
}
