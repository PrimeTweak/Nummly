// AppState.swift The central state.

import Foundation
import Observation
import AuthenticationServices

@MainActor
@Observable
final class AppState {

    // MARK: - Exposed state

    var profiles: [ChildProfile] = []
    var activeProfileID: String?
    /// Persisted: "Everyone" chosen in a store must still hold at home.
    private(set) var familyMode = false {
        didSet { local.writeFamilyMode(familyMode) }
    }

    /// Light, dark, or whatever the phone is set to. System is the default.
    var theme: AppTheme = .system {
        didSet { local.writeTheme(theme) }
    }

    /* The indexes follow the arrays on their own: reindexing by hand at the
     * six places that assign them is one forgotten call away from a stale
     * lookup. */
    private(set) var recipes: [Recipe] = [] { didSet { reindex() } }
    private(set) var adapted: [AdaptedRecipe] = [] { didSet { reindex() } }

    /// How many recipes come out as is, adapted, or blocked for a given child.
    struct ProfileTally: Sendable {
        var asIs = 0
        var adapted = 0
        var blocked = 0
        var total: Int { asIs + adapted + blocked }
    }

    /// One replacement the table offers for an ingredient, as the swap sheet lists it.
    struct SubstitutionOption: Sendable {
        let name: String
        let detail: String
        let chosen: Bool
    }

    /// The parent's overrides on the sequence, per week index.
    var plan: WeekPlan = .empty

    /// The day the strip is showing. Starts on today.
    var selectedDay: Int = WeekDay.today

    /// Which week the rail is showing: -1 past, 0 current, +1 next.
    var selectedWeek: Int = 0

    /// The tab on screen, here so a shortcut in a sheet can change it.
    var tab = 0

    /// The sequence this device follows, and the days it has already shown.
    private(set) var sequence = RecipeSequence(seed: 1, epoch: Date(), rotationWeeks: 16)
    private(set) var history: [Int: DayPick] = [:]

    /// The day index of today in the sequence.
    var todayIndex: Int { sequence.dayIndex(of: Date()) }

    /// The Monday index of the week the rail shows.
    private func weekStart(_ offset: Int) -> Int { todayIndex - WeekDay.today + offset * 7 }

    /// The two ids the sequence puts on a day of a week; overrides applied
    /// on the current week only.
    func picks(week offset: Int) -> [Int: DayPick] {
        let start = weekStart(offset)
        /* Keyed on age and allergens too: both change the servable pool
         * without changing the profile's id. */
        let p = activeProfile
        let key = "\(start)/\(recipes.count)/\(history.count)/\(subscribed)/\(p.id)/\(p.ageMonths)/\(p.allergens.sorted().joined(separator: ","))"
        if let hit = picksCache[key] { return hit }
        let out = sequence.picks(from: start, to: start + 6, pool: servablePool,
                                 history: history, freeOnly: !subscribed)
        if picksCache.count > 12 { picksCache.removeAll() }
        picksCache[key] = out
        return out
    }
    /// The weeks already computed; the key moves with the pool and the history.
    @ObservationIgnored private var picksCache: [String: [Int: DayPick]] = [:]

    /// The three weeks the rail offers. A week is unlocked when every body
    /// it needs is here; a locked week still shows its names.
    var weekSlots: [WeekSlot] {
        [-1, 0, 1].map { offset in
            let ids = picks(week: offset).values.flatMap { [$0.meal, $0.snack] }.compactMap { $0 }
            let known = ids.compactMap { id in recipes.first { $0.id == id } }
            return WeekSlot(offset: offset, count: known.count,
                            unlocked: !known.isEmpty && known.allSatisfy { $0.hasBody })
        }
    }

    var currentSlot: WeekSlot {
        weekSlots.first { $0.offset == selectedWeek } ?? WeekSlot(offset: 0, count: 0, unlocked: true)
    }

    /// One day of the selected week: the meal first, then the snack. On the
    /// current week the parent's moves apply.
    func recipesOfSelectedWeek(on day: Int) -> [Recipe] {
        if selectedWeek == 0 { return recipes(on: day) }
        guard let p = picks(week: selectedWeek)[weekStart(selectedWeek) + day] else { return [] }
        return [p.meal, p.snack].compactMap { id in id.flatMap { recipeByID($0) } }
    }

    /// What search may reach, in the order it is shown: this week, the week
    /// before for a subscriber, everything saved, and the top fifteen for a
    /// subscriber. Never the whole pool; a recipe sits in the first that has it.
    var searchSections: [(source: SearchSource, recipes: [Recipe])] {
        var seen = Set<String>()
        var out: [(source: SearchSource, recipes: [Recipe])] = []
        func add(_ source: SearchSource, _ list: [Recipe]) {
            let fresh = list.filter { $0.hasBody && seen.insert($0.id).inserted }
            if !fresh.isEmpty { out.append((source, fresh)) }
        }
        add(.thisWeek, weekRecipes)
        if subscribed {
            let start = weekStart(-1), lastWeek = picks(week: -1)
            add(.lastWeek, (0..<7).flatMap { d in (lastWeek[start + d].map { [$0.meal, $0.snack] } ?? []).compactMap { $0 } }
                .compactMap { recipeByID($0) })
        }
        add(.saved, saved.recipes.compactMap { recipeByID($0.id) })
        if subscribed {
            add(.topRated, topRated.compactMap { recipeByID($0.id) })
        }
        return out
    }

    /// The current week, with the plan's moves.
    func recipes(on day: Int) -> [Recipe] {
        plan.recipes(on: day).compactMap { recipeByID($0) }
    }

    /// Indexed rather than scanned: the week calls it for every day on every frame.
    func recipeByID(_ id: String) -> Recipe? { indexRecipes[id] }

    private var indexRecipes: [String: Recipe] = [:]
    private var indexAdapted: [String: AdaptedRecipe] = [:]

    /// Rebuilt whenever the pool or the adaptations change.
    private func reindex() {
        indexRecipes = Dictionary(recipes.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        indexAdapted = Dictionary(adapted.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    }

    /// Today's meal: what the hero shows.
    var tonight: Recipe? {
        recipes(on: WeekDay.today).first { $0.isMeal } ?? recipes(on: WeekDay.today).first
    }

    /// Exchanges two recipes, in one day or across two, and saves the plan.
    func exchange(_ a: String, _ b: String) {
        plan.exchange(a, b)
        local.saveWeekPlan(plan, week: weekStart(0))
    }

    /// Moves a recipe to another day and saves the plan.
    func move(_ recipe: Recipe, to day: Int) {
        plan.move(recipe.id, to: day)
        local.saveWeekPlan(plan, week: weekStart(0))
    }

    /// Rebuilds the current week's plan from the sequence, keeping the days
    /// the parent already chose, and freezes today and the days before it.
    func refreshPlan() {
        /* The week may have rolled over since the last read: the cooked set
         * is keyed on the week, so it is reloaded with the plan. */
        loadCooked()
        /* No child yet: a week drawn now would freeze for a default profile. */
        guard !profiles.isEmpty else { plan = .empty; return }
        let start = weekStart(0)
        let week = picks(week: 0)
        /* The whole current week is frozen; a change lands next Monday.
         * An empty day is never frozen: that would lock it at nothing. */
        var frozen = history.filter { $0.value.meal != nil || $0.value.snack != nil }
        for d in (start...(start + 6)) {
            if let p = week[d], p.meal != nil || p.snack != nil { frozen[d] = p }
        }
        if frozen != history { history = frozen; local.writeHistory(history) }

        var base = WeekPlan.empty
        for day in 0..<7 {
            if let p = week[start + day] {
                base.days[day] = [p.meal, p.snack].compactMap { $0 }
            }
        }
        let ids = Set(base.days.values.flatMap { $0 })
        var current = local.loadWeekPlan(week: start) ?? base
        /* Drop what the sequence no longer holds, add what it now does. */
        for day in current.days.keys {
            current.days[day]?.removeAll { !ids.contains($0) }
            if current.days[day]?.isEmpty == true { current.days[day] = nil }
        }
        let placed = Set(current.days.values.flatMap { $0 })
        for (day, list) in base.days {
            for id in list where !placed.contains(id) { current.days[day, default: []].append(id) }
        }
        plan = current
        local.saveWeekPlan(plan, week: start)
    }

    /// The fourteen recipes of the current week.
    var weekRecipes: [Recipe] {
        (0..<7).flatMap { recipes(on: $0) }
    }

    /// The list for one day only. The week's shopping list, already adapted
    /// for the active profile.
    func shoppingList(on day: Int) -> [ShoppingItem] {
        let dishes = recipes(on: day)
        guard !dishes.isEmpty, let m = engine else { return [] }
        return (try? m.shoppingList(dishes, for: activeProfile)) ?? []
    }

    /// The last searches that led to a recipe, newest first, kept on the phone.
    private(set) var recentSearches: [String] = []

    func rememberSearch(_ raw: String) {
        let q = raw.trimmingCharacters(in: .whitespaces).lowercased()
        guard q.count > 1 else { return }
        recentSearches.removeAll { $0 == q }
        recentSearches.insert(q, at: 0)
        if recentSearches.count > 6 { recentSearches.removeLast() }
        local.writeRecentSearches(recentSearches)
    }

    var shoppingList: [ShoppingItem] {
        guard let engine, engine.isReady else { return [] }
        return (try? engine.shoppingList(weekRecipes, for: activeProfile)) ?? []
    }

    var checkedItems: Set<String> {
        local.loadChecked(week: "w\(weekStart(0))")
    }

    func saveCheckedItems(_ ids: Set<String>) {
        local.saveChecked(ids, week: "w\(weekStart(0))")
    }

    /// Recipes cooked this week, by id. Kept in memory and observed, so a mark
    /// redraws the rows at once.
    private(set) var cooked: Set<String> = []

    func markCooked(_ id: String) {
        cooked.insert(id)
        local.markCooked(id, week: "w\(weekStart(0))")
    }

    /// Undo, for a swipe made by mistake.
    func unmarkCooked(_ id: String) {
        cooked.remove(id)
        local.unmarkCooked(id, week: "w\(weekStart(0))")
    }

    /// Read at launch, and again whenever the week changes.
    func loadCooked() {
        cooked = local.loadCooked(week: "w\(weekStart(0))")
        swapsUsed = UserDefaults.standard.integer(forKey: swapKey)
    }

    // MARK: - Next week and swaps

    /// Next week opens to a subscriber on Friday, in time for the weekend's
    /// shopping. Monday is 0.
    var nextWeekOpen: Bool { subscribed && WeekDay.today >= 4 }

    /// Three swaps a week, so the week keeps its balance; back every Monday.
    static let swapsPerWeek = 3
    private(set) var swapsUsed = 0
    var swapsLeft: Int { max(0, Self.swapsPerWeek - swapsUsed) }
    private var swapKey: String { "swaps.w\(weekStart(0))" }

    /// The day of this week a recipe sits on, Monday being 0.
    func day(of recipeID: String) -> Int? {
        plan.days.first { $0.value.contains(recipeID) }?.key
    }

    /// What could take a dish's place: servable for the child, the same
    /// course, not already this week, photographed first. Stable for a week.
    func swapOptions(for recipe: Recipe, count: Int = 3) -> [Recipe] {
        let inWeek = Set(weekRecipes.map(\.id))
        let salt = UInt64(truncatingIfNeeded: weekStart(0))
        let pool = servablePool
            .filter { $0.isMeal == recipe.isMeal && !inWeek.contains($0.id) }
            .sorted { stableRank($0.id, salt) < stableRank($1.id, salt) }
        return Array((pool.filter { $0.image != nil } + pool.filter { $0.image == nil }).prefix(count))
    }

    private func stableRank(_ id: String, _ salt: UInt64) -> UInt64 {
        id.utf8.reduce(salt ^ 1469598103934665603) { ($0 ^ UInt64($1)) &* 1099511628211 }
    }

    /// Puts another recipe in a dish's place this week and brings its body.
    func swap(_ old: Recipe, for new: Recipe) async {
        guard swapsLeft > 0, let d = day(of: old.id), let i = plan.days[d]?.firstIndex(of: old.id) else { return }
        plan.days[d]?[i] = new.id
        local.saveWeekPlan(plan, week: weekStart(0))
        swapsUsed += 1
        UserDefaults.standard.set(swapsUsed, forKey: swapKey)
        await fetchMissingBodies(token: await entitlementToken())
        local.writeRecipes(recipes)
        recompute()
    }

    /// What was cooked, week by week back from this one: 0 is this week.
    func cookedHistory(weeks: Int = 8) -> [(offset: Int, ids: [String])] {
        (0..<weeks).map { k in
            let ids = k == 0 ? cooked : local.loadCooked(week: "w\(weekStart(-k))")
            return (offset: k, ids: ids.sorted())
        }
    }

    /// Every option the table holds for an ingredient: `chosenName` is the
    /// substitute the engine actually took.
    func substitutionOptions(for ingredientName: String,
                             chosen chosenName: String? = nil) -> [SubstitutionOption] {
        /* Read from the table the app already carries rather than crossing the
         * bridge: the data is local, small, and this is a display concern. */
        guard let table = substitutionTable else { return [] }
        guard let entry = table.first(where: { e in
            definition(e.target)?.name.caseInsensitiveCompare(ingredientName) == .orderedSame
                || e.target.caseInsensitiveCompare(ingredientName) == .orderedSame
        }) else { return [] }

        return entry.options.map { o in
            let optionName = definition(o.id)?.name ?? o.id
            var detail = o.ratio ?? ""
            if let age = o.minAgeMonths, age > 0 {
                detail += detail.isEmpty ? "" : " · "
                /* Spelled out. "6 m+" is an abbreviation nothing on screen
                 * explains, in the one place a parent is checking whether a
                 * swap is safe for the age of their child. */
                detail += String(format: String(localized: "from %lld months"), age)
            }
            let isChosen = chosenName.map {
                optionName.caseInsensitiveCompare($0) == .orderedSame
            } ?? false
            return SubstitutionOption(name: optionName, detail: detail, chosen: isChosen)
        }
    }

    /// Whether a real generated photograph exists for this recipe. The
    /// drawing is a fallback, and it should not be treated as a photo.
    func hasPhoto(_ recipe: Recipe) -> Bool {
        recipe.image != nil && !(recipe.image?.isEmpty ?? true)
    }

    func adaptPreview(_ recipe: Recipe, for profile: ChildProfile) -> AdaptedRecipe? {
        guard let engine, engine.isReady else { return nil }
        return try? engine.adapt(recipe, for: profile)
    }

    func tally(for profile: ChildProfile) -> ProfileTally {
        var t = ProfileTally()
        guard let engine, engine.isReady, !recipes.isEmpty,
              let results = try? engine.adapt(recipes, for: profile) else { return t }
        for r in results {
            switch r.status {
            case .asIs: t.asIs += 1
            case .adapted: t.adapted += 1
            case .notAdaptable: t.blocked += 1
            case .unknown: break
            }
        }
        return t
    }

    private(set) var isLoading = true
    private(set) var isOffline = false
    private(set) var fatalError: String?
    private(set) var syncMessage: String?
    private(set) var lastSync: Date?

    /// The server's answer: whether this phone's purchase or account opens
    /// the paid recipes.
    private var serverSubscribed = false

    /// Whether this phone opens what the subscription opens: the server's
    /// answer, or the purchase StoreKit verified on this phone, which holds
    /// offline. The server still decides which bodies it sends.
    var subscribed: Bool { testPass || serverSubscribed || subscription.activeOnDevice }

    /// Where parents write to: the server's contact address, kept for offline.
    private(set) var contactAddress: String? = UserDefaults.standard.string(forKey: "contactAddress")

    /// Test builds only: the subscription opened on this phone, with the
    /// bodies shipped in the app. Declared outside the condition so that
    /// observation tracks it; always false in the App Store build.
    private(set) var testPass: Bool = {
        #if NUMMLY_SIDELOAD
        return UserDefaults.standard.bool(forKey: "testPass")
        #else
        return false
        #endif
    }()

    #if NUMMLY_SIDELOAD
    func setTestPass(_ on: Bool) {
        testPass = on
        UserDefaults.standard.set(on, forKey: "testPass")
        if on {
            mergeBodies(missingBodies.compactMap { Resources.bundledBody($0) })
        } else {
            /* Back to what a parent without a subscription has. */
            recipes = recipes.map { $0.free == true ? $0 : Recipe(card: $0, ingredients: [], steps: []) }
        }
        recompute()
        refreshPlan()
    }
    #endif

    // MARK: - Dependencies

    private var engine: RecipeEngine?
    private let local = LocalStore()

    /// The substitution table, decoded once for display. The engine uses its
    /// own copy through the bridge; this is only for showing the reasoning.
    private(set) var substitutionTable: [SubstitutionEntry]?
    private let remote = RemoteStore()
    let subscription = Subscription()
    let saved = SavedRecipes()
    let keepsakes = Keepsakes()

    /// Rating summaries per recipe, refreshed along with the recipes.
    private(set) var ratings: [String: RatingSummary] = [:]
    private(set) var topRated: [Recipe] = []
    private(set) var ratingThreshold = 5

    // MARK: - Active profile

    var activeProfile: ChildProfile {
        if familyMode && profiles.count > 1 { return ChildProfile.family(profiles) }
        return profiles.first { $0.id == activeProfileID } ?? profiles.first ?? .fallback
    }

    /// The profile family mode resolves to, exposed so the picker can show its
    /// numbers alongside each child's.
    var familyProfile: ChildProfile { ChildProfile.family(profiles) }

    /// When the corpus last came down, in words. A date is precise and
    /// unreadable; "Today" is what a parent wants to know.
    var lastSyncLabel: String {
        guard let d = lastSync else { return String(localized: "Never") }
        if Calendar.current.isDateInToday(d) { return String(localized: "Today") }
        if Calendar.current.isDateInYesterday(d) { return String(localized: "Yesterday") }
        return d.formatted(.dateTime.day().month(.abbreviated))
    }

    var needsOnboarding: Bool { profiles.isEmpty }

    // MARK: - Startup

    /// Local work first, then the network. The launch screen waits only for
    /// the local part; a cold server updates the screen when it answers.
    func start() async {
        isLoading = true
        /* The plan is keyed on the batch, so it is rebuilt whenever the set of
         * unlocked recipes could have changed. */
        defer { isLoading = false; refreshPlan() }

        theme = local.readTheme()
        profiles = local.readProfiles()
        activeProfileID = profiles.first?.id
        familyMode = local.readFamilyMode() && profiles.count > 1
        restoreLocalRatings()
        recentSearches = local.readRecentSearches()

        do {
            let m = try RecipeEngine()
            try m.loadData(
                ingredients: try Resources.data("ingredients", "json"),
                substitutions: try Resources.data("substitutions", "json"),
                base: try Resources.data("base", "json"),
                /* Optional: without it the scanner reads labels with the
                 * recipe catalogue alone. */
                lexicon: try? Resources.data("label-lexicon", "json"))
            engine = m
            /* The bytes the engine just loaded, decoded again for display: the
             * swap sheet shows exactly the table the engine used. */
            if let d = try? Resources.data("substitutions", "json") {
                substitutionTable = try? JSONDecoder().decode([SubstitutionEntry].self, from: d)
            }
        } catch {
            // With no engine the app can assert nothing. Say so plainly
            // rather than showing recipes that were never verified.
            fatalError = error.localizedDescription
            return
        }

        loadLocalCorpus()
        recompute()
        /* A purchase StoreKit verified on this phone holds offline, from launch. */
        await subscription.refreshEntitlements()
        isLoading = false
        refreshPlan()
        /* A renewal, a refund or an approved purchase arriving later reads access again. */
        subscription.onUpdate = { [weak self] in await self?.sync() }
        Task { await subscription.load() }
        await sync()
    }

    /// The downloaded catalogue if there is one, otherwise the one shipped in the app.
    private func loadLocalCorpus() {
        sequence = RecipeSequence(seed: local.sequenceSeed(), epoch: local.sequenceEpoch(), rotationWeeks: 16)
        history = local.readHistory()
        /* A cache without catalogue fields cannot feed the sequence: the
         * bundled catalogue replaces it. */
        if let saved = local.readRecipes(), !saved.isEmpty,
           saved.contains(where: { $0.adaptability != nil }) {
            /* The saved catalogue is the server's: cards without bodies. The
             * bundled free bodies are merged on this path too, or the demo
             * asks for a recipe by name and gets an empty card. */
            recipes = withBundledBodies(saved)
        } else {
            recipes = bundledCatalogue()
        }
    }

    /// Merges the bundled free bodies into any catalogue that lacks them.
    private func withBundledBodies(_ cards: [Recipe]) -> [Recipe] {
        cards.map { c in
            guard c.free == true, !c.hasBody, let body = Resources.bundledBody(c.id) else { return c }
            return c.with(body: body)
        }
    }

    /// The catalogue shipped in the app, with the free bodies merged in.
    private func bundledCatalogue() -> [Recipe] {
        guard let url = Resources.bundledCatalogue(),
              let d = try? Data(contentsOf: url),
              var cards = (try? JSONDecoder().decode(LossyArray<Recipe>.self, from: d))?.items else { return [] }
        cards = withBundledBodies(cards)
        return cards.sorted { $0.name < $1.name }
    }

    // MARK: - Sync

    /// The catalogue first, then the bodies the three weeks need. A body the
    /// account is not entitled to stays a card, and the day shows locked.
    func sync() async {
        guard fatalError == nil else { return }
        let token = await entitlementToken()
        do {
            let manifest = try await remote.manifest(token: token)
            if let a = manifest.subscribed { serverSubscribed = a }
            if let c = manifest.contact, c != contactAddress {
                contactAddress = c
                UserDefaults.standard.set(c, forKey: "contactAddress")
            }
            if let r = manifest.rotationWeeks, r != sequence.rotationWeeks {
                sequence = RecipeSequence(seed: sequence.seed, epoch: sequence.epoch, rotationWeeks: r)
            }
            let cat = try await remote.catalogue().catalogue
            /* Keep every body already here; take the card's fields fresh. */
            let bodies = Dictionary(recipes.filter { $0.hasBody }.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            recipes = cat.map { c in bodies[c.id].map { c.with(body: $0) } ?? c }.sorted { $0.name < $1.name }

            await fetchMissingBodies(token: token)
            local.writeRecipes(recipes)
            isOffline = false
            syncMessage = nil
            lastSync = Date()
            recompute()
            await loadRatings()
            await prunePhotos()
        } catch {
            isOffline = true
            syncMessage = recipes.isEmpty
                ? String(localized: "No connection and nothing stored. Connect once to download the recipes.")
                : String(localized: "Offline — your downloaded recipes are still available.")
        }
        refreshPlan()
    }

    /// The key for paid bodies: the signed Apple transaction, which proves the
    /// purchase itself; otherwise the session the purchase was linked to.
    private func entitlementToken() async -> String? {
        if let jws = await subscription.currentTransaction() { return jws }
        return subscription.serverToken
    }

    /// What the subscription gives that has no body here yet: this week, the
    /// week before, every day a locked week previews, what is saved, and the
    /// top fifteen. Never the whole pool.
    private var missingBodies: [String] {
        let weeks = subscribed ? (nextWeekOpen ? [-1, 0, 1] : [-1, 0]) : [0]
        var needed: [String] = weeks
            .flatMap { picks(week: $0).values.flatMap { [$0.meal, $0.snack] } }.compactMap { $0 }
        /* The current week as planned, swaps included. */
        needed += plan.days.values.flatMap { $0 }
        needed += [-1, 1].flatMap { w in
            (0..<WeekPlan.glimpseDays).compactMap { d in picks(week: w)[weekStart(w) + d] }
                .flatMap { [$0.meal, $0.snack] }
        }.compactMap { $0 }
        needed += saved.recipes.map(\.id)
        if subscribed { needed += topRated.map(\.id) }
        return Array(Set(needed)).filter { id in recipeByID(id)?.hasBody == false }
    }

    private func mergeBodies(_ got: [Recipe]) {
        let byId = Dictionary(got.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        recipes = recipes.map { c in byId[c.id].map { c.with(body: $0) } ?? c }
    }

    /// The same, for bodies shipped in the app.
    private func mergeBodies(_ got: [RecipeBody]) {
        let byId = Dictionary(got.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        recipes = recipes.map { c in byId[c.id].map { c.with(body: $0) } ?? c }
    }

    /// Bodies for the three weeks on the rail, asked for together; on a
    /// refusal, the free ones are asked for alone.
    private func fetchMissingBodies(token: String?) async {
        let missing = missingBodies
        guard !missing.isEmpty else { return }
        #if NUMMLY_SIDELOAD
        if testPass {
            mergeBodies(missing.compactMap { Resources.bundledBody($0) })
            return
        }
        #endif
        do {
            for chunk in stride(from: 0, to: missing.count, by: 100) {
                let ids = Array(missing[chunk..<min(chunk + 100, missing.count)])
                mergeBodies(try await remote.recipes(ids: ids, token: token).recipes)
            }
        } catch RepositoryError.subscriptionRequired {
            let free = missing.filter { recipeByID($0)?.free == true }
            if !free.isEmpty, let r = try? await remote.recipes(ids: free, token: token) { mergeBodies(r.recipes) }
        } catch {}
    }

    // MARK: - Adaptation

    func recompute() {
        guard let engine, engine.isReady, !recipes.isEmpty else {
            adapted = []
            return
        }
        do {
            adapted = try engine.adapt(recipes.filter { $0.hasBody }, for: activeProfile)
            Task { await WidgetFeed.publish(self) }
        } catch {
            adapted = []
            syncMessage = String(localized: "The engine could not adapt the recipes: \(error.localizedDescription)")
        }
    }

    /// Recipe and result paired, in corpus order.
    var pairs: [(recipe: Recipe, result: AdaptedRecipe)] {
        let byID = Dictionary(adapted.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        return recipes.compactMap { r in
            guard let res = byID[r.id] else { return nil }
            return (r, res)
        }
    }

    // MARK: - Profiles

    func save(_ profile: ChildProfile) {
        let first = profiles.isEmpty
        if let i = profiles.firstIndex(where: { $0.id == profile.id }) {
            profiles[i] = profile
        } else {
            profiles.append(profile)
            activeProfileID = profile.id
        }
        local.writeProfiles(profiles)
        recompute()
        /* The first child draws this week from their own age and allergens;
         * days frozen for a child removed earlier give way. */
        if first {
            history = history.filter { $0.key < weekStart(0) }
            local.writeHistory(history)
            refreshPlan()
        }
    }

    func remove(_ profile: ChildProfile) {
        profiles.removeAll { $0.id == profile.id }
        keepsakes.removeAll(for: profile.id)
        if activeProfileID == profile.id { activeProfileID = profiles.first?.id }
        if profiles.count < 2 { familyMode = false }
        local.writeProfiles(profiles)
        recompute()
    }

    func select(_ id: String) {
        activeProfileID = id
        familyMode = false
        recompute()
    }

    func toggleFamilyMode(_ on: Bool) {
        familyMode = on
        recompute()
    }

    func toggleFamilyMode() {
        familyMode.toggle()
        recompute()
    }

    // MARK: - Notes

    /// Summaries for everything visible, in one call. The notes kept on this
    /// phone fill in where the server has none from this person.
    func loadRatings() async {
        let ids = (recipes.map(\.id) + saved.recipes.map(\.id))
        guard !ids.isEmpty else { return }
        if let a = try? await remote.ratings(ids: Array(Set(ids)), token: subscription.serverToken) {
            ratings = a
            restoreLocalRatings()
        }
    }

    /// The first month of the child's stage: the server ranks by band, and the
    /// exact age never leaves the phone.
    private var ageBand: Int { AgeStage.of(activeProfile.ageMonths).min }

    /// Rates a recipe. Without an account the note stays on this phone: the
    /// shared ranking needs one, or a single person could vote a hundred times.
    func rate(_ recipeID: String, note: Int?) async {
        local.writeLocalRating(recipeID, note: note)
        let mine = note
        let shared = ratings[recipeID]
        ratings[recipeID] = RatingSummary(votes: shared?.votes ?? 0,
                                           average: shared?.average, myRating: mine)
        guard let token = subscription.serverToken else { return }
        do {
            let a = try await remote.rate(recipeID, note: note, ageMonths: ageBand, token: token)
            ratings[recipeID] = a
        } catch RepositoryError.network(401) {
            /* The session ran out: the note stays here until the next sign-in. */
            subscription.clearToken()
        } catch {
            syncMessage = String(localized: "The rating couldn’t be saved. Try again later.")
        }
    }

    /// Local notes, restored under the shared summary when there is one.
    func restoreLocalRatings() {
        for (id, note) in local.readLocalRatings() where ratings[id]?.myRating == nil {
            let shared = ratings[id]
            ratings[id] = RatingSummary(votes: shared?.votes ?? 0,
                                        average: shared?.average, myRating: note)
        }
    }

    /// The ranking for the child's age. The bodies that come with it join the
    /// pool, so a ranked recipe opens and is found by search.
    func loadTopRated() async {
        let token = await entitlementToken()
        guard let r = try? await remote.topRated(ageMonths: ageBand, token: token) else { return }
        topRated = r.recipes
        ratingThreshold = r.threshold
        let bodiesBefore = recipes.filter(\.hasBody).count
        mergeBodies(r.recipes.filter(\.hasBody))
        #if NUMMLY_SIDELOAD
        if testPass { mergeBodies(missingBodies.compactMap { Resources.bundledBody($0) }) }
        #endif
        if recipes.filter(\.hasBody).count != bodiesBefore { recompute() }
    }

    /// The verdict for any recipe: adapted when the body is here, from the
    /// catalogue's matrix when it is not.
    func resultFor(_ recipe: Recipe) -> AdaptedRecipe? {
        if let existing = indexAdapted[recipe.id] { return existing }
        guard recipe.hasBody else { return liteResult(for: recipe) }
        return try? engine?.adapt(recipe, for: activeProfile)
    }

    /// What the sequence may serve: nothing the engine cannot adapt for this
    /// child, nothing under their age. A category the filter would empty
    /// falls back on the whole pool rather than on an empty day.
    var servablePool: [Recipe] { servablePool(for: activeProfile) }

    /// The same filter for any profile — the onboarding previews a week for
    /// a child that is not saved yet.
    func servablePool(for profile: ChildProfile) -> [Recipe] {
        let ok = recipes.filter { card in
            guard card.minAgeMonths <= profile.ageMonths else { return false }
            guard let matrix = card.adaptability else { return true }
            return !profile.allergens.contains { matrix[$0] == "not_adaptable" }
        }
        let meals = ok.filter(\.isMeal), snacks = ok.filter(\.isSnack)
        return meals.isEmpty || snacks.isEmpty ? recipes : ok
    }

    /// The first days of the week this child would get: what the onboarding
    /// shows before asking for money. Real sequence, real pool, no picture.
    func weekPreview(for profile: ChildProfile, days: Int = 3) -> [(day: Int, recipes: [Recipe])] {
        let start = weekStart(0)
        /* The same pool the parent will actually get: without a subscription
         * the week draws from the free recipes. */
        let picks = sequence.picks(from: start, to: start + days - 1,
                                   pool: servablePool(for: profile), history: [:],
                                   freeOnly: !subscribed)
        return (0..<days).map { d in
            let p = picks[start + d]
            let ids = [p?.meal, p?.snack].compactMap { $0 }
            return (day: d, recipes: ids.compactMap { recipeByID($0) })
        }
    }

    /// Next week as a subscriber gets it, for the offer: each day's meal and
    /// snack, in order.
    func nextWeek(for profile: ChildProfile) -> [Recipe] {
        let start = weekStart(1)
        let picks = sequence.picks(from: start, to: start + 6, pool: servablePool(for: profile),
                                   history: history, freeOnly: false)
        return (start...(start + 6)).flatMap { d in [picks[d]?.meal, picks[d]?.snack] }
            .compactMap { $0 }
            .compactMap { recipeByID($0) }
    }

    // MARK: - What the Family tab says about each child

    /// The figures the Family tab shows: all computed from what the app
    /// already knows, nothing estimated.
    struct ChildFigures: Sendable {
        var asIsThisWeek = 0
        var adaptedThisWeek = 0
        var cookedThisWeek = 0
        var plannedThisWeek = 0
        /// Monday first: each dish of the day, its verdict and whether it is cooked.
        var dishesByDay: [[PlannedDish]] = []

        struct PlannedDish: Sendable {
            let status: RecipeStatus
            let cooked: Bool
        }
    }

    func figures(for profile: ChildProfile) -> ChildFigures {
        var f = ChildFigures()
        /* This week's split, from the cards' matrices so a locked body still
         * counts. Only the active child has a plan; the others get the
         * week the sequence would give them. */
        let isActive = profile.id == activeProfile.id
        let days: [[Recipe]] = isActive
            ? (0..<7).map { recipes(on: $0) }
            : weekPreview(for: profile, days: 7).map(\.recipes)
        let week = days.flatMap { $0 }
        f.dishesByDay = days.map { day in
            day.map { r in
                ChildFigures.PlannedDish(status: liteResult(for: r, profile: profile)?.status ?? .unknown,
                                         cooked: isActive && cooked.contains(r.id))
            }
        }
        for r in week {
            guard let v = liteResult(for: r, profile: profile) else { continue }
            f.plannedThisWeek += 1
            if v.status == .asIs { f.asIsThisWeek += 1 } else if v.status == .adapted { f.adaptedThisWeek += 1 }
        }
        if isActive { f.cookedThisWeek = week.filter { cooked.contains($0.id) }.count }
        return f
    }

    /// Everyone at the table: the youngest age, every allergen combined, and
    /// how many recipes serve all of them.
    struct TableFigures: Sendable {
        var youngestMonths = 0
        var allergens: [String] = []
        var safeForAll = 0
        var needASwap = 0
    }

    var tableFigures: TableFigures {
        var t = TableFigures()
        guard !profiles.isEmpty else { return t }
        let family = ChildProfile.family(profiles)
        t.youngestMonths = family.ageMonths
        t.allergens = family.allergens
        for r in servablePool(for: family) {
            guard let v = liteResult(for: r, profile: family) else { continue }
            if v.status == .asIs { t.safeForAll += 1 } else if v.status == .adapted { t.needASwap += 1 }
        }
        return t
    }

    /// A verdict for a card without a body, from the catalogue's matrix: the
    /// worst answer among the child's allergens. Locked days stay honest.
    func liteResult(for card: Recipe) -> AdaptedRecipe? { liteResult(for: card, profile: activeProfile) }

    func liteResult(for card: Recipe, profile: ChildProfile) -> AdaptedRecipe? {
        guard let matrix = card.adaptability, engine != nil else { return nil }
        let answers = profile.allergens.compactMap { matrix[$0] }
        let status: RecipeStatus = answers.contains("not_adaptable") ? .notAdaptable
            : answers.contains("adapted") ? .adapted : .asIs
        return AdaptedRecipe(id: card.id, name: card.name, status: status, swapCount: 0,
                             ingredients: [], alerts: [], steps: [])
    }

    /// The copy with a body wins: a saved recipe stays whole after its card
    /// in the pool went back to locked.
    func pairFor(for id: String) -> (recipe: Recipe, result: AdaptedRecipe)? {
        let copies = [recipeByID(id), topRated.first { $0.id == id }, saved.recipes.first { $0.id == id }]
            .compactMap { $0 }
        guard let r = copies.first(where: \.hasBody) ?? copies.first, let res = resultFor(r) else { return nil }
        return (r, res)
    }

    /// Weeks rotate: photos outside the window and not saved no longer need to
    /// take up disk space.
    private func prunePhotos() async {
        var keep = Set<String>()
        for r in recipes + saved.recipes + topRated {
            if let f = r.image { keep.insert(f) }
            /* The thumbnail is a separate file: it is kept too. */
            if let t = r.thumb { keep.insert(t) }
        }
        await PhotoCache.shared.prune(keeping: keep)
    }

    // MARK: - Lookups

    var knownAllergens: [Allergen] { engine?.base?.allergens ?? [] }

    /// An allergen family's name, in the phone's language.
    func allergenName(_ id: String) -> String { Format.translated(engine?.allergenName(id) ?? id) }

    func allergenNames(_ ids: [String]) -> [String] { ids.map { allergenName($0).lowercased() } }

    func definition(_ id: String) -> IngredientDefinition? { engine?.catalogue[id] }

    // MARK: - Scanner

    func evaluateLabel(_ text: String) throws -> ProductVerdict {
        guard let engine else { throw EngineError.exception("engine unavailable") }
        return try engine.evaluateLabel(text, avoiding: activeProfile.allergens)
    }

    func lookUpProduct(code: String) async throws -> GroceryProduct {
        try await remote.product(code: code)
    }

    // MARK: - Account

    /// A session exists: ratings go to the shared ranking.
    var signedIn: Bool { subscription.serverToken != nil }

    /// What went wrong with the last sign-in or deletion.
    var accountMessage: String?

    /// Apple's identifier for this user and app, kept to ask Apple whether
    /// the sign-in still stands.
    private static let appleUserKey = "nummly.appleUser"

    /// Opens a session from Sign in with Apple, then sends the notes kept on
    /// this phone so they join the shared ranking.
    func signIn(identityToken: String, nonce: String, authorizationCode: String?, appleUser: String) async {
        do {
            let session = try await remote.signIn(identityToken: identityToken, nonce: nonce,
                                                  authorizationCode: authorizationCode)
            subscription.setToken(session.token)
            Keychain.write(appleUser, for: Self.appleUserKey)
            accountMessage = nil
            for (id, note) in local.readLocalRatings().prefix(50) {
                _ = try? await remote.rate(id, note: note, ageMonths: ageBand, token: session.token)
            }
            await loadRatings()
        } catch {
            accountMessage = String(localized: "Sign in with Apple didn’t go through. Try again in a moment.")
        }
    }

    /// Ends the session. Ratings already sent stay in the ranking; the notes
    /// on this phone stay too.
    func signOut() async {
        if let token = subscription.serverToken { try? await remote.signOut(token: token) }
        subscription.clearToken()
        Keychain.delete(Self.appleUserKey)
        accountMessage = nil
        await loadRatings()
    }

    /// Sign in with Apple can be stopped for Nummly in the iPhone's settings;
    /// the session here ends with it. The server hears it from Apple and
    /// deletes the account.
    func checkAppleCredential() async {
        guard signedIn, let user = Keychain.read(Self.appleUserKey) else { return }
        let state = try? await ASAuthorizationAppleIDProvider().credentialState(forUserID: user)
        guard state == .revoked || state == .notFound else { return }
        subscription.clearToken()
        Keychain.delete(Self.appleUserKey)
        await loadRatings()
    }

    /// Deletes the account and every rating it sent. Profiles and saved
    /// recipes were never on the server and stay on this phone.
    func deleteAccount() async {
        guard let token = subscription.serverToken else { return }
        do {
            try await remote.deleteAccount(token: token)
            subscription.clearToken()
            Keychain.delete(Self.appleUserKey)
            accountMessage = nil
            await loadRatings()
        } catch RepositoryError.network(401) {
            /* The session ended: sign in again, and Delete account deletes. */
            subscription.clearToken()
            accountMessage = String(localized: "Your session has ended. Sign in with Apple again, then delete the account.")
        } catch {
            accountMessage = String(localized: "The account couldn’t be deleted. Check your connection and try again.")
        }
    }

    /// After a purchase: the account is linked when there is one, then access
    /// is read again from the server, which verifies the signed transaction.
    func linkPurchase(_ jws: String) async {
        if let token = subscription.serverToken,
           let r = try? await remote.linkTransaction(jws, token: token), let a = r.subscribed {
            serverSubscribed = a
        }
        await sync()
    }

    /// Restores the App Store purchases, then reads access again.
    func restorePurchases() async {
        await subscription.restore()
        await sync()
    }

}

// MARK: - Search

/// Where a search result comes from, for its section heading.
enum SearchSource: Hashable {
    case thisWeek, lastWeek, saved, topRated

    var heading: String {
        switch self {
        case .thisWeek: return String(localized: "This week")
        case .lastWeek: return String(localized: "Last week")
        case .saved: return String(localized: "Saved")
        case .topRated: return String(localized: "Top rated")
        }
    }
}

// MARK: - Shared formatting

enum Format {
    /// A word from the data (an allergen family, a category) in the phone's
    /// language, when Localizable.strings has it.
    static func translated(_ word: String) -> String {
        Bundle.main.localizedString(forKey: word, value: word, table: nil)
    }

    /// One decimal at most, with the separator of the phone's locale.
    static func number(_ v: Double) -> String {
        v.formatted(.number.grouping(.never).precision(.fractionLength(0...1)))
    }

    /// "milk, eggs and peanuts" rather than "milk, eggs, peanuts": the joining
    /// word is localised: French needs "et", English "and".
    static func list(_ items: [String]) -> String {
        guard items.count > 1 else { return items.first ?? "" }
        let conjunction = String(localized: "and", comment: "joins the last two items of a list")
        return items.dropLast().joined(separator: ", ") + " " + conjunction + " " + (items.last ?? "")
    }

    static func age(_ months: Int) -> String {
        if months < 24 { return String(localized: "\(months) months") }
        let years = months / 12
        let rest = months % 12
        return rest == 0 ? String(localized: "\(years) years")
                         : String(localized: "\(years) years \(rest) months")
    }
}
