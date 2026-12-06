// SearchScreen.swift
// Search across what this account can open, from the magnifier on every tab.

import SwiftUI
/* UIImpactFeedbackGenerator. */
import UIKit

private typealias Dish = (recipe: Recipe, result: AdaptedRecipe)

/// The search destination behind `Tab(role: .search)`: iOS owns the transition
/// from the floating island into a search field — that is what the role is
/// for.
struct SearchScreen: View {
    @Environment(AppState.self) private var app
    @Environment(\.navigate) private var navigate

    @State private var query = ""
    /// The quick filter narrowing the list before anything is typed.
    @State private var pickedFilter: SearchFilter?

    var body: some View {
        let sections = scoped
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if SearchText.stems(query).isEmpty {
                    zeroState(sections)
                } else {
                    let found = results(in: sections)
                    if found.isEmpty {
                        noResults(sections)
                    } else {
                        resultList(found)
                    }
                }
            }
            .padding(.bottom, 24)
        }
        .background(Tone.canvas.ignoresSafeArea())
        /* The system field, not one of ours. `Tab(role: .search)` places it
         * and animates it, with its own clear button. */
        .searchable(text: $query, prompt: Text("Recipes and ingredients"))
        .navigationTitle("Search")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// Every recipe search may reach, with its verdict, by section.
    private var scoped: [(source: SearchSource, dishes: [Dish])] {
        app.searchSections.compactMap { section -> (source: SearchSource, dishes: [Dish])? in
            let dishes: [Dish] = section.recipes.compactMap { r in
                app.resultFor(r).map { (recipe: r, result: $0) }
            }
            return dishes.isEmpty ? nil : (source: section.source, dishes: dishes)
        }
    }

    // MARK: - Before typing

    /// Filters to tap, ingredients to search by, the last searches, then the
    /// week — or what the filter keeps.
    @ViewBuilder
    private func zeroState(_ sections: [(source: SearchSource, dishes: [Dish])]) -> some View {
        let all = sections.flatMap(\.dishes)
        let tonight = Set(app.recipes(on: WeekDay.today).map(\.id))
        let bought = app.checkedItems
        let filters = SearchFilter.allCases.filter { f in
            all.contains { keeps(f, $0, tonight: tonight, bought: bought) }
        }
        let active = activeFilter(among: filters)
        let ingredients = commonIngredients(all, limit: 6)

        if !filters.isEmpty {
            groupTitle("Quick filters")
            WrappingRow(spacing: 7, lineSpacing: 7) {
                ForEach(filters, id: \.self) { filterChip($0, on: $0 == active) }
            }
            .padding(.horizontal, Layout.gutter)
        }

        if !ingredients.isEmpty {
            groupTitle("Search by ingredient")
            WrappingRow(spacing: 7, lineSpacing: 7) {
                ForEach(ingredients, id: \.self) { wordChip($0) }
            }
            .padding(.horizontal, Layout.gutter)
        }

        if !app.recentSearches.isEmpty {
            groupTitle("Recent")
            WrappingRow(spacing: 7, lineSpacing: 7) {
                ForEach(app.recentSearches, id: \.self) { wordChip($0, symbol: "clock.arrow.circlepath") }
            }
            .padding(.horizontal, Layout.gutter)
        }

        if let active {
            let kept = all.filter { keeps(active, $0, tonight: tonight, bought: bought) }
            sectionHeader(label(active), count: kept.count)
            rows(kept)
        } else if let week = sections.first(where: { $0.source == .thisWeek }) {
            sectionHeader(SearchSource.thisWeek.heading, count: week.dishes.count)
            rows(week.dishes)
        }
    }

    /// The picked filter, while it still keeps something.
    private func activeFilter(among filters: [SearchFilter]) -> SearchFilter? {
        guard let picked = pickedFilter, filters.contains(picked) else { return nil }
        return picked
    }

    private func label(_ f: SearchFilter) -> String {
        switch f {
        case .tonight: return String(localized: "Tonight")
        case .ready:
            let name = app.activeProfile.firstName
            return name.isEmpty ? String(localized: "Ready as is")
                                : String(format: String(localized: "Ready for %@"), name)
        case .quick: return String(localized: "Under 20 min")
        case .snacks: return String(localized: "Snacks")
        case .meals: return String(localized: "Meals")
        case .fromList: return String(localized: "From your list")
        }
    }

    private func keeps(_ f: SearchFilter, _ d: Dish, tonight: Set<String>, bought: Set<String>) -> Bool {
        switch f {
        case .tonight: return tonight.contains(d.recipe.id)
        case .ready: return d.result.status == .asIs
        case .quick: return (d.recipe.timeMinutes ?? 99) <= 20
        case .snacks: return d.recipe.isSnack
        case .meals: return d.recipe.isMeal
        case .fromList:
            /* Recipes whose ingredients are mostly already ticked off the list. */
            let names = d.result.ingredients.map { $0.name.lowercased() }
            guard names.count >= 2 else { return false }
            return names.filter { bought.contains($0) }.count * 2 >= names.count
        }
    }

    /// The ingredients that come back most across what search reaches, minus
    /// the ones nobody looks for: oils, water, salt, raising agents, sugar.
    private func commonIngredients(_ dishes: [Dish], limit: Int) -> [String] {
        var counts: [String: Int] = [:]
        var order: [String] = []
        for d in dishes {
            for i in d.result.ingredients where !Self.quietRoles.contains(i.role) {
                let name = i.toName ?? i.name
                if counts[name] == nil { order.append(name) }
                counts[name, default: 0] += 1
            }
        }
        let ranked = order.sorted { counts[$0, default: 0] > counts[$1, default: 0] }
        return Array(ranked.prefix(limit))
    }

    private static let quietRoles: Set<String> = ["fat", "liquid", "seasoning", "leavening", "sweetener"]

    // MARK: - Typing

    /// What matches every word typed, by section.
    private func results(in sections: [(source: SearchSource, dishes: [Dish])])
        -> [(source: SearchSource, hits: [SearchHit])] {
        let stems = SearchText.stems(query)
        return sections.compactMap { section -> (source: SearchSource, hits: [SearchHit])? in
            let hits = section.dishes.compactMap { SearchText.hit($0.recipe, $0.result, stems: stems) }
            return hits.isEmpty ? nil : (source: section.source, hits: hits)
        }
    }

    @ViewBuilder
    private func resultList(_ found: [(source: SearchSource, hits: [SearchHit])]) -> some View {
        let total = found.reduce(0) { $0 + $1.hits.count }
        Text(total == 1 ? String(localized: "1 result")
                        : String(format: String(localized: "%lld results"), total))
            .eyebrow()
            .padding(.horizontal, Layout.gutter)
            .padding(.top, 18)

        ForEach(found, id: \.source) { section in
            sectionHeader(section.source.heading, count: section.hits.count)
            ForEach(section.hits, id: \.recipe.id) { hit in
                Button {
                    app.rememberSearch(query)
                    navigate(.recipe(hit.recipe.id))
                } label: {
                    RecipeRow(recipe: hit.recipe, result: hit.result,
                              highlight: query, matchedIngredient: hit.ingredient)
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Nothing found

    /// Never a dead end: what was searched, where search looks, and
    /// ingredients that will find something.
    @ViewBuilder
    private func noResults(_ sections: [(source: SearchSource, dishes: [Dish])]) -> some View {
        let reach: LocalizedStringKey = app.subscribed
            ? "Search covers this week, last week, your saved recipes and the top rated. Try an ingredient instead:"
            : "Search covers this week and your saved recipes. Try an ingredient instead:"
        let suggestions = commonIngredients(sections.flatMap(\.dishes), limit: 3)

        VStack(spacing: 10) {
            Miette(pose: .search, size: 112)
            Text(String(format: String(localized: "No “%@” in your recipes"),
                        query.trimmingCharacters(in: .whitespaces)))
                .scaledFont(Type.title)
                .foregroundStyle(Tone.text)
                .multilineTextAlignment(.center)
            Text(reach)
                .scaledFont(Type.body)
                .foregroundStyle(Tone.text2)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if !suggestions.isEmpty {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 7) {
                        ForEach(suggestions, id: \.self) { wordChip($0) }
                    }
                    WrappingRow(spacing: 7, lineSpacing: 7) {
                        ForEach(suggestions, id: \.self) { wordChip($0) }
                    }
                }
                .padding(.top, 6)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 24)
        .padding(.top, 34)
    }

    // MARK: - Pieces

    private func groupTitle(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .eyebrow()
            .padding(.horizontal, Layout.gutter)
            .padding(.top, 18)
            .padding(.bottom, 8)
            .accessibilityAddTraits(.isHeader)
    }

    private func sectionHeader(_ title: String, count: Int) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).eyebrow()
            Spacer(minLength: 0)
            Text(verbatim: "\(count)")
                .scaledFont(Type.micro)
                .foregroundStyle(Tone.text3)
        }
        .padding(.horizontal, Layout.gutter)
        .padding(.top, 18)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private func rows(_ dishes: [Dish]) -> some View {
        ForEach(dishes, id: \.recipe.id) { dish in
            Button { navigate(.recipe(dish.recipe.id)) } label: {
                RecipeRow(recipe: dish.recipe, result: dish.result)
            }
            .buttonStyle(.plain)
        }
    }

    /// A quick filter: tapped again, it lets go.
    private func filterChip(_ f: SearchFilter, on: Bool) -> some View {
        Button {
            withAnimation(.soft(0.22)) { pickedFilter = on ? nil : f }
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: f.symbol)
                Text(label(f))
            }
            .scaledFont(Type.caption, weight: .semibold)
            .foregroundStyle(on ? Tone.canvas : Tone.text)
            .padding(.horizontal, 11)
            .frame(height: 32)
            .background(on ? Tone.text : Tone.text.opacity(0.055), in: Capsule())
            .tapArea(32, .vertical)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? [.isSelected] : [])
    }

    /// An ingredient or a past search: tapped, it becomes the search.
    private func wordChip(_ word: String, symbol: String? = nil) -> some View {
        Button {
            query = word
        } label: {
            HStack(spacing: 5) {
                if let symbol {
                    Image(systemName: symbol)
                        .foregroundStyle(Tone.text3)
                }
                Text(word)
            }
            .scaledFont(Type.caption, weight: .semibold)
            .foregroundStyle(Tone.text)
            .padding(.horizontal, 11)
            .frame(height: 32)
            .background(Tone.cardTop, in: Capsule())
            .overlay { Capsule().strokeBorder(Tone.hairline, lineWidth: 1) }
            .tapArea(32, .vertical)
        }
        .buttonStyle(.plain)
    }
}

/// The quick filters: the four cuts Search always had, plus meals and snacks.
private enum SearchFilter: CaseIterable, Hashable {
    case tonight, ready, quick, snacks, meals, fromList

    var symbol: String {
        switch self {
        case .tonight: return "moon.stars"
        case .ready: return "checkmark.circle"
        case .quick: return "clock"
        case .snacks: return "popcorn"
        case .meals: return "fork.knife"
        case .fromList: return "cart"
        }
    }
}

/// A recipe that matched, and the ingredient that matched when its name did not.
struct SearchHit {
    let recipe: Recipe
    let result: AdaptedRecipe
    let ingredient: String?
}

/// How typed words meet recipes: case, accents, plurals and separators are
/// ignored, so "sweet potatoes", "Sweet-potato" and "eggs" all find theirs.
enum SearchText {
    /// Lowercase, no accents, and anything that is not a letter or a digit
    /// turned into a space: "Sweet-Potato" and "sweet_potato" both become
    /// "sweet potato".
    static func fold(_ text: String) -> String {
        let plain = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        return String(plain.map { $0.isLetter || $0.isNumber ? $0 : " " })
    }

    /// The words typed, without their plural ending. Empty until there are
    /// two characters to search with.
    static func stems(_ query: String) -> [String] {
        guard query.trimmingCharacters(in: .whitespaces).count > 1 else { return [] }
        return fold(query).split(separator: " ").map { (word) -> String in
            let w = String(word)
            if w.count > 4, w.hasSuffix("es") { return String(w.dropLast(2)) }
            if w.count > 3, w.hasSuffix("s") { return String(w.dropLast()) }
            return w
        }
    }

    /// A recipe matches when every word is in its name or its ingredients.
    static func hit(_ recipe: Recipe, _ result: AdaptedRecipe, stems: [String]) -> SearchHit? {
        guard !stems.isEmpty else { return nil }
        let name = fold(recipe.name)
        let ingredients = result.ingredients.flatMap { i in [i.name, i.toName].compactMap { $0 } }
        let haystack = ([name] + ingredients.map { fold($0) } + recipe.ingredients.map { fold($0.id) })
            .joined(separator: " ")
        guard stems.allSatisfy({ haystack.contains($0) }) else { return nil }

        let missing = stems.filter { !name.contains($0) }
        guard !missing.isEmpty else { return SearchHit(recipe: recipe, result: result, ingredient: nil) }
        let why = ingredients.first(where: { (ingredient: String) -> Bool in
            let folded = fold(ingredient)
            return missing.contains { folded.contains($0) }
        })
        return SearchHit(recipe: recipe, result: result, ingredient: why)
    }

    /// Marks what was typed in a text: the whole query when it appears as
    /// typed, otherwise each word.
    static func mark(_ typed: String, in text: inout AttributedString) {
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        let whole = typed.trimmingCharacters(in: .whitespaces)
        if !whole.isEmpty, let range = text.range(of: whole, options: options) {
            text[range].backgroundColor = highlight
            return
        }
        for stem in stems(typed) {
            if let range = text.range(of: stem, options: options) {
                text[range].backgroundColor = highlight
            }
        }
    }

    private static let highlight = Color(red: 1, green: 0.776, blue: 0.29).opacity(0.35)
}
