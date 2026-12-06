// Onboarding.swift The first run, with Miette as the guide: the live demo,
// the child, the week and the offer.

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
            case 0: LiveDemoStep(draft: $draft, progress: 1, next: { step = 1 })
            case 1: WhoStep(draft: $draft, name: $name, back: { step = 0 }, next: { step = 2 })
            case 2: WeekStep(draft: draft, name: name, progress: 3, back: { step = 1 }, next: { step = 3 })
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
/// no progress, no offer.
struct ReplayDemo: View {
    @Environment(AppState.self) private var app
    let done: () -> Void
    @State private var step = 0
    @State private var draft = ChildProfile.blank

    var body: some View {
        ZStack {
            Tone.canvas.ignoresSafeArea()
            switch step {
            case 0: LiveDemoStep(draft: $draft, progress: nil, next: { step = 1 })
            default: WeekStep(draft: draft, name: draft.firstName, progress: nil, back: { step = 0 }, next: done)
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

// MARK: - Shared pieces

/// Four short bars: where the parent is, without a sentence to read.
private struct OnboardingProgress: View {
    let step: Int

    var body: some View {
        HStack(spacing: 5) {
            ForEach(1...4, id: \.self) { i in
                Capsule()
                    .fill(i == step ? Tone.brand : i < step ? Tone.brand.opacity(0.45) : Tone.text.opacity(0.12))
                    .frame(width: 22, height: 5)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(Text(String(format: String(localized: "Step %lld of 4"), step)))
    }
}

/// The way back on the left, the progress in the middle. The draft lives in
/// the flow, so going back loses nothing.
private struct OnboardingHeader: View {
    let progress: Int?
    var back: (() -> Void)? = nil

    var body: some View {
        ZStack {
            if let progress { OnboardingProgress(step: progress) }
            HStack {
                if let back { BackButton(action: back) }
                Spacer(minLength: 0)
            }
        }
        .frame(height: 44)
    }
}

/// The button pinned at the bottom of a step, over the content that
/// scrolls under it.
private struct StepFooter<Note: View>: View {
    let title: String
    var enabled = true
    let action: () -> Void
    @ViewBuilder let note: Note

    var body: some View {
        VStack(spacing: 8) {
            Button(action: action) {
                Text(title)
                    .scaledFont(Type.heading, weight: .semibold)
                    .frame(maxWidth: .infinity)
                    .frame(height: Layout.tapTarget + 6)
            }
            .buttonStyle(PrimaryButton())
            .disabled(!enabled)
            note
        }
        .padding(.horizontal, Layout.gutter)
        .padding(.top, 10)
        .padding(.bottom, 12)
        .softFooter()
    }
}

// MARK: - Step 1 — the demo

/// A real recipe adapted on screen before anything is asked: tap an allergen
/// and the card rewrites itself. When nothing can be swapped, Miette turns
/// the card over to a recipe that works. The engine runs locally.
private struct LiveDemoStep: View {
    @Environment(AppState.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var draft: ChildProfile
    /// Nil in the replay, where no progress is made.
    let progress: Int?
    let next: () -> Void

    /// The recipe Miette turned the card to; nil keeps the first one.
    @State private var shownID: String?
    /// What Miette says about the last tap, when it is not the verdict.
    @State private var news: News?
    /// The families as of the last tap: the new one is the one just tapped.
    @State private var seen: [String]?
    /// The card's turn, in degrees, while it flips to another recipe.
    @State private var turn: Double = 0

    private enum News: Equatable {
        /// No safe swap here: another recipe took the card.
        case rescued
        /// The family just tapped is in the recipe now on the card.
        case holds(String)
        /// None of these recipes has the family just tapped.
        case absent(String)
    }

    /// The draft with an age the engine can work with: the age is asked on
    /// the next screen, and at zero months no swap is allowed.
    private var demoProfile: ChildProfile {
        var p = draft
        if p.ageMonths < AgeStage.all[0].min { p.ageMonths = 12 }
        return p
    }

    /// Recipes with a body, photographed ones first.
    private var candidates: [Recipe] {
        let withBody = app.recipes.filter(\.hasBody)
        return withBody.filter { $0.image != nil } + withBody.filter { $0.image == nil }
    }

    /// Pancakes first: they carry milk, egg and wheat, so most taps swap.
    private var firstRecipe: Recipe? {
        let swappable: (Recipe) -> Bool = { r in
            let ids = Set(r.ingredients.map(\.id))
            return ids.contains("cow_milk") || ids.contains("egg") || ids.contains("wheat_flour")
        }
        return candidates.first { $0.id == "fluffy-pancakes" && $0.image != nil }
            ?? candidates.first(where: swappable)
            ?? candidates.first
    }

    private var recipe: Recipe? {
        if let id = shownID, let r = candidates.first(where: { $0.id == id }) { return r }
        return firstRecipe
    }

    private var result: AdaptedRecipe? {
        guard let r = recipe else { return nil }
        return app.adaptPreview(r, for: demoProfile)
    }

    var body: some View {
        let res = result
        let says = line(for: res)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                OnboardingHeader(progress: progress)

                Text("What does your child avoid?")
                    .scaledFont(Type.display)
                    .foregroundStyle(Tone.text)
                    .padding(.top, 12)

                MietteSays(pose: says.pose, line: says.line)
                    .padding(.top, 12)
                    .animation(.soft(0.25), value: says.line)

                if let r = recipe, let res {
                    DemoCard(recipe: r, result: res)
                        .rotation3DEffect(.degrees(turn), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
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
                    .padding(.top, 14)
                }

                AllergenPad(selected: $draft.allergens, families: app.knownAllergens)
                    .padding(.top, 14)
            }
            .padding(.horizontal, Layout.gutter)
            .padding(.bottom, 16)
        }
        .safeAreaInset(edge: .bottom) {
            StepFooter(title: String(localized: "Continue"), action: next) { EmptyView() }
        }
        /* Each tap shows itself: a family the dish lacks turns the card to a
         * dish that has it; no safe swap turns it after a beat for the red
         * chip. A new tap cancels the search. */
        .task(id: draft.allergens) {
            let tapped = seen.flatMap { old in draft.allergens.first { !old.contains($0) } }
            seen = draft.allergens
            news = nil
            if result?.status == .notAdaptable {
                try? await Task.sleep(for: .milliseconds(1400))
                guard !Task.isCancelled,
                      let other = alternative(holding: tapped) ?? alternative(holding: nil) else { return }
                await flip(to: other.id, news: .rescued)
                return
            }
            guard let family = tapped, let shown = recipe, !holds(shown, family) else { return }
            guard let other = alternative(holding: family) else {
                /* Said only when no recipe here has the family at all. */
                if !candidates.contains(where: { holds($0, family) }) {
                    withAnimation(.soft(0.25)) { news = .absent(family) }
                }
                return
            }
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled else { return }
            await flip(to: other.id, news: .holds(family))
        }
    }

    /// Miette's line follows the card.
    private func line(for result: AdaptedRecipe?) -> (pose: MiettePose, line: String) {
        let hello = String(localized: "Hi, I’m Miette! Tap one — I’ll fix the recipe on the spot.")
        guard let res = result else { return (.hello, hello) }
        switch news {
        case .rescued:
            return (.star, String(localized: "Found one that works!"))
        case .holds(let family):
            return (.star, String(format: String(localized: "This one has %@ — fixed on the spot."),
                                  app.allergenName(family).lowercased()))
        case .absent(let family):
            return (.happy, String(format: String(localized: "No %@ in these recipes — nothing to swap."),
                                   app.allergenName(family).lowercased()))
        case nil:
            break
        }
        switch res.status {
        case .notAdaptable:
            return (.meh, String(localized: "Not this one… let me find another."))
        case .adapted:
            return (.delighted, res.swapCount > 1
                ? String(format: String(localized: "%lld swaps, same dish."), res.swapCount)
                : String(localized: "There — one swap, same dish."))
        case .asIs, .unknown:
            return draft.allergens.isEmpty ? (.hello, hello)
                : (.happy, String(localized: "Nothing to change — it’s already safe."))
        }
    }

    /// Whether the recipe's card lists this allergen family.
    private func holds(_ r: Recipe, _ family: String) -> Bool {
        r.allergens?.contains(family) == true
    }

    /// Another recipe this child can have, holding the family when one is
    /// given: a photographed one first, then the one with the most swaps.
    private func alternative(holding family: String?) -> Recipe? {
        var best: (recipe: Recipe, score: Int)?
        for r in candidates.prefix(60) where r.id != recipe?.id {
            if let family, !holds(r, family) { continue }
            guard let res = app.adaptPreview(r, for: demoProfile), res.status != .notAdaptable else { continue }
            let score = (r.image != nil ? 100 : 0) + res.swapCount
            if score > (best?.score ?? -1) { best = (r, score) }
        }
        return best?.recipe
    }

    /// The card turns to its edge, changes recipe, and turns back.
    private func flip(to id: String, news why: News) async {
        guard !reduceMotion else {
            withAnimation(.soft(0.3)) { shownID = id; news = why }
            return
        }
        withAnimation(.easeIn(duration: 0.22)) { turn = 90 }
        try? await Task.sleep(for: .milliseconds(230))
        shownID = id
        news = why
        withAnimation(.easeOut(duration: 0.3)) { turn = 0 }
    }
}

/// The demo card: the photo with the verdict on it and each swap on a chip
/// over the photo. A swap sweeps a light across; no safe swap shakes it.
private struct DemoCard: View {
    let recipe: Recipe
    let result: AdaptedRecipe

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var sweep: CGFloat = -1
    @State private var shake: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            RecipeVisual(recipe: recipe, result: result)
                .frame(maxWidth: .infinity)
                .frame(height: 208)
                .overlay { LightSweep(phase: sweep) }
                .clipped()
                .overlay(alignment: .topLeading) { verdict.padding(12) }
                .overlay(alignment: .bottomLeading) { chips.padding(12) }

            Text(recipe.name)
                .scaledFont(Type.heading, weight: .bold)
                .foregroundStyle(Tone.text)
                .lineLimit(2)
                .padding(.horizontal, 15)
                .padding(.vertical, 13)
        }
        .background(Tone.surface)
        .clipShape(RoundedRectangle(cornerRadius: Layout.cardRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Layout.cardRadius, style: .continuous)
                .strokeBorder(Tone.hairline, lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.1), radius: 14, y: 6)
        .modifier(Shake(amount: shake))
        .animation(.soft(0.32), value: result.swapCount)
        .animation(.soft(0.32), value: result.status)
        .sensoryFeedback(.warning, trigger: result.status) { _, new in new == .notAdaptable }
        .onChange(of: result.swapCount) { _, _ in
            guard !reduceMotion else { return }
            /* Back and forth: each change sweeps the other way. */
            withAnimation(.easeInOut(duration: 0.8)) { sweep = sweep > 0 ? -1 : 1 }
        }
        .onChange(of: result.status) { _, new in
            guard new == .notAdaptable, !reduceMotion else { return }
            withAnimation(.linear(duration: 0.45)) { shake += 3 }
        }
    }

    private var verdict: some View {
        Label(Verdict.token(result), systemImage: symbol)
            .scaledFont(Type.caption, weight: .bold)
            .contentTransition(.numericText())
            .foregroundStyle(Tone.onFill)
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(fill, in: Capsule())
            .shadow(color: .black.opacity(0.18), radius: 6, y: 3)
    }

    private var symbol: String {
        switch result.status {
        case .asIs: return "checkmark"
        case .adapted: return "sparkle"
        case .notAdaptable: return "xmark"
        case .unknown: return "questionmark"
        }
    }

    private var fill: Color {
        switch result.status {
        case .asIs: return Tone.yesFill
        case .notAdaptable: return Tone.noFill
        case .adapted, .unknown: return Tone.swapFill
        }
    }

    /// The swaps, then what could not be swapped, all against the left edge.
    private var chips: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(swapped.prefix(3), id: \.listID) { i in
                SwapChip(from: i.name, to: i.toName ?? "")
                    .transition(.asymmetric(
                        insertion: .move(edge: .bottom).combined(with: .opacity)
                            .combined(with: .scale(scale: 0.85, anchor: .bottomLeading)),
                        removal: .opacity))
            }
            if result.status == .notAdaptable {
                BlockedChip(name: result.ingredients.first { $0.status == .blocked }?.name)
                    .transition(.scale(scale: 0.85, anchor: .bottomLeading).combined(with: .opacity))
            }
        }
    }

    private var swapped: [AdaptedIngredient] {
        result.ingredients.filter { $0.status == .swapped }
    }
}

/// One swap on a frosted chip: the original struck out, then its replacement.
private struct SwapChip: View {
    let from: String
    let to: String

    var body: some View {
        HStack(spacing: 7) {
            Text(from)
                .strikethrough()
                .foregroundStyle(Tone.text3)
            Image(systemName: "arrow.right")
                .fontWeight(.heavy)
                .foregroundStyle(Tone.swap)
            Text(to)
                .fontWeight(.semibold)
                .foregroundStyle(Tone.text)
        }
        .scaledFont(Type.caption)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .shadow(color: .black.opacity(0.14), radius: 6, y: 3)
    }
}

/// What has no safe swap, in red, where the swaps are.
private struct BlockedChip: View {
    let name: String?

    var body: some View {
        Group {
            if let name {
                (Text(name).strikethrough().fontWeight(.heavy)
                    + Text(verbatim: "  ")
                    + Text("no safe swap"))
            } else {
                Text("No safe swap here").fontWeight(.semibold)
            }
        }
        .scaledFont(Type.caption)
        .foregroundStyle(Tone.onFill)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Tone.noFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(.white.opacity(0.9), lineWidth: 1.5)
        }
        .shadow(color: .black.opacity(0.18), radius: 6, y: 3)
    }
}

/// A band of light across the photo; the phase runs from -1 to 1.
private struct LightSweep: View {
    let phase: CGFloat

    var body: some View {
        GeometryReader { geo in
            LinearGradient(colors: [.clear, .white.opacity(0.5), .clear],
                           startPoint: .leading, endPoint: .trailing)
                .frame(width: geo.size.width * 0.45, height: geo.size.height * 1.6)
                .rotationEffect(.degrees(16))
                .offset(x: geo.size.width * (0.275 + 0.8 * phase), y: -geo.size.height * 0.3)
                .blendMode(.plusLighter)
        }
        .allowsHitTesting(false)
    }
}

/// A no-no shake: `amount` whole swings left and right.
private struct Shake: GeometryEffect {
    var amount: CGFloat
    var animatableData: CGFloat {
        get { amount }
        set { amount = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 7 * CGFloat(Foundation.sin(Double(amount) * .pi * 2)), y: 0))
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

/// Name and age on one screen.
private struct WhoStep: View {
    @Binding var draft: ChildProfile
    @Binding var name: String
    let back: () -> Void
    let next: () -> Void
    @FocusState private var focused: Bool

    private var typed: String { name.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                OnboardingHeader(progress: 2, back: back)

                Text("Who are we cooking for?")
                    .scaledFont(Type.display)
                    .foregroundStyle(Tone.text)
                    .padding(.top, 12)

                nameCard
                    .padding(.top, 16)

                MietteSays(pose: .happy,
                           line: String(localized: "Textures change month by month — I follow along."),
                           size: 58)
                    .padding(.top, 14)

                /* Age by stage; the chosen one opens on its exact month. */
                VStack(spacing: 7) {
                    ForEach(AgeStage.all, id: \.min) { st in
                        StageRow(stage: st, ageMonths: $draft.ageMonths) { focused = false }
                    }
                }
                .padding(.top, 12)
            }
            .padding(.horizontal, Layout.gutter)
            .padding(.bottom, 16)
        }
        /* Scrolling puts the keyboard away so the age rows stay reachable. */
        .scrollDismissesKeyboard(.immediately)
        /* No footer while the keyboard is up: it would cover the age rows. */
        .safeAreaInset(edge: .bottom) {
            if !focused {
                StepFooter(title: draft.ageMonths == 0
                                  ? String(localized: "Choose an age")
                                  : (typed.isEmpty ? String(localized: "Plan the week")
                                                   : String(format: String(localized: "Plan %@'s week"), typed)),
                           enabled: draft.ageMonths > 0,
                           action: next) {
                    Text("Not medical advice — an allergist’s plan comes first.")
                        .scaledFont(Type.secondary)
                        .foregroundStyle(Tone.textTertiary)
                        .multilineTextAlignment(.center)
                }
            }
        }
    }

    /// The child's first name, with the badge it will wear: dotted until the
    /// first letter, then the initial on the colour of the first child.
    private var nameCard: some View {
        let shape = RoundedRectangle(cornerRadius: Layout.cardRadius + 2, style: .continuous)
        return VStack(spacing: 0) {
            HStack(spacing: 14) {
                initialBadge
                VStack(alignment: .leading, spacing: 2) {
                    if !typed.isEmpty {
                        Text("First name")
                            .eyebrow(Tone.brand)
                            .transition(.opacity.combined(with: .move(edge: .bottom)))
                    }
                    TextField("First name", text: $name)
                        .scaledFont(Type.title, weight: .bold)
                        .foregroundStyle(Tone.text)
                        /* "Done" is a word; `.next` draws a bare chevron. */
                        .submitLabel(.done)
                        .onSubmit { focused = false }
                        /* The draft carries the name as it is typed: later
                         * steps greet the child by it. */
                        .onChange(of: name) { _, v in draft.name = v.trimmingCharacters(in: .whitespaces) }
                        .focused($focused)
                }
                .animation(.soft(0.25), value: typed.isEmpty)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            Divider().overlay(Tone.hairline)
            Label("Stays on this phone", systemImage: "lock.fill")
                .scaledFont(Type.caption, weight: .semibold)
                .foregroundStyle(Tone.text3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
        }
        .background(Tone.surface, in: shape)
        .overlay(shape.strokeBorder(focused ? Tone.brand : Tone.hairline, lineWidth: focused ? 2 : 1))
        .shadow(color: focused ? Tone.brand.opacity(0.18) : .black.opacity(0.06), radius: 12, y: 6)
        .contentShape(.rect)
        .onTapGesture { focused = true }
        .animation(.soft(0.2), value: focused)
    }

    private var initialBadge: some View {
        Group {
            if let first = typed.first {
                Text(String(first).uppercased())
                    .scaledFont(Type.title, design: .rounded)
                    .foregroundStyle(Tone.onFill)
                    .frame(width: 56, height: 56)
                    .background(Tone.brandFill.gradient, in: Circle())
                    .shadow(color: Tone.brandFill.opacity(0.35), radius: 8, y: 4)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
            } else {
                Image(systemName: "person.fill")
                    .scaledFont(Type.title)
                    .foregroundStyle(Tone.brand.opacity(0.55))
                    .frame(width: 56, height: 56)
                    .background(Tone.brand.opacity(0.06), in: Circle())
                    .overlay { Circle().strokeBorder(Tone.brand.opacity(0.4), style: StrokeStyle(lineWidth: 2, dash: [4, 4])) }
                    .transition(.opacity)
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.6), value: typed.first)
        .accessibilityHidden(true)
    }
}

/// The texture stages, by the month each begins. The server ranks Top rated
/// on the same bands (server/ratings.js), so the offer can name one.
struct AgeStage {
    let min: Int
    /// The month a tap on the stage sets.
    let start: Int
    let title: String.LocalizationValue
    let detail: String.LocalizationValue

    static let all: [AgeStage] = [
        .init(min: 6, start: 7, title: "6–8 months", detail: "Smooth purées and large melt-in-the-mouth sticks"),
        .init(min: 9, start: 10, title: "9–11 months", detail: "Coarsely mashed and small soft pieces"),
        .init(min: 12, start: 18, title: "1–2 years", detail: "Tender pieces; most family dishes work"),
        .init(min: 24, start: 30, title: "2–3 years", detail: "Normal cutting, with care"),
        .init(min: 48, start: 60, title: "4 years and up", detail: "Any texture")
    ]

    /// The stage an age falls in.
    static func of(_ months: Int) -> AgeStage {
        all.last { months >= $0.min } ?? all[0]
    }
}

/// One stage; picked, it holds the month counter inside it.
private struct StageRow: View {
    let stage: AgeStage
    @Binding var ageMonths: Int
    let picked: () -> Void

    /// Age zero is a blank draft: no stage is chosen yet.
    private var selected: Bool { ageMonths > 0 && AgeStage.of(ageMonths).min == stage.min }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                if !selected { ageMonths = stage.start }
                picked()
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(localized: stage.title))
                        .scaledFont(Type.body, weight: selected ? .bold : .semibold)
                    Text(String(localized: stage.detail))
                        .scaledFont(Type.caption)
                        .foregroundStyle(selected ? Tone.onFill2 : Tone.text2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)

            if selected {
                HStack {
                    Text("Exactly")
                        .scaledFont(Type.secondary, weight: .semibold)
                    Spacer(minLength: 8)
                    MonthStep(symbol: "minus", label: "One month younger") { ageMonths = max(6, ageMonths - 1) }
                    Text(String(format: String(localized: "%lld months"), ageMonths))
                        .scaledFont(Type.body, weight: .heavy)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .frame(minWidth: 84)
                    MonthStep(symbol: "plus", label: "One month older") { ageMonths = min(72, ageMonths + 1) }
                }
                .padding(.leading, 12)
                .padding(.trailing, 6)
                .padding(.vertical, 6)
                .background(Color.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .padding(.top, 10)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .foregroundStyle(selected ? Tone.onFill : Tone.text)
        .padding(.horizontal, 15)
        .padding(.vertical, 11)
        .background {
            RoundedRectangle(cornerRadius: Layout.mediumRadius + 2, style: .continuous)
                .fill(selected ? AnyShapeStyle(Tone.brandGradient) : AnyShapeStyle(Tone.surface))
                .shadow(color: selected ? Tone.brandFill.opacity(0.3) : .clear, radius: 9, y: 5)
        }
        .overlay {
            RoundedRectangle(cornerRadius: Layout.mediumRadius + 2, style: .continuous)
                .strokeBorder(selected ? Color.clear : Tone.hairline, lineWidth: 1)
        }
        .animation(.soft(0.22), value: ageMonths)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}

/// A month down or up, inside the picked stage.
private struct MonthStep: View {
    let symbol: String
    let label: LocalizedStringKey
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .scaledFont(Type.secondary, weight: .bold)
                .foregroundStyle(Tone.brand)
                .frame(width: 30, height: 30)
                .background(Color.white, in: Circle())
                .tapArea(30)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label))
    }
}

// MARK: - Step 3 — the week

/// This child's real week, from the real sequence, before the price; then
/// what else the app holds.
private struct WeekStep: View {
    @Environment(AppState.self) private var app
    let draft: ChildProfile
    let name: String
    /// Nil in the replay, where no progress is made.
    let progress: Int?
    let back: () -> Void
    let next: () -> Void

    private var firstName: String {
        let t = name.trimmingCharacters(in: .whitespaces)
        return t.isEmpty ? String(localized: "Your child") : t
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                OnboardingHeader(progress: progress, back: back)

                Text(String(format: String(localized: "%@'s week is ready."), firstName))
                    .scaledFont(Type.display)
                    .foregroundStyle(Tone.text)
                    .padding(.top, 12)

                MietteSays(pose: .delighted,
                           line: String(format: String(localized: "Ta-da! Fourteen recipes, every one adapted to %@."), firstName),
                           size: 70)
                    .padding(.top, 12)

                preview
                    .padding(.top, 16)

                Text("Also in your pocket")
                    .eyebrow()
                    .padding(.top, 6)
                    .padding(.bottom, 9)
                features
            }
            .padding(.horizontal, Layout.gutter)
            .padding(.bottom, 16)
        }
        .safeAreaInset(edge: .bottom) {
            StepFooter(title: String(localized: "Continue"), action: next) { EmptyView() }
        }
    }

    /// One whole day and the start of the next, fading out.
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

    private var features: some View {
        HStack(alignment: .top, spacing: 8) {
            feature("barcode.viewfinder", String(localized: "Scanner"), String(localized: "Reads a label in a second."))
            feature("cart.fill", String(localized: "Groceries"), String(localized: "The list builds itself."))
            feature("play.fill", String(localized: "Cook mode"), String(localized: "One step at a time."))
        }
    }

    private func feature(_ symbol: String, _ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(systemName: symbol)
                .scaledFont(Type.secondary, weight: .semibold)
                .foregroundStyle(Tone.brand)
                .frame(width: 32, height: 32)
                .background(Tone.brand.opacity(0.1), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            Text(title)
                .scaledFont(Type.secondary, weight: .bold)
                .foregroundStyle(Tone.text)
                .padding(.top, 9)
            Text(text)
                .scaledFont(Type.caption)
                .foregroundStyle(Tone.text2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 11)
        .padding(.vertical, 12)
        .card(Layout.mediumRadius + 2)
    }
}

// MARK: - Step 4 — the offer

/// What next Monday brings, and the purchase on the same screen: no second
/// sheet repeats the pitch.
private struct OfferStep: View {
    @Environment(AppState.self) private var app
    let draft: ChildProfile
    let back: () -> Void
    let finish: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                OnboardingHeader(progress: 4, back: back)
                OfferPitch(profile: draft)
                    .padding(.top, 12)
            }
            .padding(.horizontal, Layout.gutter)
            .padding(.bottom, 16)
        }
        .safeAreaInset(edge: .bottom) {
            PurchasePanel(notNow: finish)
        }
        /* A purchase or a restore ends the onboarding on the week; an account
         * already subscribed skips the offer. */
        .onAppear { if app.subscribed { finish() } }
        .onChange(of: app.subscribed || app.subscription.activeOnDevice) { _, on in
            if on { finish() }
        }
    }
}
