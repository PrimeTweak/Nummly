// RecipeDetailScreen.swift A recipe: its photo, the adapted ingredients,
// the steps and the button into cooking mode.

import SwiftUI

struct RecipeDetailScreen: View {
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var cooking = false
    @State private var showAbout = false
    @State private var openRule: AdaptedIngredient?
    let recipe: Recipe
    let result: AdaptedRecipe
    let firstName: String

    /// The photo runs to the top of the screen and the content scrolls under
    /// the floating controls; a gradient keeps the status bar legible.
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ZStack(alignment: .bottomLeading) {
                    /* A dark field in every theme: the text over it is white. */
                    ZStack {
                        Tone.heroField
                        RecipeVisual(recipe: recipe, result: result,
                                     drawingBackground: false)
                            .frame(height: Layout.detailPhoto)
                            .frame(maxWidth: .infinity)
                    }
                    .frame(height: Layout.detailPhoto)
                    .frame(maxWidth: .infinity)
                    .clipped()
                    .overlay { PhotoScrim() }

                    VStack(alignment: .leading, spacing: 0) {
                        /* The child is named in the verdict pill and the
                         * ingredients header, not here. */
                        Text(recipe.subtitle)
                            .eyebrow(Tone.heroAccent)
                            .shadow(color: .black.opacity(0.6), radius: 8)

                        Text(recipe.name)
                            .scaledFont(Type.display)
                            .foregroundStyle(.white)
                            .shadow(color: .black.opacity(0.55), radius: 20)
                            .padding(.top, 8)

                        /* The photo note shares the verdict pill's line and
                         * glass, bottoms aligned. */
                        HStack(alignment: .bottom) {
                            VerdictPill(result: result, firstName: firstName)
                            Spacer(minLength: 8)
                            if result.status != .asIs, recipe.image != nil {
                                Text("original recipe")
                                    .scaledFont(Type.micro)
                                    .foregroundStyle(Tone.text2)
                                    .padding(.horizontal, 13)
                                    .padding(.vertical, 9)
                                    .glass(Capsule())
                            }
                        }
                        .padding(.top, 14)
                    }
                    .padding(.horizontal, Layout.gutter)
                    .padding(.bottom, 22)
                }

                VStack(alignment: .leading, spacing: 0) {
                    ingredientList
                    alerts
                    preparationBlock
                    RatingBlock(recipe: recipe)
                    /* A dish of this week, not cooked yet, can give its place. */
                    if app.weekRecipes.contains(where: { $0.id == recipe.id }) && !app.cooked.contains(recipe.id) {
                        SwapDishRow(recipe: recipe, swapped: { dismiss() })
                    }
                    ChildNoteCard(recipe: recipe)
                    provenanceBlock
                    noticeRow
                }
                .padding(.horizontal, Layout.gutter)
                .padding(.top, 4)
            }
            .padding(.bottom, 16)
        }
        .background(Tone.canvas.ignoresSafeArea())
        .ignoresSafeArea(.container, edges: .top)

        /* An inset, so the content ends above the button. */
        .safeAreaInset(edge: .bottom) { startButton }
        /* The system Back button. Save sits in the toolbar: on iOS 26 an
         * overlay drawn in the bar area receives no touch. */
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                SaveButton(recipe: recipe)
            }
        }
        .toolbarBackground(.hidden, for: .navigationBar)
        .sheet(isPresented: $showAbout) { AboutScreen() }
        .sheet(item: $openRule) { item in
            SubstitutionRuleSheet(item: item)
        }
        .navigationDestination(isPresented: $cooking) {
            CookingMode(recipe: recipe, result: result, firstName: firstName)
        }
    }

    /* The adjusted list: a swapped line carries an amber tag naming what it
     * replaces. */
    private var ingredientList: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(String(format: String(localized: "For %@"), firstName))
                    .eyebrow()
                Spacer(minLength: 0)
                Text(String(format: String(localized: "%lld items"),
                            result.ingredients.count))
                    .scaledFont(Type.micro)
                    .foregroundStyle(Tone.text3)
            }
            .padding(.top, 22)
            .padding(.bottom, 4)

            ForEach(result.ingredients) { item in
                IngredientLine(item: item) {
                    if item.status == .swapped { openRule = item }
                }
            }
        }
    }

    /// Start cooking: the page's one button, into cooking mode.
    private var startButton: some View {
        Button("Start cooking") { cooking = true }
        .buttonStyle(PrimaryButton(height: 58))
        .padding(.horizontal, 20)
        .padding(.bottom, 26)
        .padding(.top, 40)
        /* The fade runs edge to edge, past the button's margins. */
        .frame(maxWidth: .infinity)
        .background {
            LinearGradient(
                stops: [.init(color: Tone.canvas.opacity(0), location: 0),
                        .init(color: Tone.canvas.opacity(0.55), location: 0.28),
                        .init(color: Tone.canvas.opacity(0.92), location: 0.55),
                        .init(color: Tone.canvas, location: 0.78)],
                startPoint: .top, endPoint: .bottom)
                .allowsHitTesting(false)
                .ignoresSafeArea(edges: .bottom)
        }
    }

    // MARK: - Sections

    @ViewBuilder
    private var alerts: some View {
        let list = result.nonBlockingAlerts
        if !list.isEmpty {
            VStack(spacing: 8) {
                /* The level's colour on the symbol and the wash; the words
                 * stay in ink for contrast. */
                ForEach(list) { a in
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: a.level.symbol)
                            .scaledFont(Type.secondary, weight: .semibold)
                            .foregroundStyle(a.level.color)
                            .frame(width: 18)
                            .padding(.top, 1)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(a.level.label)
                                .scaledFont(Type.label)
                                .kerning(0.5)
                            Text(a.message)
                                .scaledFont(Type.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .foregroundStyle(Tone.text)
                    }
                    .padding(13)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(a.level.color.opacity(0.08),
                                in: RoundedRectangle(cornerRadius: Layout.mediumRadius, style: .continuous))
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    /// The steps, set on the page rather than in a card.
    private var preparationBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("Preparation").eyebrow()
                Spacer(minLength: 0)
                Text(String(format: String(localized: "%lld steps"), result.steps.count))
                    .scaledFont(Type.micro)
                    .foregroundStyle(Tone.text3)
            }
            .padding(.top, 26)
            .padding(.bottom, 4)

            ForEach(Array(result.steps.enumerated()), id: \.offset) { index, step in
                HStack(alignment: .top, spacing: 13) {
                    Text("\(index + 1)")
                        .scaledFont(Type.title, weight: .bold, design: .default)
                        .kerning(-0.6)
                        .monospacedDigit()
                        .foregroundStyle(Tone.text3)
                        .frame(width: 26, alignment: .leading)

                    VStack(alignment: .leading, spacing: 5) {
                        Text(step)
                            .scaledFont(Type.body)
                            .foregroundStyle(Tone.text)
                            .fixedSize(horizontal: false, vertical: true)

                        /* A duration in a step becomes an outlined pill. */
                        if let minutes = Self.duration(in: step) {
                            Label(minutes, systemImage: "timer")
                                .scaledFont(Type.label)
                                .monospacedDigit()
                                .foregroundStyle(Tone.swap)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .overlay { Capsule().strokeBorder(Tone.swap.opacity(0.45), lineWidth: 1) }
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 11)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Step \(index + 1). \(step)")

                if index < result.steps.count - 1 {
                    Divider().overlay(Tone.hairline).padding(.leading, 39)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The duration written in a step, if any: "for 18 to 20 minutes",
    /// "18–20 min" or "18-20 min".
    static func duration(in step: String) -> String? {
        let pattern = #"(\d+)(?:\s*(?:to|\x{2013}|-)\s*(\d+))?\s*(?:min|minute)"#
        guard let r = step.range(of: pattern, options: .regularExpression) else { return nil }
        let numbers = String(step[r]).split(whereSeparator: { !$0.isNumber }).map(String.init)
        guard let first = numbers.first else { return nil }
        if numbers.count > 1 { return "\(first)–\(numbers[1]) min" }
        return "\(first) min"
    }

    /// The notices as one row; a tap opens About, which holds the full text.
    private var noticeRow: some View {
        Button { showAbout = true } label: {
            HStack(spacing: 9) {
                Image(systemName: "info")
                    .scaledFont(Type.label, weight: .bold)
                    .foregroundStyle(Tone.text3)
                    .frame(width: 22, height: 22)
                    .background(Tone.text3.opacity(0.14), in: Circle())
                VStack(alignment: .leading, spacing: 1) {
                    Text("Not medical advice")
                        .scaledFont(Type.caption, weight: .medium)
                        .foregroundStyle(Tone.text)
                    Text(recipe.image != nil
                         ? "Photo for illustration · swaps from versioned tables"
                         : "Swaps and age guidance from versioned tables")
                        .scaledFont(Type.note)
                        .foregroundStyle(Tone.text3)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 6)
                Image(systemName: "chevron.right")
                    .scaledFont(Type.micro, weight: .semibold)
                    .foregroundStyle(Tone.text3)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Tone.text.opacity(0.035),
                        in: RoundedRectangle(cornerRadius: Layout.mediumRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Layout.mediumRadius, style: .continuous)
                    .strokeBorder(Tone.hairline, lineWidth: 0.5)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .padding(.top, 18)
    }

    @ViewBuilder
    private var provenanceBlock: some View {
        if let p = recipe.source {
            VStack(alignment: .leading, spacing: 5) {
                Text("Source")
                    .eyebrow()
                Text(p.source)
                    .scaledFont(Type.caption, design: .monospaced)
                    .foregroundStyle(Tone.text)
                if let url = p.url, !url.isEmpty {
                    Text(url)
                        .scaledFont(Type.note, design: .monospaced)
                        .foregroundStyle(Tone.text3)
                }
                Text("Licence: \(p.license)")
                    .scaledFont(Type.note)
                    .foregroundStyle(Tone.text3)
            }
            .padding(17)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Tone.text.opacity(0.04),
                        in: RoundedRectangle(cornerRadius: Layout.mediumRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Layout.mediumRadius, style: .continuous)
                    .strokeBorder(Tone.hairline, lineWidth: 1)
            }
        }
    }
}

// MARK: - Ingredient line

/// Quantity and name; a swapped line adds an amber tag naming what it
/// replaces, the ratio, and opens the rule behind the swap.
struct IngredientLine: View {
    let item: AdaptedIngredient
    var tap: () -> Void = {}

    private var swapped: Bool { item.status == .swapped }

    var body: some View {
        Button(action: tap) {
            HStack(alignment: .top, spacing: 13) {
                /* Text2: a quantity someone measures with stays legible. */
                Text(item.displayQuantity)
                    .scaledFont(Type.caption, design: .monospaced)
                    .foregroundStyle(Tone.text2)
                    .frame(width: 66, alignment: .leading)

                VStack(alignment: .leading, spacing: 4) {
                    Text(item.toName ?? item.name)
                        .scaledFont(Type.body)
                        .foregroundStyle(swapped ? Tone.swap : Tone.text)
                        .multilineTextAlignment(.leading)
                    if let ratio = item.ratio, swapped {
                        Text(ratio)
                            .scaledFont(Type.note)
                            .foregroundStyle(Tone.text3)
                    }
                    if let prep = item.prep {
                        Text(prep)
                            .scaledFont(Type.note, weight: .semibold)
                            .foregroundStyle(Tone.swap)
                    }
                }

                Spacer(minLength: 6)

                if swapped {
                    Text(String(format: String(localized: "REPLACES %@"),
                                item.name.uppercased()))
                        .scaledFont(Type.label)
                        .kerning(0.6)
                        .foregroundStyle(Tone.swap)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .overlay {
                            Capsule().strokeBorder(Tone.swap.opacity(0.35), lineWidth: 1)
                        }
                        .padding(.top, 2)

                    /* Shows that a swapped row opens. */
                    Image(systemName: "chevron.right")
                        .scaledFont(Type.micro, weight: .semibold)
                        .foregroundStyle(Tone.swap)
                        .padding(.top, 4)
                }
            }
            .padding(.vertical, 11)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!swapped)
    }
}

// MARK: - The rule behind a swap

/// The rule behind a swap: what was taken out, what was put in, why, and
/// every option the table holds with its ratio and minimum age.
struct SubstitutionRuleSheet: View {
    let item: AdaptedIngredient
    @Environment(AppState.self) private var app

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                /* Stacked and labelled, so it holds at any length. */
                Text("Taken out").eyebrow()
                Text(item.name)
                    .scaledFont(Type.heading)
                    .foregroundStyle(Tone.text2)
                    .strikethrough(true, color: Tone.text3)
                    .padding(.top, 3)

                Text("Put in").eyebrow().padding(.top, 13)
                Text(item.toName ?? "")
                    .scaledFont(Type.title, weight: .semibold)
                    .foregroundStyle(Tone.swap)
                    .padding(.top, 3)

                /* The ratio sits under the substitute it belongs to. */
                if let ratio = item.ratio {
                    Text(ratio)
                        .scaledFont(Type.note)
                        .foregroundStyle(Tone.text2)
                        .padding(.top, 4)
                }

                if let reason = item.reason {
                    rule
                    Text(String(format: String(localized: "Why it is out for %@"),
                                app.activeProfile.name))
                        .eyebrow()
                    Text(reason)
                        .scaledFont(Type.secondary)
                        .foregroundStyle(Tone.text)
                        .padding(.top, 6)
                }

                rule

                Text("All the choices").eyebrow().padding(.bottom, 8)

                ForEach(app.substitutionOptions(for: item.name,
                                                 chosen: item.toName), id: \.name) { opt in
                    HStack(alignment: .firstTextBaseline, spacing: 9) {
                        Image(systemName: "checkmark")
                            .scaledFont(Type.micro, weight: .bold)
                            .foregroundStyle(opt.chosen ? Tone.swap : .clear)
                            .frame(width: 12, alignment: .leading)
                        Text(opt.name)
                            .scaledFont(Type.secondary, weight: opt.chosen ? .semibold : .regular)
                            .foregroundStyle(opt.chosen ? Tone.swap : Tone.text)
                        Spacer(minLength: 8)
                        Text(opt.detail)
                            .scaledFont(Type.note)
                            .foregroundStyle(Tone.text2)
                            .multilineTextAlignment(.trailing)
                    }
                    .padding(.vertical, 8)
                    Divider().overlay(Tone.hairline)
                }

                Text("These tables ship with the app and work offline. They are free for everyone, subscribed or not.")
                    .scaledFont(Type.note)
                    .foregroundStyle(Tone.text3)
                    .lineSpacing(2)
                    .padding(.top, 22)
            }
            .padding(.horizontal, Layout.gutter)
            /* Clear of the drag indicator, which is drawn over the sheet. */
            .padding(.top, 26)
            .padding(.bottom, 40)
        }
        .background(Tone.canvas)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private var rule: some View {
        Rectangle().fill(Tone.hairline)
            .frame(height: 1)
            .padding(.vertical, 16)
    }
}
