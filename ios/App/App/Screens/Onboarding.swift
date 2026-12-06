// Onboarding.swift The first run: the live demo, the child, the week and the
// offer.

import SwiftUI
/* For UIImpactFeedbackGenerator. */
import UIKit

struct OnboardingFlow: View {
    @Environment(AppState.self) private var app

    @State private var step = 0
    @State private var draft = ChildProfile.blank
    @State private var name = ""

    var body: some View {
        ZStack {
            Tone.canvas.ignoresSafeArea()

            switch step {
            case 0: LiveDemoStep(draft: $draft, next: { step = 1 })
            case 1: WhoStep(draft: $draft, name: $name, back: { step = 0 }, next: { step = 2 })
            case 2: WeekStep(draft: draft, name: name, back: { step = 1 }, next: { step = 3 })
            default: OfferStep(draft: draft, back: { step = 2 }, finish: finish)
            }
        }
        .animation(.soft(0.28), value: step)
    }

    private func finish() {
        draft.name = name.trimmingCharacters(in: .whitespaces).isEmpty
            ? String(localized: "My child") : name
        app.save(draft)
    }
}

/// The demo and the week again, for the child already saved. No name asked,
/// no offer.
struct ReplayDemo: View {
    @Environment(AppState.self) private var app
    let done: () -> Void
    @State private var step = 0
    @State private var draft = ChildProfile.blank

    var body: some View {
        ZStack {
            Tone.canvas.ignoresSafeArea()
            switch step {
            case 0: LiveDemoStep(draft: $draft, next: { step = 1 })
            default: WeekStep(draft: draft, name: draft.firstName, back: { step = 0 }, next: done)
            }
        }
        .animation(.soft(0.28), value: step)
        .onAppear { draft = app.activeProfile }
        /* A close button where a bar would put it, without a bar pushing the
         * demo down. */
        .overlay(alignment: .topTrailing) {
            Button(role: .close, action: done) {
                Image(systemName: "xmark")
                    .scaledFont(Type.heading, weight: .semibold)
                    .foregroundStyle(Tone.text)
                    .frame(width: Layout.tap, height: Layout.tap)
            }
            .buttonStyle(.plain)
            .glass(Circle())
            .padding(.trailing, 16)
            .accessibilityLabel(Text("Close"))
        }
    }
}

// MARK: - Step 1 — the demo

/// A real recipe adapted on screen before anything is asked: tap an allergen
/// and the card rewrites itself. The engine runs locally.
private struct LiveDemoStep: View {
    @Environment(AppState.self) private var app
    @Binding var draft: ChildProfile
    let next: () -> Void

    /// The recipe the demo adapts: pancakes, which carry milk, egg and
    /// wheat, so most taps produce a visible swap.
    private var demoRecipe: Recipe? {
        /* Only a recipe with a body can be adapted. Preferred: a photo, then
         * an allergen to swap. */
        let withBody = app.recipes.filter(\.hasBody)
        let swappable: (Recipe) -> Bool = { r in
            let ids = Set(r.ingredients.map(\.id))
            return ids.contains("cow_milk") || ids.contains("egg") || ids.contains("wheat_flour")
        }
        return withBody.first { $0.id == "fluffy-pancakes" && $0.image != nil }
            ?? withBody.first { $0.image != nil && swappable($0) }
            ?? withBody.first(where: swappable)
            ?? withBody.first
    }

    private var result: AdaptedRecipe? {
        guard let r = demoRecipe else { return nil }
        return app.adaptPreview(r, for: draft)
    }


    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                /* Pulled back so her raised arm lines up with the text. */
                Miette(pose: .hello, size: 64)
                    .padding(.leading, -8)
                    .padding(.bottom, 8)

                Text("Nothing to sign up for. Works without a signal.")
                    .eyebrow(Tone.brand)

                Text("What does your child avoid?")
                    .scaledFont(Type.display)
                    .foregroundStyle(Tone.text)
                    .padding(.top, 8)

                Text("Tap one — the recipe adapts.")
                    .scaledFont(Type.body)
                    .foregroundStyle(Tone.textSecondary)
                    .padding(.top, 8)

                if let r = demoRecipe, let res = result {
                    DemoCard(recipe: r, result: res)
                        .padding(.top, 14)
                } else {
                    /* The engine is still loading, or no body is here yet. */
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("Loading a recipe to adapt…")
                            .scaledFont(Type.secondary)
                            .foregroundStyle(Tone.text3)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .background(Tone.text.opacity(0.04),
                                in: RoundedRectangle(cornerRadius: Layout.cardRadius, style: .continuous))
                    .padding(.top, 20)
                }

                AllergenPad(selected: $draft.allergens, families: app.knownAllergens)
                    .padding(.top, 12)
            }
            .padding(.horizontal, Layout.gutter)
            .padding(.bottom, 16)
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 8) {
                Button(action: next) {
                    Text("Continue")
                        .scaledFont(Type.heading, weight: .semibold)
                        .frame(maxWidth: .infinity)
                        .frame(height: Layout.tapTarget + 6)
                }
                .buttonStyle(PrimaryButton())

                Text("Nothing leaves this device.")
                    .scaledFont(Type.secondary)
                    .foregroundStyle(Tone.textTertiary)
            }
            .padding(.horizontal, Layout.gutter)
            .padding(.bottom, 12)
            .softFooter()
        }
    }
}

/// The demo card: the recipe, its verdict and up to three swaps with their
/// reasons.
private struct DemoCard: View {
    let recipe: Recipe
    let result: AdaptedRecipe

    /* Split into parts: one body this size is too slow to type-check. A
     * thumbnail keeps the allergen pad on screen. */
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                /* Marked "original" once a swap is made: the photo shows the
                 * dish before the swaps. */
                RecipeVisual(recipe: recipe, result: result, compact: true)
                    .frame(width: 104, height: 104)
                    .overlay(alignment: .bottom) {
                        if result.status == .adapted {
                            Text("original")
                                .scaledFont(Type.micro, weight: .medium)
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 4)
                                .background(.black.opacity(0.62))
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: Layout.cardRadius, style: .continuous))
                VStack(alignment: .leading, spacing: 6) {
                    Text(recipe.name)
                        .scaledFont(Type.heading, weight: .semibold)
                        .foregroundStyle(Tone.text)
                        .lineLimit(2)
                    verdict
                    if result.status == .adapted {
                        Text("The photo shows the dish before the swaps.")
                            .scaledFont(Type.note)
                            .foregroundStyle(Tone.text3)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.top, 4)
                Spacer(minLength: 0)
            }
            if !swapped.isEmpty {
                Divider().overlay(Tone.hairline).padding(.top, 11)
                swaps
            }
        }
        .padding(13)
        .card()
        .shadow(color: .black.opacity(0.08), radius: 12, y: 4)
        .animation(.soft(0.3), value: result.swapCount)
    }

    private var swaps: some View {
        ForEach(swapped.prefix(3), id: \.listID) { i in
            SwapRow(from: i.name, to: i.toName ?? "", why: i.reason)
        }
    }

    private var verdict: some View {
        HStack(spacing: 6) {
            Circle().fill(result.status == .asIs ? Tone.yes : Tone.swap).frame(width: 8, height: 8)
            Text(result.status == .asIs ? String(localized: "Nothing to change")
                 : result.swapCount > 1 ? String(format: String(localized: "%lld swaps made"), result.swapCount)
                                        : String(format: String(localized: "%lld swap made"), result.swapCount))
                .scaledFont(Type.caption, weight: .semibold)
                .foregroundStyle(result.status == .asIs ? Tone.yes : Tone.swap)
        }
    }

    private var swapped: [AdaptedIngredient] {
        result.ingredients.filter { $0.status == .swapped }
    }
}

/// One swap, with its reason on the same row.
private struct SwapRow: View {
    let from: String
    let to: String
    let why: String?

    var body: some View {
        HStack(alignment: .top, spacing: 11) {
            Text("→")
                .scaledFont(Type.secondary, weight: .bold)
                .foregroundStyle(Tone.swap)
            VStack(alignment: .leading, spacing: 2) {
                /* The reason sits on the struck-out original, not under the
                 * substitute. */
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(from)
                        .scaledFont(Type.secondary)
                        .strikethrough()
                        .foregroundStyle(Tone.text3)
                    if let why {
                        Text(why.lowercased())
                            .scaledFont(Type.note)
                            .foregroundStyle(Tone.text3)
                    }
                }
                Text(to)
                    .scaledFont(Type.body, weight: .semibold)
                    .foregroundStyle(Tone.text)
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 9)
        .transition(.move(edge: .top).combined(with: .opacity))
    }
}

/// All eleven families at once, no dropdown. Shared by the onboarding and
/// the child editor so they cannot drift apart.
struct AllergenPad: View {
    @Binding var selected: [String]
    let families: [Allergen]

    private let columns = [GridItem(.adaptive(minimum: 74), spacing: 8)]

    var body: some View {
        LazyVGrid(columns: columns, spacing: 8) {
            ForEach(families) { a in
                AllergenTile(allergen: a,
                             isOn: selected.contains(a.id),
                             toggle: { toggle(a.id) })
            }
        }
        /* A spring as a tile is ticked and the card above re-adapts. */
        .animation(.spring(response: 0.34, dampingFraction: 0.66), value: selected)
    }

    private func toggle(_ id: String) {
        if selected.contains(id) { selected.removeAll { $0 == id } }
        else { selected.append(id) }
        /* A light tap confirms the tick, like a switch. */
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
}

private struct AllergenTile: View {
    let allergen: Allergen
    let isOn: Bool
    let toggle: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The tile's settle after a press; a plain ease under Reduce Motion.
    private var settle: Animation {
        reduceMotion ? .easeInOut(duration: 0.15)
                     : .spring(response: 0.3, dampingFraction: 0.58)
    }

    var body: some View {
        Button(action: toggle) {
            VStack(spacing: 5) {
                AllergenGlyph(identifier: allergen.id, size: 23)
                    .foregroundStyle(isOn ? Tone.onFill : Tone.text2)
                    /* The glyph springs faster than the tile behind it. */
                    .scaleEffect(isOn ? 1.1 : 1)
                    .animation(reduceMotion ? .easeInOut(duration: 0.15)
                                            : .spring(response: 0.26,
                                                      dampingFraction: 0.5),
                               value: isOn)

                Text(Format.translated(allergen.name))
                    .scaledFont(Type.note, weight: .semibold)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.85)
                    .foregroundStyle(isOn ? Tone.onFill : Tone.text2)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 68)
            .background {
                RoundedRectangle(cornerRadius: Layout.mediumRadius, style: .continuous)
                    .fill(isOn ? AnyShapeStyle(Tone.brandGradient)
                               : AnyShapeStyle(Tone.text.opacity(0.045)))
                    .shadow(color: isOn ? Tone.brandFill.opacity(0.32) : .clear,
                            radius: 10, y: 5)
            }
            .overlay {
                RoundedRectangle(cornerRadius: Layout.mediumRadius, style: .continuous)
                    .strokeBorder(isOn ? .clear : Tone.hairline, lineWidth: 1)
            }
            /* A tick as well as the colour, for anyone who cannot tell the
             * colours apart. */
            .overlay(alignment: .topTrailing) {
                if isOn {
                    Image(systemName: "checkmark")
                        .scaledFont(Type.micro, weight: .bold)
                        .foregroundStyle(Tone.onFill)
                        .frame(width: 14, height: 14)
                        .background(Color.white.opacity(0.26), in: Circle())
                        .padding(5)
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                }
            }
            .scaleEffect(isOn ? 1.04 : 1)
            .animation(settle, value: isOn)
        }
        .buttonStyle(PressedTile())
        .accessibilityLabel(Text(Format.translated(allergen.name)))
        .accessibilityAddTraits(isOn ? [.isSelected, .isButton] : .isButton)
    }
}

/// The press itself: down to 0.94, then the settle takes over.
private struct PressedTile: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.7),
                       value: configuration.isPressed)
    }
}

// MARK: - Step 2 — who

/// The step counter with the way back beside it. The draft lives in the
/// flow, so going back loses nothing.
private struct StepHeader: View {
    let label: LocalizedStringKey
    let back: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            BackButton(action: back)
            Text(label)
                .eyebrow(Tone.brand)
        }
    }
}

/// Name and age on one screen.
private struct WhoStep: View {
    @Binding var draft: ChildProfile
    @Binding var name: String
    let back: () -> Void
    let next: () -> Void
    @FocusState private var focused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                StepHeader(label: "Step 2 of 4", back: back)

                Text("Who am I cooking for?")
                    .scaledFont(Type.display)
                    .foregroundStyle(Tone.text)
                    .padding(.top, 8)

                VStack(alignment: .leading, spacing: 6) {
                    Text("First name")
                        .eyebrow()
                    TextField("First name", text: $name)
                        .scaledFont(Type.display, weight: .semibold)
                        /* "Done" is a word; `.next` draws a bare chevron. */
                        .submitLabel(.done)
                        .onSubmit { focused = false }
                        /* The draft carries the name as it is typed: later
                         * steps greet the child by it. */
                        .onChange(of: name) { _, v in draft.name = v.trimmingCharacters(in: .whitespaces) }
                        .foregroundStyle(Tone.text)
                        .focused($focused)
                        .submitLabel(.next)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Tone.surface, in: RoundedRectangle(cornerRadius: Layout.cardRadius, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: Layout.cardRadius, style: .continuous)
                    .strokeBorder(Tone.hairline, lineWidth: 1))
                .padding(.top, 22)

                Text("Age")
                    .eyebrow()
                    .padding(.top, 22)
                    .padding(.bottom, 9)

                /* Age by stage, each saying what it changes. */
                VStack(spacing: 7) {
                    ForEach(AgeStage.all, id: \.months) { st in
                        StageRow(stage: st, selected: draft.ageMonths == st.months) {
                            draft.ageMonths = st.months
                            focused = false
                        }
                    }
                }

                /* The exact month once a stage is picked: the alerts are set
                 * month by month. */
                if draft.ageMonths > 0 {
                    Text("Exact age").eyebrow()
                        .padding(.top, 20)
                        .padding(.bottom, 8)
                    AgePicker(ageMonths: $draft.ageMonths)
                }
            }
            .padding(.horizontal, Layout.gutter)
            .padding(.bottom, 16)
        }
        /* Scrolling puts the keyboard away so the age cards stay reachable. */
        .scrollDismissesKeyboard(.immediately)
        /* No footer while the keyboard is up: it would cover the age cards. */
        .safeAreaInset(edge: .bottom) {
            if !focused {
            VStack(spacing: 9) {
                Button(action: next) {
                    Text(draft.ageMonths == 0
                         ? String(localized: "Choose an age")
                         : (name.trimmingCharacters(in: .whitespaces).isEmpty
                            ? String(localized: "Plan the week")
                            : String(format: String(localized: "Plan %@'s week"), name.trimmingCharacters(in: .whitespaces))))
                        .scaledFont(Type.heading, weight: .semibold)
                        .frame(maxWidth: .infinity)
                        .frame(height: Layout.tapTarget + 6)
                }
                .buttonStyle(PrimaryButton())
                .disabled(draft.ageMonths == 0)

                Text("Not medical advice. Swaps come from versioned tables a professional should review.")
                    .scaledFont(Type.secondary)
                    .foregroundStyle(Tone.textTertiary)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, Layout.gutter)
            .padding(.bottom, 12)
            .softFooter()
            }
        }
    }
}

/* `String.LocalizationValue`, not `LocalizedStringKey`, which is not
 * Sendable. */
struct AgeStage {
    let months: Int
    let title: String.LocalizationValue
    let detail: String.LocalizationValue

    static let all: [AgeStage] = [
        .init(months: 7, title: "6–8 months", detail: "Smooth purées, soft sticks they can hold"),
        .init(months: 10, title: "9–11 months", detail: "Coarsely mashed, small soft pieces"),
        .init(months: 18, title: "1–2 years", detail: "Most textures — still quarter the grapes"),
        .init(months: 36, title: "3 years", detail: "Nearly everything, cut small"),
        .init(months: 60, title: "4 years and up", detail: "Any texture")
    ]
}

private struct StageRow: View {
    let stage: AgeStage
    let selected: Bool
    let tap: () -> Void

    var body: some View {
        Button(action: tap) {
            VStack(alignment: .leading, spacing: 2) {
                Text(String(localized: stage.title))
                    .scaledFont(Type.body, weight: .semibold)
                Text(String(localized: stage.detail))
                    .scaledFont(Type.secondary)
                    .opacity(selected ? 0.85 : 1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 15)
            .padding(.vertical, 12)
            .background(selected ? Tone.brandFill : Tone.surface,
                        in: RoundedRectangle(cornerRadius: Layout.mediumRadius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Layout.mediumRadius, style: .continuous)
                .strokeBorder(selected ? Color.clear : Tone.hairline, lineWidth: 1))
            .foregroundStyle(selected ? Tone.onFill : Tone.text)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}

// MARK: - Step 3 — the week

/// This child's real week, from the real sequence, before the price; then
/// four feature tiles.
private struct WeekStep: View {
    @Environment(AppState.self) private var app
    let draft: ChildProfile
    let name: String
    let back: () -> Void
    let next: () -> Void

    private var firstName: String {
        let t = name.trimmingCharacters(in: .whitespaces)
        return t.isEmpty ? String(localized: "Your child") : t
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                StepHeader(label: "Step 3 of 4", back: back)

                Text(String(format: String(localized: "%@'s week is ready."), firstName))
                    .scaledFont(Type.display)
                    .foregroundStyle(Tone.text)
                    .padding(.top, 8)

                Text(String(format: String(localized: "Fourteen recipes — a meal and a snack each day, every one adapted to %@."), firstName))
                    .scaledFont(Type.body)
                    .foregroundStyle(Tone.textSecondary)
                    .padding(.top, 8)

                preview
                    .padding(.top, 18)

                tiles
                    .padding(.top, 18)
            }
            .padding(.horizontal, Layout.gutter)
            .padding(.bottom, 16)
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 8) {
                Button(action: next) {
                    Text("Continue")
                        .scaledFont(Type.heading, weight: .semibold)
                        .frame(maxWidth: .infinity)
                        .frame(height: Layout.tapTarget + 6)
                }
                .buttonStyle(PrimaryButton())

                Text("Nothing leaves this device.")
                    .scaledFont(Type.secondary)
                    .foregroundStyle(Tone.text3)
            }
            .padding(.horizontal, Layout.gutter)
            .padding(.top, 10)
            .padding(.bottom, 6)
            .softFooter()
        }
    }

    /// One whole day and the start of the next, fading out, so the tiles and
    /// the button fit on the same screen.
    private var preview: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(app.weekPreview(for: draft, days: 2), id: \.day) { entry in
                Text(WeekDay.full[entry.day])
                    .eyebrow()
                    .padding(.top, entry.day == 0 ? 0 : 12)
                    .padding(.bottom, 4)
                ForEach(entry.day == 0 ? entry.recipes : Array(entry.recipes.prefix(1)), id: \.id) { r in
                    HStack(spacing: 12) {
                        if let res = app.adaptPreview(r, for: draft) ?? app.liteResult(for: r, profile: draft) {
                            RecipeVisual(recipe: r, result: res)
                                .frame(width: 52, height: 52)
                                .clipShape(RoundedRectangle(cornerRadius: Layout.mediumRadius, style: .continuous))
                        } else {
                            RoundedRectangle(cornerRadius: Layout.mediumRadius, style: .continuous)
                                .fill(Tone.text.opacity(0.06))
                                .frame(width: 52, height: 52)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(r.name).scaledFont(Type.body, weight: .semibold).foregroundStyle(Tone.text).lineLimit(1)
                            Text(r.isMeal ? String(localized: "Meal") : String(localized: "Snack"))
                                .scaledFont(Type.caption).foregroundStyle(Tone.text2)
                        }
                    }
                    .padding(.vertical, 7)
                }
            }
        }
        .mask(LinearGradient(stops: [.init(color: .black, location: 0.58),
                                     .init(color: .black.opacity(0.35), location: 0.82),
                                     .init(color: .clear, location: 1)],
                             startPoint: .top, endPoint: .bottom))
    }

    private var tiles: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
            tile("calendar", String(localized: "Your week"), String(localized: "Planned for you. Swap any two dishes."))
            tile("barcode.viewfinder", String(localized: "The scanner"), String(localized: "A barcode at the store: yes or no, no signal needed."))
            tile("cart", String(localized: "The list"), String(localized: "Groceries build themselves from the week."))
            tile("play.fill", String(localized: "Cooking mode"), String(localized: "One step at a time, one hand free."))
        }
    }

    private func tile(_ symbol: String, _ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Image(systemName: symbol)
                .scaledFont(Type.caption, weight: .semibold)
                .foregroundStyle(Tone.onFill)
                .frame(width: 24, height: 24)
                .background(Tone.brandFill, in: RoundedRectangle(cornerRadius: Layout.smallRadius, style: .continuous))
            Text(title).scaledFont(Type.secondary, weight: .semibold).foregroundStyle(Tone.text)
            Text(text).scaledFont(Type.note).foregroundStyle(Tone.text2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Tone.text.opacity(0.04), in: RoundedRectangle(cornerRadius: Layout.mediumRadius, style: .continuous))
    }
}

// MARK: - Step 4 — the offer

/// The offer: what the subscription adds, the price above its button, and the
/// free way on.
private struct OfferStep: View {
    @Environment(AppState.self) private var app
    let draft: ChildProfile
    let back: () -> Void
    let finish: () -> Void
    @State private var showPaywall = false

    /// The name as typed, or "your child" when none was.
    private var who: String {
        draft.firstName.isEmpty ? String(localized: "your child") : draft.firstName
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                StepHeader(label: "For \(who)", back: back)

                /* No pronoun: the child's gender is never asked. */
                Text(String(format: String(localized: "A week cooked\nfor %@."), who))
                    .scaledFont(Type.display)
                    .foregroundStyle(Tone.text)
                    .padding(.top, 8)

                Text(String(format: String(localized: "Every Monday, fourteen recipes — a meal and a snack for each day, adapted to %@'s age and allergies."), who))
                    .scaledFont(Type.body)
                    .foregroundStyle(Tone.text2)
                    .padding(.top, 10)

                VStack(spacing: 0) {
                    Perk(symbol: "calendar",
                         title: "This week and last week",
                         detail: "Fourteen new ones every Monday, and the week before stays open")
                    Divider().overlay(Tone.hairline)
                    Perk(symbol: "bookmark.fill",
                         title: "Everything you save stays yours",
                         detail: "Bookmark a recipe and it stays on this device")
                    Divider().overlay(Tone.hairline)
                    Perk(symbol: "star.fill",
                         title: "The fifteen best for this age",
                         detail: "Ranked by the parents who cooked them — it moves as they rate")
                }
                .padding(.top, 18)
            }
            .padding(.horizontal, Layout.gutter)
            .padding(.bottom, 16)
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 6) {
                /* The price sits above the button it pays for. */
                Text(app.subscription.priceLine
                     ?? String(localized: "7 days free, then a monthly subscription."))
                    .scaledFont(Type.secondary, weight: .semibold)
                    .foregroundStyle(Tone.text)
                    .multilineTextAlignment(.center)
                Text("Renews automatically. Cancel any time in your Apple account, at least 24 hours before the period ends.")
                    .scaledFont(Type.caption)
                    .foregroundStyle(Tone.text2)
                    .multilineTextAlignment(.center)
                    .padding(.bottom, 4)

                Button { if app.subscribed { finish() } else { showPaywall = true } } label: {
                    Text(draft.firstName.isEmpty
                         ? String(localized: "Try 7 days free")
                         : String(format: String(localized: "Start %@'s week"), draft.firstName))
                        .scaledFont(Type.heading, weight: .semibold)
                        .frame(maxWidth: .infinity)
                        .frame(height: Layout.tapTarget + 6)
                }
                .buttonStyle(PrimaryButton())

                Divider().overlay(Tone.hairline).padding(.top, 6)

                Button(action: finish) {
                    VStack(spacing: 3) {
                        Text("Continue with the free recipes")
                        Text("The engine and the scanner stay free.")
                            .scaledFont(Type.caption)
                            .foregroundStyle(Tone.text2)
                            .multilineTextAlignment(.center)
                    }
                        .scaledFont(Type.body)
                        .foregroundStyle(Tone.textSecondary)
                        .frame(maxWidth: .infinity)
                        .frame(height: Layout.tapTarget)
                }
                .buttonStyle(.plain)

                /* The three links Apple requires on a screen that sells. */
                HStack(spacing: 4) {
                    Button { Task { await app.restorePurchases() } } label: {
                        footerLink("Restore")
                    }
                    .buttonStyle(.plain)
                    Link(destination: Settings.terms) { footerLink("Terms") }
                    Link(destination: Settings.privacy) { footerLink("Privacy") }
                }
                .scaledFont(Type.caption)
                .foregroundStyle(Tone.text2)
                .padding(.top, 2)
            }
            .padding(.horizontal, Layout.gutter)
            .padding(.bottom, 10)
            .softFooter()
        }
        .sheet(isPresented: $showPaywall) { PaywallScreen() }
        /* A purchase or a restore ends the onboarding on the week. */
        .onChange(of: app.subscribed || app.subscription.activeOnDevice) { _, on in
            guard on else { return }
            showPaywall = false
            finish()
        }
    }

    private func footerLink(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .padding(.horizontal, 6)
            .tapArea(16, .vertical)
    }
}

/// One thing the subscription adds, with the symbol of what it is.
private struct Perk: View {
    let symbol: String
    let title: LocalizedStringKey
    let detail: LocalizedStringKey

    var body: some View {
        HStack(alignment: .top, spacing: 11) {
            Image(systemName: symbol)
                .scaledFont(Type.secondary, weight: .bold)
                .foregroundStyle(Tone.brand)
                .frame(width: 19)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .scaledFont(Type.body, weight: .semibold)
                    .foregroundStyle(Tone.text)
                Text(detail)
                    .scaledFont(Type.secondary)
                    .foregroundStyle(Tone.textSecondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 13)
    }
}
