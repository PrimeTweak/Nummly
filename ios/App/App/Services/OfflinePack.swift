// OfflinePack.swift The products sold in Canada, shipped in the app: a scan
// with no connection still finds the ingredient list Open Food Facts holds.

import Foundation

@MainActor
enum OfflinePack {
    /// One record as tools/bundle-resources.sh writes it: name, brand, ingredients.
    private struct Record: Decodable {
        let n: String?
        let b: String?
        let i: String
    }

    private struct Manifest: Decodable {
        let built: String?
        let notice: String?
    }

    /// Shards already read, by their two-digit name.
    private static var shards: [String: [String: Record]] = [:]

    /// Where the data comes from and how old it is, under every offline verdict.
    private static let attribution: String = {
        guard let u = Bundle.main.url(forResource: "manifest", withExtension: "json", subdirectory: "Bundled/pack-ca"),
              let d = try? Data(contentsOf: u),
              let m = try? JSONDecoder().decode(Manifest.self, from: d) else {
            return String(localized: "Offline copy of Open Food Facts (ODbL)")
        }
        return String(format: String(localized: "%@ — offline copy of %@"),
                      m.notice ?? "Open Food Facts (ODbL)", m.built ?? "?")
    }()

    /// The pack's key: digits only, thirteen at most, a UPC-A padded to an EAN-13.
    static func key(_ digits: String) -> String? {
        var n = String(digits.filter { $0.isASCII && $0.isNumber })
        guard (8...14).contains(n.count) else { return nil }
        while n.count > 13 && n.first == "0" { n.removeFirst() }
        if n.count == 12 { n = "0" + n }
        return n
    }

    /// The product a barcode names in the shipped copy, if it has an ingredient list.
    static func product(for digits: String) -> GroceryProduct? {
        guard let k = key(digits) else { return nil }
        let shard = String(k.suffix(2))
        if shards[shard] == nil {
            guard let u = Bundle.main.url(forResource: shard, withExtension: "json", subdirectory: "Bundled/pack-ca"),
                  let d = try? Data(contentsOf: u),
                  let table = try? JSONDecoder().decode([String: Record].self, from: d) else { return nil }
            shards[shard] = table
        }
        guard let r = shards[shard]?[k] else { return nil }
        return GroceryProduct(code: k, name: r.n, brand: r.b, ingredientsText: r.i, attribution: attribution)
    }
}
