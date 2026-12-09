// Bundled resources, local storage and the server API. Everything a parent
// needs is kept on the phone, so the app works in an aisle with no signal.

import Foundation

// MARK: - Bundled resources

enum Resources {
    /// A bundled file: the subdirectory first, then the bundle root, since how
    /// Xcode flattens a folder reference varies with the configuration.
    static func url(_ name: String, _ ext: String) -> URL? {
        Bundle.main.url(forResource: name, withExtension: ext, subdirectory: "Bundled")
            ?? Bundle.main.url(forResource: name, withExtension: ext)
    }

    static func data(_ name: String, _ ext: String) throws -> Data {
        guard let u = url(name, ext) else {
            throw RepositoryError.missingResource("\(name).\(ext)")
        }
        return try Data(contentsOf: u)
    }

    /// The catalogue shipped inside the app.
    static func bundledCatalogue() -> URL? {
        Bundle.main.url(forResource: "catalogue", withExtension: "json", subdirectory: "Bundled")
    }

    /// One recipe body shipped inside the app: the free ones in every build,
    /// every one in a test build. The file holds the body alone, no card.
    static func bundledBody(_ id: String) -> RecipeBody? {
        guard let u = Bundle.main.url(forResource: id, withExtension: "json", subdirectory: "Bundled/recipes"),
              let d = try? Data(contentsOf: u) else { return nil }
        return try? JSONDecoder().decode(RecipeBody.self, from: d)
    }
}

enum RepositoryError: LocalizedError {
    case missingResource(String)
    case network(Int)
    case subscriptionRequired
    case unreadableResponse
    /// No open database has the product; the page where it can be added.
    case productMissing(URL?)

    var errorDescription: String? {
        switch self {
        case .missingResource(let n): return String(localized: "Missing resource in the app: \(n)")
        case .network(let c): return String(localized: "The server answered \(c).")
        case .productMissing: return String(localized: "Not in any open database yet.")
        case .subscriptionRequired: return String(localized: "This batch needs a subscription.")
        case .unreadableResponse: return String(localized: "The server's answer could not be read.")
        }
    }
}

// MARK: - Settings

enum Settings {
    /// The address of the deployed service.
    static var serverBase: URL {
        #if DEBUG || NUMMLY_SIDELOAD
        if let s = ProcessInfo.processInfo.environment["NUMMLY_SERVER"], let u = URL(string: s) {
            return u
        }
        #endif
        if let s = Bundle.main.object(forInfoDictionaryKey: "NummlyServerURL") as? String,
           let u = URL(string: s) {
            return u
        }
        return URL(string: "https://nummly-production.up.railway.app")!
    }

    /// The legal pages, served by the server in the app's language: the
    /// path names it, since a Link does not send Accept-Language reliably.
    private static var legalLang: String {
        Bundle.main.preferredLocalizations.first?.hasPrefix("fr") == true ? "fr" : "en"
    }
    static var terms: URL { serverBase.appendingPathComponent(legalLang).appendingPathComponent("terms") }
    static var privacy: URL { serverBase.appendingPathComponent(legalLang).appendingPathComponent("privacy") }

    /// Localised; the key is the English text, as everywhere else.
    static var medicalDisclaimer: String {
        String(localized: """
        Nummly is not medical advice. Ingredient swaps and age guidance come from \
        deterministic tables that a professional should review. For a diagnosed allergy, \
        your allergist's plan always takes precedence.
        """)
    }
}

// MARK: - Local storage

@MainActor
final class LocalStore {

    /// The parent's moves for one week, one small file per week.
    func saveWeekPlan(_ plan: WeekPlan, week: Int) {
        let pairs = plan.days.map { ["day": $0.key, "ids": $0.value] as [String: Any] }
        guard let d = try? JSONSerialization.data(withJSONObject: pairs) else { return }
        try? d.write(to: folder.appendingPathComponent("plan-w\(week).json"), options: .atomic)
    }

    func loadWeekPlan(week: Int) -> WeekPlan? {
        guard let d = try? Data(contentsOf: folder.appendingPathComponent("plan-w\(week).json")),
              let rawText = try? JSONSerialization.jsonObject(with: d) as? [[String: Any]]
        else { return nil }
        var days: [Int: [String]] = [:]
        for p in rawText {
            if let day = p["day"] as? Int, let ids = p["ids"] as? [String] {
                days[day] = ids
            }
        }
        return days.isEmpty ? nil : WeekPlan(days: days)
    }

    /* Ticked items, keyed on the week: a list is shopped over several days. */
    func saveChecked(_ ids: Set<String>, week: String) {
        UserDefaults.standard.set(Array(ids), forKey: "checked.\(week)")
    }

    func loadChecked(week: String) -> Set<String> {
        Set(UserDefaults.standard.stringArray(forKey: "checked.\(week)") ?? [])
    }

    /* Cooked recipes, recorded when Done is tapped at the end of cooking mode:
     * one small list per week, like the shopping ticks. */
    func markCooked(_ id: String, week: String) {
        var ids = loadCooked(week: week)
        ids.insert(id)
        UserDefaults.standard.set(Array(ids), forKey: "cooked.\(week)")
    }

    func unmarkCooked(_ id: String, week: String) {
        var ids = loadCooked(week: week)
        ids.remove(id)
        UserDefaults.standard.set(Array(ids), forKey: "cooked.\(week)")
    }

    /// One note per recipe, kept on the device.
    func writeLocalRating(_ id: String, note: Int?) {
        var all = readLocalRatings()
        if let n = note { all[id] = n } else { all.removeValue(forKey: id) }
        UserDefaults.standard.set(all, forKey: "localRatings")
    }
    func readLocalRatings() -> [String: Int] {
        UserDefaults.standard.dictionary(forKey: "localRatings") as? [String: Int] ?? [:]
    }

    /// The last searches that led to a recipe, newest first.
    func writeRecentSearches(_ queries: [String]) {
        UserDefaults.standard.set(queries, forKey: "recentSearches")
    }
    func readRecentSearches() -> [String] {
        UserDefaults.standard.stringArray(forKey: "recentSearches") ?? []
    }

    func writeFamilyMode(_ on: Bool) { UserDefaults.standard.set(on, forKey: "familyMode") }
    func readFamilyMode() -> Bool { UserDefaults.standard.bool(forKey: "familyMode") }

    func loadCooked(week: String) -> Set<String> {
        Set(UserDefaults.standard.stringArray(forKey: "cooked.\(week)") ?? [])
    }


    private let fm = FileManager.default

    private var folder: URL {
        let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Nummly", isDirectory: true)
        if !fm.fileExists(atPath: base.path) {
            try? fm.createDirectory(at: base, withIntermediateDirectories: true)
        }
        return base
    }

    private var profilesFile: URL { folder.appendingPathComponent("profiles.json") }
    private var recipesFile: URL { folder.appendingPathComponent("recipes.json") }

    // Profiles — never sent anywhere.

    func readProfiles() -> [ChildProfile] {
        guard let d = try? Data(contentsOf: profilesFile),
              let p = try? JSONDecoder().decode([ChildProfile].self, from: d) else { return [] }
        /* Clamped to the range the age rules cover: a stored file can carry
         * any value. */
        return p.map { var c = $0; c.ageMonths = min(72, max(6, c.ageMonths)); return c }
    }

    func writeProfiles(_ profiles: [ChildProfile]) {
        guard let d = try? JSONEncoder().encode(profiles) else { return }
        /* Complete protection: a child's first name and allergens stay
         * unreadable while the phone is locked. Every read of this file
         * happens in the foreground, after unlock. */
        try? d.write(to: profilesFile, options: [.atomic, .completeFileProtection])
    }

    // Appearance — a single stored word, in UserDefaults rather than a file:
    // it is read before the first frame, and a file read there would flash.

    private static let themeKey = "appearance"

    func readTheme() -> AppTheme {
        guard let raw = UserDefaults.standard.string(forKey: Self.themeKey),
              let t = AppTheme(rawValue: raw) else { return .system }
        return t
    }

    func writeTheme(_ t: AppTheme) {
        UserDefaults.standard.set(t.rawValue, forKey: Self.themeKey)
    }

    // Downloaded corpus — what makes offline work possible.

    func readRecipes() -> [Recipe]? {
        guard let d = try? Data(contentsOf: recipesFile) else { return nil }
        return (try? JSONDecoder().decode(LossyArray<Recipe>.self, from: d))?.items
    }

    func writeRecipes(_ recipes: [Recipe]) {
        guard let d = try? JSONEncoder().encode(recipes) else { return }
        try? d.write(to: recipesFile, options: .atomic)
    }

    // The sequence: a seed and an epoch, made once; the days already shown.

    /// The seed, drawn on first use. Not a secret: it makes this device's
    /// sequence its own, nothing more.
    func sequenceSeed() -> UInt64 {
        if let s = UserDefaults.standard.string(forKey: "sequenceSeed"), let v = UInt64(s) { return v }
        let v = UInt64.random(in: 1...UInt64.max)
        UserDefaults.standard.set(String(v), forKey: "sequenceSeed")
        return v
    }

    /// Day zero: the Monday of the week of first use.
    func sequenceEpoch() -> Date {
        if let t = UserDefaults.standard.object(forKey: "sequenceEpoch") as? Double { return Date(timeIntervalSince1970: t) }
        let cal = Calendar.current
        let monday = cal.date(byAdding: .day, value: -WeekDay.today, to: cal.startOfDay(for: Date())) ?? Date()
        UserDefaults.standard.set(monday.timeIntervalSince1970, forKey: "sequenceEpoch")
        return monday
    }

    private var historyFile: URL { folder.appendingPathComponent("sequence-history.json") }

    func readHistory() -> [Int: DayPick] {
        guard let d = try? Data(contentsOf: historyFile),
              let raw = try? JSONDecoder().decode([String: DayPick].self, from: d) else { return [:] }
        var out: [Int: DayPick] = [:]
        for (k, v) in raw { if let i = Int(k) { out[i] = v } }
        return out
    }

    func writeHistory(_ h: [Int: DayPick]) {
        let raw = Dictionary(uniqueKeysWithValues: h.map { (String($0.key), $0.value) })
        guard let d = try? JSONEncoder().encode(raw) else { return }
        try? d.write(to: historyFile, options: .atomic)
    }
}

// MARK: - Server

actor RemoteStore {

    private let session: URLSession

    init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 15
        config.waitsForConnectivity = false
        session = URLSession(configuration: config)
    }

    private func request(_ path: String, token: String?, items: [URLQueryItem] = []) -> URLRequest {
        var components = URLComponents(
            url: Settings.serverBase.appendingPathComponent(path),
            resolvingAgainstBaseURL: false)
        if !items.isEmpty { components?.queryItems = items }
        var r = URLRequest(url: components?.url ?? Settings.serverBase.appendingPathComponent(path))
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let j = token { r.setValue("Bearer \(j)", forHTTPHeaderField: "Authorization") }
        return r
    }

    private func send(_ r: URLRequest) async throws -> (Data, Int) {
        let (data, response) = try await session.data(for: r)
        guard let http = response as? HTTPURLResponse else { throw RepositoryError.unreadableResponse }
        return (data, http.statusCode)
    }

    private func decode<T: Decodable>(_ type: T.Type, _ data: Data, status: Int) throws -> T {
        if status == 402 { throw RepositoryError.subscriptionRequired }
        guard (200..<300).contains(status) else { throw RepositoryError.network(status) }
        do { return try JSONDecoder().decode(T.self, from: data) }
        catch { throw RepositoryError.unreadableResponse }
    }

    private func execute<T: Decodable>(_ type: T.Type, _ r: URLRequest) async throws -> T {
        let (data, status) = try await send(r)
        return try decode(T.self, data, status: status)
    }

    func manifest(token: String?) async throws -> ManifestResponse {
        try await execute(ManifestResponse.self, request("api/manifest", token: token))
    }

    /// The public catalogue: every card, no body.
    func catalogue() async throws -> CatalogueResponse {
        try await execute(CatalogueResponse.self, request("api/catalogue", token: nil))
    }

    /// Bodies by id. The server hands over only what the account is entitled
    /// to and answers 402 otherwise; the client filters nothing.
    func recipes(ids: [String], token: String?) async throws -> RecipesResponse {
        try await execute(RecipesResponse.self,
            request("api/recipes", token: token,
                    items: [URLQueryItem(name: "ids", value: ids.joined(separator: ","))]))
    }

    func ratings(ids: [String], token: String?) async throws -> [String: RatingSummary] {
        try await execute([String: RatingSummary].self,
            request("api/ratings", token: token,
                    items: [URLQueryItem(name: "ids", value: ids.joined(separator: ","))]))
    }

    struct RatingResponse: Decodable { let aggregate: RawSummary? }
    struct RawSummary: Decodable { let votes: Int; let average: Double? }

    /// A nil note takes the rating back. The age lets the server file it in
    /// an age band; only the band is kept.
    func rate(_ recipeID: String, note: Int?, ageMonths: Int, token: String) async throws -> RatingSummary {
        var r = request("api/rating", token: token)
        r.httpMethod = "POST"
        let body: [String: Any] = ["recipe": recipeID, "rating": note.map { $0 as Any } ?? NSNull(),
                                   "ageMonths": ageMonths]
        r.httpBody = try JSONSerialization.data(withJSONObject: body)
        let answer = try await execute(RatingResponse.self, r)
        return RatingSummary(votes: answer.aggregate?.votes ?? 0,
                           average: answer.aggregate?.average,
                           myRating: note)
    }

    func topRated(ageMonths: Int, token: String?) async throws -> TopRatedResponse {
        try await execute(TopRatedResponse.self, request("api/top-rated", token: token,
                          items: [URLQueryItem(name: "age", value: String(ageMonths))]))
    }

    struct MissingProduct: Decodable { let contribute: URL? }

    /// A product no open database has comes back with the page where a
    /// parent can add it.
    func product(code: String) async throws -> GroceryProduct {
        let (data, status) = try await send(request("api/product", token: nil,
                                                    items: [URLQueryItem(name: "code", value: code)]))
        if status == 404 {
            throw RepositoryError.productMissing(try? JSONDecoder().decode(MissingProduct.self, from: data).contribute)
        }
        return try decode(GroceryProduct.self, data, status: status)
    }

    struct TransactionResponse: Decodable { let subscribed: Bool? }

    func linkTransaction(_ jws: String, token: String) async throws -> TransactionResponse {
        var r = request("api/apple/transaction", token: token)
        r.httpMethod = "POST"
        r.httpBody = try JSONEncoder().encode(["signedTransaction": jws])
        return try await execute(TransactionResponse.self, r)
    }

    struct SessionResponse: Decodable { let token: String }
    struct Done: Decodable { let ok: Bool? }

    /// Trades a Sign in with Apple identity token for a session. The code is
    /// what the server needs to revoke the sign-in when the account goes.
    func signIn(identityToken: String, nonce: String, authorizationCode: String?) async throws -> SessionResponse {
        var r = request("api/auth/apple", token: nil)
        r.httpMethod = "POST"
        var body = ["identityToken": identityToken, "nonce": nonce]
        if let code = authorizationCode { body["authorizationCode"] = code }
        r.httpBody = try JSONEncoder().encode(body)
        return try await execute(SessionResponse.self, r)
    }

    func signOut(token: String) async throws {
        var r = request("api/logout", token: token)
        r.httpMethod = "POST"
        _ = try await execute(Done.self, r)
    }

    /// Removes the account, its sessions and its ratings from the server.
    func deleteAccount(token: String) async throws {
        var r = request("api/account", token: token)
        r.httpMethod = "DELETE"
        _ = try await execute(Done.self, r)
    }
}
