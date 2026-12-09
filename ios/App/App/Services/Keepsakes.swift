// Keepsakes.swift What a parent keeps for each child, on this phone only:
// the products scanned, a reaction and a note per recipe, and first tastes.

import Foundation
import Observation

/// One product as it was judged for one child, on the day it was scanned.
struct ScannedProduct: Codable, Identifiable, Sendable {
    let profileID: String
    let product: GroceryProduct
    let verdict: ProductVerdict
    let at: Date

    var id: String { profileID + ":" + product.code }
}

/// How a child took to a recipe.
enum Reaction: String, Codable, CaseIterable, Identifiable, Sendable {
    case loved, liked, notAFan

    var id: String { rawValue }

    var label: String {
        switch self {
        case .loved: return String(localized: "Loved it")
        case .liked: return String(localized: "Liked it")
        case .notAFan: return String(localized: "Not a fan")
        }
    }

    var symbol: String {
        switch self {
        case .loved: return "heart.fill"
        case .liked: return "hand.thumbsup.fill"
        case .notAFan: return "hand.thumbsdown.fill"
        }
    }
}

struct RecipeNote: Codable, Sendable {
    var reaction: Reaction?
    var text: String
    var updated: Date

    var isEmpty: Bool {
        reaction == nil && text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

/// One first taste of an allergen family, in the parent's words. A log,
/// never advice.
struct Taste: Codable, Identifiable, Sendable {
    let id: String
    let family: String
    let at: Date
    /// True when the parent noticed something.
    let noticed: Bool
    let note: String
}

@MainActor
@Observable
final class Keepsakes {
    private(set) var products: [ScannedProduct] = []
    /// Keyed "profile id:recipe id".
    private(set) var notes: [String: RecipeNote] = [:]
    /// Keyed by profile id, the latest first.
    private(set) var tastes: [String: [Taste]] = [:]

    @ObservationIgnored private let productsURL: URL
    @ObservationIgnored private let notesURL: URL
    @ObservationIgnored private let tastesURL: URL
    /* Enough for months of shopping; the oldest go first. */
    @ObservationIgnored private let maxProducts = 300
    /// Files that exist but could not be read, the phone locked: never written
    /// over until a read succeeds.
    @ObservationIgnored private var unreadable: Set<URL> = []

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("Keepsakes", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        productsURL = dir.appendingPathComponent("products.json")
        notesURL = dir.appendingPathComponent("notes.json")
        tastesURL = dir.appendingPathComponent("tastes.json")
        products = load([ScannedProduct].self, from: productsURL) ?? []
        notes = load([String: RecipeNote].self, from: notesURL) ?? [:]
        tastes = load([String: [Taste]].self, from: tastesURL) ?? [:]
    }

    /// Reads again what was closed at launch; called when the app comes to the front.
    func reloadIfNeeded() {
        guard !unreadable.isEmpty else { return }
        if unreadable.contains(productsURL), let p = load([ScannedProduct].self, from: productsURL) { products = p }
        if unreadable.contains(notesURL), let n = load([String: RecipeNote].self, from: notesURL) { notes = n }
        if unreadable.contains(tastesURL), let t = load([String: [Taste]].self, from: tastesURL) { tastes = t }
    }

    // MARK: - Products

    /// This child's products, newest first.
    func products(for profileID: String) -> [ScannedProduct] {
        products.filter { $0.profileID == profileID }.sorted { $0.at > $1.at }
    }

    /// One entry per product and child: a new scan replaces the last one.
    func keep(_ product: GroceryProduct, verdict: ProductVerdict, for profileID: String) {
        products.removeAll { $0.profileID == profileID && $0.product.code == product.code }
        products.insert(ScannedProduct(profileID: profileID, product: product, verdict: verdict, at: Date()), at: 0)
        if products.count > maxProducts { products.removeLast(products.count - maxProducts) }
        save(products, to: productsURL)
    }

    func forget(_ entry: ScannedProduct) {
        products.removeAll { $0.id == entry.id }
        save(products, to: productsURL)
    }

    // MARK: - Notes

    func note(_ recipeID: String, for profileID: String) -> RecipeNote? {
        notes[profileID + ":" + recipeID]
    }

    /// An empty note is removed rather than kept.
    func setNote(_ note: RecipeNote, recipe recipeID: String, for profileID: String) {
        notes[profileID + ":" + recipeID] = note.isEmpty ? nil : note
        save(notes, to: notesURL)
    }

    /// The recipes this child loved, the latest first.
    func loved(by profileID: String) -> [String] {
        let prefix = profileID + ":"
        return notes.filter { $0.key.hasPrefix(prefix) && $0.value.reaction == .loved }
            .sorted { $0.value.updated > $1.value.updated }
            .map { String($0.key.dropFirst(prefix.count)) }
    }

    // MARK: - First tastes

    func tastes(for profileID: String) -> [Taste] { tastes[profileID] ?? [] }

    func log(_ taste: Taste, for profileID: String) {
        tastes[profileID, default: []].append(taste)
        tastes[profileID]?.sort { $0.at > $1.at }
        save(tastes, to: tastesURL)
    }

    func forget(_ taste: Taste, for profileID: String) {
        tastes[profileID]?.removeAll { $0.id == taste.id }
        save(tastes, to: tastesURL)
    }

    /// A child removed takes their keepsakes along.
    func removeAll(for profileID: String) {
        products.removeAll { $0.profileID == profileID }
        notes = notes.filter { !$0.key.hasPrefix(profileID + ":") }
        tastes[profileID] = nil
        save(products, to: productsURL)
        save(notes, to: notesURL)
        save(tastes, to: tastesURL)
    }

    // MARK: - Files

    /// Nil for a file not written yet; a file that exists and cannot be read
    /// is remembered as unreadable.
    private func load<T: Decodable>(_ type: T.Type, from url: URL) -> T? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        guard let data = try? Data(contentsOf: url) else { unreadable.insert(url); return nil }
        unreadable.remove(url)
        return try? JSONDecoder().decode(type, from: data)
    }

    private func save<T: Encodable>(_ value: T, to url: URL) {
        guard !unreadable.contains(url), let data = try? JSONEncoder().encode(value) else { return }
        try? data.write(to: url, options: [.atomic, .completeFileProtection])
    }
}
