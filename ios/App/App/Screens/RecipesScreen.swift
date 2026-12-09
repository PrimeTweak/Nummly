// RecipesScreen.swift Today's meal, the shelves, the week and the offer.

import SwiftUI
import UIKit

struct RecipesScreen: View {
    @Environment(AppState.self) private var app

    /// The day a dragged recipe is hovering over, for the highlight.
    @State private var targetedDay: Int?
    @State private var targetedRecipe: String?
    /* A screen pushes a Route; the stack lives at the root. */
    @Environment(\.navigate) private var navigate
    @State private var showPaywall = false
    @State private var showShare = false
    @Environment(\.recipeZoom) private var zoom
    /// The pinned bar's height: the hero runs beneath it.
    @State private var barHeight: CGFloat = 0
    /// The screen's size: the hero takes a share of its height.
    @State private var screen: CGSize = .zero

    private var heroHeight: CGFloat { Layout.heroPhoto(screen: screen.height) }

    private var profile: ChildProfile { app.activeProfile }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                /* The photo runs under the pinned bar; everything below it
                 * clears the bar on its own. */
                hero
                    .padding(.top, -barHeight)
                /* The shelves sit above the week. */
                shelves
                weekHeader
                weekStrip
                if app.selectedWeek == 1 && app.subscribed {
                    nextWeekNote
                }
                list
                /* The offer closes the screen: under a free week, or under
                 * the two days a locked week shows. */
                upsell
                disclaimer
            }
            .padding(.bottom, 16)
        }
        .background(Tone.canvas.ignoresSafeArea())
        .onGeometryChange(for: CGSize.self) { g in
            CGSize(width: g.size.width, height: g.size.height + g.safeAreaInsets.top + g.safeAreaInsets.bottom)
        } action: { screen = $0 }
        .toolbar(.hidden, for: .navigationBar)
        /* The child stays pinned so the parent always sees who the week is
         * for; the content scrolls under it. */
        .scrollingTopBar(height: $barHeight) {
            ChildTopBar(backed: false, share: { if app.subscribed { showShare = true } else { showPaywall = true } })
        }
        .sheet(isPresented: $showPaywall) { PaywallScreen() }
        .sheet(isPresented: $showShare) { ShareWeekSheet() }
        .refreshable { await app.sync() }
    }

    // MARK: - Hero

    /* Today's meal: its photo or drawing, its name and its verdict. */
    @ViewBuilder
    private var hero: some View {
        if let h = heroPair {
            Button { zoom.open(h.recipe.id) } label: {
                ZStack(alignment: .bottomLeading) {
                    /* A dark field in every theme. Without a photo, the
                     * drawing stays small: enlarged, it reads as a flat shape. */
                    ZStack {
                        Tone.heroField
                        if app.hasPhoto(h.recipe) {
                            /* The square photo keeps its bottom: the dish sits
                             * above the title, not behind it. */
                            RecipeVisual(recipe: h.recipe, result: h.result)
                                .frame(height: max(heroHeight, screen.width))
                                .frame(maxWidth: .infinity)
                        } else {
                            /* The drawing was made for a 66pt thumbnail. */
                            RecipeVisual(recipe: h.recipe, result: h.result,
                                         drawingBackground: false)
                                .frame(width: 190, height: 190)
                                .offset(y: -42)
                                .frame(maxHeight: .infinity)
                        }
                    }
                    .frame(height: heroHeight, alignment: .bottom)
                    .frame(maxWidth: .infinity)
                    /* Keeps the drawing inside the hero. */
                    .clipped()
                    .zoomSource(h.recipe.id)

                    LinearGradient(
                        /* The top fades into the canvas under the bar; the
                         * bottom darkens so the white title reads, then meets
                         * the canvas. */
                        stops: [.init(color: Tone.canvas, location: 0),
                                .init(color: Tone.canvas.opacity(0.9), location: 0.06),
                                .init(color: Tone.canvas.opacity(0.5), location: 0.14),
                                .init(color: Tone.canvas.opacity(0.16), location: 0.22),
                                .init(color: .clear, location: 0.30),
                                .init(color: .clear, location: 0.42),
                                .init(color: .black.opacity(0.24), location: 0.56),
                                .init(color: .black.opacity(0.52), location: 0.70),
                                .init(color: .black.opacity(0.74), location: 0.82),
                                .init(color: Tone.canvas.opacity(0.55), location: 0.93),
                                .init(color: Tone.canvas, location: 1)],
                        startPoint: .top, endPoint: .bottom)

                    VStack(alignment: .leading, spacing: 0) {
                        /* Dated: the hero is the only place today's name
                         * appears. */
                        Text(String(localized: "Tonight") + " \u{00B7} " + dayTitle(WeekDay.today, slot: app.currentSlot))
                            .eyebrow(Tone.heroAccent)
                            .shadow(color: .black.opacity(0.7), radius: 10)
                        Text(h.recipe.name)
                            .scaledFont(Type.display, weight: .bold)
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.leading)
                            .shadow(color: .black.opacity(0.62), radius: 22)
                            .padding(.top, 9)
                        Text(h.recipe.subtitle)
                            .scaledFont(Type.secondary)
                            .foregroundStyle(.white.opacity(0.74))
                            .padding(.top, 9)
                        VerdictPill(result: h.result, firstName: profile.firstName)
                            .padding(.top, 14)
                    }
                    .padding(.horizontal, Layout.gutter)
                    /* The text stops short of Miette, standing on the right. */
                    .padding(.trailing, 72)
                    .padding(.bottom, 20)

                    Miette(pose: .hello, size: 96)
                        .padding(.trailing, 6)
                        .padding(.bottom, 10)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .frame(height: heroHeight)
            }
            .buttonStyle(.plain)
        }
    }

    /* The week's title and how many recipes it holds. */
    private var weekHeader: some View {
        let slot = app.currentSlot
        return HStack(alignment: .firstTextBaseline) {
            Text(slot.offset == 0 ? "This week"
                 : slot.offset < 0 ? "Last week" : "Next week")
                .scaledFont(Type.heading, weight: .bold)
                .foregroundStyle(Tone.text)
            Spacer(minLength: 8)
            Text(String(format: String(localized: "%lld recipes"), slot.count))
                .scaledFont(Type.caption)
                .foregroundStyle(Tone.text2)
        }
        .padding(.horizontal, Layout.gutter)
        .padding(.top, 20)
    }

    /* Two shortcuts: saved recipes and the Top rated shelf. */
    private var shelves: some View {
        let n = app.saved.recipes.count
        let votes = app.topRated.count
        return HStack(spacing: 8) {
            shelf(icon: "bookmark.fill",
                  title: "Saved",
                  detail: n > 0
                     ? String(format: String(localized: "%lld kept"), n)
                     : String(localized: "Nothing yet"),
                  route: .saved)

            shelf(icon: "star.fill",
                  title: "Top rated",
                  detail: votes > 0
                     ? String(format: String(localized: "%lld ranked"), votes)
                     : String(localized: "Building up"),
                  route: .topRated)
        }
        .padding(.horizontal, Layout.gutter)
        .padding(.top, 14)
    }

    /// One shortcut tile. About 130 pt of text width: each line stays on one
    /// line, so subtitles stay at three words or fewer.
    private func shelf(icon: String,
                       title: LocalizedStringKey,
                       detail: String,
                       route: Route) -> some View {
        Button { navigate(route) } label: {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .scaledFont(Type.label, weight: .medium)
                    .foregroundStyle(.white)
                    .frame(width: 26, height: 26)
                    .background(Tone.brandGradient,
                                in: RoundedRectangle(cornerRadius: Layout.smallRadius, style: .continuous))
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .scaledFont(Type.caption, weight: .semibold)
                        .foregroundStyle(Tone.text)
                        .lineLimit(1)
                    Text(detail)
                        .scaledFont(Type.micro)
                        .foregroundStyle(Tone.text2)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Tone.text.opacity(0.04),
                        in: RoundedRectangle(cornerRadius: Layout.mediumRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Layout.mediumRadius, style: .continuous)
                    .strokeBorder(Tone.hairline, lineWidth: 1)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    // MARK: - List

    /// The rail of weeks. A locked week carries how many of its recipes stay
    /// readable.
    @ViewBuilder
    private var weekStrip: some View {
        @Bindable var e = app
        WeekRail(selected: $e.selectedWeek, slots: app.weekSlots.map { (slot: WeekSlot) -> WeekSlot in
            var s = slot
            s.readable = readableCount(week: slot.offset)
            return s
        })
            .padding(.horizontal, Layout.gutter)
            .padding(.top, 16)
    }

    /* The current week is whole; a past or future week shows two days and
     * lets the third fade into the offer. A subscriber sees all seven. */
    private var glimpseOnly: Bool { app.selectedWeek != 0 && !app.subscribed }
    private func days(for slot: WeekSlot) -> [Int] {
        glimpseOnly ? Array(0..<WeekPlan.glimpseDays) : Array(0..<7)
    }

    /// Every week shows its days; a locked recipe shows its name and its
    /// verdict from the catalogue, and opens the paywall.
    private var list: some View {
        let slot = app.currentSlot
        return LazyVStack(spacing: 0) {
            ForEach(days(for: slot), id: \.self) { dayIndex in
                if glimpseOnly && dayIndex == WeekPlan.glimpseDays - 1 {
                    daySection(dayIndex, slot: slot)
                        .mask(LinearGradient(stops: [.init(color: .black, location: 0),
                                                     .init(color: .black.opacity(0.45), location: 0.5),
                                                     .init(color: .clear, location: 1)],
                                             startPoint: .top, endPoint: .bottom))
                        .allowsHitTesting(false)
                        .padding(.bottom, -26)
                } else {
                    daySection(dayIndex, slot: slot)
                }
            }
        }
    }

    /// One day: a header and its rows. Today is a tinted block.
    @ViewBuilder
    private func daySection(_ dayIndex: Int, slot: WeekSlot) -> some View {
        let isToday = slot.offset == 0 && dayIndex == WeekDay.today
        /* Today's meal is the hero above; its row would say it twice. */
        let dishes = app.recipesOfSelectedWeek(on: dayIndex)
            .filter { !(isToday && $0.id == app.tonight?.id) }
            .compactMap { r in app.resultFor(r).map { (recipe: r, result: $0) } }

        if isToday {
            /* Today: the word in the header and a field wrapping the meal
             * and the snack. */
            VStack(alignment: .leading, spacing: 0) {
                dayHeader(dayIndex, slot: slot, today: true)
                dayBody(dayIndex, dishes: dishes, slot: slot)
            }
            .environment(\.rowCanvas, Tone.today)
            .background(Tone.today, in: RoundedRectangle(cornerRadius: Layout.mediumRadius, style: .continuous))
            .overlay { highlight(dayIndex) }
            /* The drop zone is the block itself, padding excluded. */
            .modifier(DropDayIf(active: slot.offset == 0, day: dayIndex,
                                targeted: $targetedDay) { id in
                if let r = app.recipeByID(id) { app.move(r, to: dayIndex) }
            })
            /* Narrower than the gutter: the block reaches further out than
             * the days around it. */
            .padding(.horizontal, 8)
            .padding(.top, 10)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                dayHeader(dayIndex, slot: slot, today: false)
                dayBody(dayIndex, dishes: dishes, slot: slot)
            }
            .overlay { highlight(dayIndex) }
            .modifier(DropDayIf(active: slot.offset == 0, day: dayIndex,
                                targeted: $targetedDay) { id in
                if let r = app.recipeByID(id) { app.move(r, to: dayIndex) }
            })
            /* The gap between days sits outside both drop zones, so a drop
             * there never lands on the wrong day. */
            .padding(.top, 13)
        }
    }

    /// The date line. Inside the block it loses the outer gutter, since the
    /// block supplies its own.
    private func dayHeader(_ dayIndex: Int, slot: WeekSlot, today: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            /* One string, so the eyebrow spaces the separator evenly. */
            Text(today
                 ? dayTitle(dayIndex, slot: slot) + " \u{00B7} " + String(localized: "today")
                 : dayTitle(dayIndex, slot: slot))
                .eyebrow(today ? Tone.text : Tone.text3)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, today ? Layout.gutter - 8 : Layout.gutter)
        .padding(.top, today ? 11 : 6)
        .padding(.bottom, 2)
    }

    /// The drop highlight, drawn over the day: the rows' opaque canvas would
    /// hide it underneath.
    @ViewBuilder
    private func highlight(_ dayIndex: Int) -> some View {
        if targetedDay == dayIndex {
            RoundedRectangle(cornerRadius: Layout.mediumRadius, style: .continuous)
                .fill(Tone.brand.opacity(0.10))
                .allowsHitTesting(false)
        }
    }

    @ViewBuilder
    private func dayBody(_ dayIndex: Int,
                         dishes: [(recipe: Recipe, result: AdaptedRecipe)],
                         slot: WeekSlot) -> some View {
        if dishes.isEmpty {
            EmptyDay()
                .padding(.horizontal, Layout.gutter)
                .padding(.top, 6)
        } else {
            ForEach(dishes, id: \.recipe.id) { pair in
                row(pair, slot: slot)
                if pair.recipe.id != dishes.last?.recipe.id {
                    Divider().overlay(Tone.hairline)
                        .padding(.leading, Layout.gutter + Layout.thumb + 15)
                }
            }
        }
    }

    @ViewBuilder
    private func row(_ pair: (recipe: Recipe, result: AdaptedRecipe),
                     slot: WeekSlot) -> some View {
        if pair.recipe.hasBody {
            CookedSwipe(recipe: pair.recipe,
                        cooked: app.cooked.contains(pair.recipe.id),
                        open: { zoom.open(pair.recipe.id) }) {
                RecipeRow(recipe: pair.recipe, result: pair.result,
                          cooked: app.cooked.contains(pair.recipe.id), zoomable: true)
                    /* Only the current week can be rearranged. */
                    .modifier(DraggableIf(active: slot.offset == 0,
                                          recipe: pair.recipe, result: pair.result))
                    /* Dropping one recipe on another exchanges them. */
                    .modifier(ExchangeIf(active: slot.offset == 0,
                                         recipe: pair.recipe,
                                         targeted: $targetedRecipe))
            }
        } else {
            /* A subscriber whose body has not arrived gets it fetched, not the offer. */
            Button {
                if app.subscribed { Task { await app.sync() } } else { showPaywall = true }
            } label: {
                RecipeRow(recipe: pair.recipe, result: pair.result, locked: true)
            }
            .buttonStyle(.plain)
        }
    }

    /// Recipes a locked week opens before the offer: the days ahead of the
    /// one that fades.
    private func readableCount(week offset: Int) -> Int {
        app.picks(week: offset).sorted { $0.key < $1.key }
            .prefix(WeekPlan.glimpseDays - 1)
            .reduce(0) { $0 + [$1.value.meal, $1.value.snack].compactMap { $0 }.count }
    }

    /// The date under a day header: "Monday 31", and the month when it turns.
    private func dayTitle(_ dayIndex: Int, slot: WeekSlot) -> String {
        let name = String(localized: WeekDay.fullValues[dayIndex])
        guard let d = slot.date(day: dayIndex) else { return name }
        let cal = Calendar.current
        let f = DateFormatter()
        f.locale = .current
        /* The month shows on the 1st and on the week's first day. */
        let firstOfMonth = cal.component(.day, from: d) == 1
        f.setLocalizedDateFormatFromTemplate(firstOfMonth || dayIndex == 0 ? "dMMM" : "d")
        return name + " " + f.string(from: d)
    }
}

/// An unplanned day says so and offers the one useful action.
private struct EmptyDay: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Nothing planned")
                .scaledFont(Type.body, weight: .semibold)
                .foregroundStyle(Tone.text)
            Text("Drag a recipe here from another day, or cook something you already know.")
                .scaledFont(Type.caption)
                .foregroundStyle(Tone.text2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Tone.text.opacity(0.03),
                    in: RoundedRectangle(cornerRadius: Layout.mediumRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Layout.mediumRadius, style: .continuous)
                .strokeBorder(Tone.hairline, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
        }
    }
}

extension RecipesScreen {

    // MARK: - Data

    private var pairs: [(recipe: Recipe, result: AdaptedRecipe)] { app.pairs }

    private var week: [Recipe] { app.weekRecipes }

    /// Today's meal, from the sequence. Falls back on the week when today
    /// holds none.
    private var heroPair: (recipe: Recipe, result: AdaptedRecipe)? {
        if let t = app.tonight, let r = app.resultFor(t) { return (t, r) }
        let inWeek = pairs.filter { p in week.contains { $0.id == p.recipe.id } }
        let pool = inWeek.isEmpty ? pairs : inWeek
        return pool.first { $0.recipe.isMeal } ?? pool.first
    }

    /// On next week, for a subscriber: open from Friday, for the weekend's
    /// shopping; before that, when it opens.
    private var nextWeekNote: some View {
        HStack(spacing: 10) {
            Miette(pose: app.nextWeekOpen ? .star : .nap, size: 58)
            VStack(alignment: .leading, spacing: 2) {
                Text(app.nextWeekOpen ? LocalizedStringKey("Next week is ready") : LocalizedStringKey("Next week opens on Friday"))
                    .scaledFont(Type.body, weight: .bold)
                    .foregroundStyle(Tone.upsellText)
                Text(app.nextWeekOpen ? LocalizedStringKey("Out every Friday — shop for it this weekend.") : LocalizedStringKey("In time for the weekend’s shopping."))
                    .scaledFont(Type.caption)
                    .foregroundStyle(Tone.upsellText2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(Tone.upsellField, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .padding(.horizontal, Layout.gutter)
        .padding(.top, 12)
    }

    // MARK: - Tail

    /// The offer, under the week while recipes stay locked. The price line is
    /// the App Store's, shown once StoreKit answers.
    @ViewBuilder
    private var upsell: some View {
        let locked = app.recipes.filter { !$0.hasBody }.count
        if locked > 0 && !app.subscribed {
            Button { showPaywall = true } label: {
                VStack(alignment: .leading, spacing: 0) {
                    Text("With a subscription").eyebrow(Tone.brand)

                    /* What the subscription gives, not a count of the pool. */
                    Text("Fourteen new recipes every Monday")
                        .scaledFont(Type.heading, weight: .bold)
                        .foregroundStyle(Tone.upsellText)
                        .padding(.top, 7)

                    Text(String(format: String(localized: "Last week stays open, and everything you save stays yours — all adapted to %@"),
                                profile.firstName))
                        .scaledFont(Type.caption)
                        .foregroundStyle(Tone.upsellText2)
                        .padding(.top, 5)

                    if let priceLine = app.subscription.priceLine {
                        Text(priceLine)
                            .scaledFont(Type.caption)
                            .foregroundStyle(Tone.upsellText2)
                            .padding(.top, 2)
                    }

                    /* Solid, in the action colour. */
                    Text("See plans")
                        .scaledFont(Type.caption, weight: .semibold)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 15)
                        .padding(.vertical, 8)
                        .background(Tone.brandGradient, in: Capsule())
                        .shadow(color: Tone.brandFill.opacity(0.3), radius: 8, y: 4)
                        .padding(.top, 13)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(17)
                /* A warm peach field with a thin brand rim. */
                .background {
                    RoundedRectangle(cornerRadius: Layout.cardRadius, style: .continuous)
                        .fill(Tone.upsellField)
                        .overlay {
                            RoundedRectangle(cornerRadius: Layout.cardRadius, style: .continuous)
                                .strokeBorder(Tone.brand.opacity(0.18), lineWidth: 1)
                        }
                }
            }
            .buttonStyle(.plain)
            .padding(.horizontal, Layout.gutter)
            .padding(.top, 16)
        }
    }

    private var disclaimer: some View {
        Text(Settings.medicalDisclaimer)
            .scaledFont(Type.note)
            .foregroundStyle(Tone.text3)
            .lineSpacing(2)
            .padding(.horizontal, Layout.gutter)
            .padding(.top, 32)
    }
}

// MARK: - Pieces

/// The verdict over a photo. Glass, because it floats above content.
struct VerdictPill: View {
    let result: AdaptedRecipe
    let firstName: String

    var body: some View {
        HStack(spacing: 8) {
            VerdictMark(status: result.status)
            Text(phrase)
                .scaledFont(Type.secondary, weight: .semibold)
                /* The system picks the vibrant tone; the verdict dot keeps
                 * its own colour. */
                .foregroundStyle(.primary)
        }
        .padding(.leading, 13)
        .padding(.trailing, 16)
        .padding(.vertical, 9)
        .glass(Capsule())
    }

    private var phrase: String {
        switch result.status {
        case .asIs: return String(localized: "Ready as is")
        case .adapted:
            /* Past tense: the swap is already made. */
            let n = result.swapCount
            return String(format: n > 1 ? String(localized: "%lld swaps made")
                                        : String(localized: "%lld swap made"), n)
        case .notAdaptable:
            return String(format: String(localized: "Not this one for %@"), firstName)
        case .unknown: return String(localized: "Needs checking")
        }
    }
}

/// A day of the current week receives a dragged recipe; other weeks do not.
private struct DropDayIf: ViewModifier {
    let active: Bool
    let day: Int
    @Binding var targeted: Int?
    let receive: (String) -> Void

    @ViewBuilder
    func body(content: Content) -> some View {
        if active {
            content.dropDestination(for: String.self) { ids, _ in
                guard let id = ids.first else { return false }
                withAnimation(.soft(0.25)) { receive(id) }
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                return true
            } isTargeted: { over in
                targeted = over ? day : (targeted == day ? nil : targeted)
            }
        } else {
            content
        }
    }
}

/// A horizontal pan that never starts on a vertical touch, so the list keeps
/// scrolling. A SwiftUI DragGesture cannot decline a touch this way.
private struct HorizontalPan: UIGestureRecognizerRepresentable {
    let onChange: (CGFloat) -> Void
    let onEnd: (CGFloat, CGFloat) -> Void

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        /* Vertical touches are left to the scroll view. */
        @objc func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard let pan = g as? UIPanGestureRecognizer else { return false }
            let v = pan.velocity(in: pan.view)
            return abs(v.x) > abs(v.y)
        }

        @objc func gestureRecognizer(_ g: UIGestureRecognizer,
                                     shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            true
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.delegate = context.coordinator
        return pan
    }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        let x = pan.translation(in: pan.view).x
        switch pan.state {
        case .changed: onChange(x)
        case .ended, .cancelled, .failed: onEnd(x, pan.velocity(in: pan.view).x)
        default: break
        }
    }
}

/// What a row paints behind itself. Opaque, so the swipe pill stays hidden
/// behind the row; today's block sets it to its own field, so the block
/// reads as one surface instead of a header with a hole under it.
private struct RowCanvasKey: EnvironmentKey {
    static let defaultValue: Color = Tone.canvas
}

extension EnvironmentValues {
    var rowCanvas: Color {
        get { self[RowCanvasKey.self] }
        set { self[RowCanvasKey.self] = newValue }
    }
}

/// The week row: opening the recipe, and marking it cooked with a swipe.
private struct CookedSwipe<Content: View>: View {
    @Environment(\.rowCanvas) private var rowCanvas
    @Environment(AppState.self) private var app
    let recipe: Recipe
    let cooked: Bool
    let open: () -> Void
    @ViewBuilder let content: Content

    @State private var offset: CGFloat = 0
    private let threshold: CGFloat = 78

    var body: some View {
        row
            .contentShape(.rect)
            .onTapGesture { if offset == 0 { open() } else { close() } }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(named: Text(cooked ? "Not cooked" : "Cooked")) {
                if cooked { app.unmarkCooked(recipe.id) } else { app.markCooked(recipe.id) }
            }
    }

    private var row: some View {
        rowBody.gesture(HorizontalPan(onChange: follow, onEnd: release))
    }

    /// How far the pill has filled: nothing for the first few points, full
    /// at the threshold. One number drives the fill, the glyph, the rim and
    /// the size, so they cannot disagree.
    private var fill: CGFloat {
        max(0, min(1, (-offset - 8) / (threshold - 8)))
    }

    private var rowBody: some View {
        content
            .background(rowCanvas)
            .offset(x: offset)
            .background(alignment: .trailing) {
                if offset < -4 { pill }
            }
            .onChange(of: fill >= 1) { _, full in
                if full { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
            }
    }

    /// A glass pill whose tint fills with the swipe: brand to mark cooked,
    /// ink to undo.
    private var pill: some View {
        let tint = cooked ? Tone.text : Tone.brand
        let t = fill
        /* The glyph is drawn over the tint and blends from the tint colour
         * to the canvas as the fill rises. */
        return Circle()
            .fill(tint.opacity(t))
            .frame(width: 38, height: 38)
            .background { Circle().fill(.clear).glass(Circle()) }
            .overlay {
                Image(systemName: cooked ? "arrow.uturn.backward" : "checkmark")
                    .scaledFont(Type.heading, weight: .semibold)
                    .foregroundStyle(tint.mix(with: Tone.canvas, by: Double(t)))
            }
            .scaleEffect(1 + 0.08 * t)
            .padding(.trailing, 13)
            .accessibilityLabel(Text(cooked ? "Not cooked" : "Cooked"))
    }

    /// A dead zone before the row moves: a UIKit pan has no minimum distance,
    /// and an ordinary tap moves a few points.
    private let deadZone: CGFloat = 12

    /// The row follows the finger, and resists past the threshold rather than
    /// stopping dead.
    private func follow(_ x: CGFloat) {
        let d = x + deadZone
        guard d < 0 else { if offset != 0 { offset = 0 }; return }
        offset = d < -threshold ? -threshold + (d + threshold) / 3 : d
    }

    /// Release commits once the pill is full, or on a deliberate flick.
    private func release(_ x: CGFloat, _ velocity: CGFloat) {
        let commit = fill >= 1 || (fill > 0.7 && velocity < -1400)
        close()
        guard commit else { return }
        if cooked { app.unmarkCooked(recipe.id) } else { app.markCooked(recipe.id) }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    /// Springs the row back; no animation under Reduce Motion.
    private func close() {
        withAnimation(.soft(0.3)) { offset = 0 }
    }
}

/// A row as a drop target: the dragged recipe and this one exchange places.
private struct ExchangeIf: ViewModifier {
    @Environment(AppState.self) private var app
    let active: Bool
    let recipe: Recipe
    @Binding var targeted: String?

    @ViewBuilder
    func body(content: Content) -> some View {
        if active {
            content
                .overlay {
                    if targeted == recipe.id {
                        RoundedRectangle(cornerRadius: Layout.mediumRadius, style: .continuous)
                            .fill(Tone.brand.opacity(0.12))
                            .allowsHitTesting(false)
                    }
                }
                .dropDestination(for: String.self) { ids, _ in
                    guard let id = ids.first, id != recipe.id else { return false }
                    withAnimation(.soft(0.25)) { app.exchange(id, recipe.id) }
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    return true
                } isTargeted: { over in
                    targeted = over ? recipe.id : (targeted == recipe.id ? nil : targeted)
                }
        } else {
            content
        }
    }
}

/// A row is draggable only on the week that can be rearranged.
private struct DraggableIf: ViewModifier {
    let active: Bool
    let recipe: Recipe
    let result: AdaptedRecipe

    @ViewBuilder
    func body(content: Content) -> some View {
        if active {
            /* `draggable` claims the touch on contact and beats any
             * DragGesture: the cooked swipe uses a UIKit pan for that reason. */
            content
                .draggable(recipe.id) {
                    RecipeRow(recipe: recipe, result: result)
                        .frame(width: 260)
                        .background(Tone.cardTop,
                                    in: RoundedRectangle(cornerRadius: Layout.mediumRadius, style: .continuous))

                }
        } else {
            content
        }
    }
}

struct RecipeRow: View {
    let recipe: Recipe
    let result: AdaptedRecipe

    /// A recipe of a locked week: the name, time and verdict stay visible
    /// behind a lock.
    var locked: Bool = false
    var cooked: Bool = false
    /// The photo the recipe zooms out of when it opens.
    var zoomable: Bool = false
    /// Search: what was typed, marked in the name, and the ingredient that
    /// matched when the name did not.
    var highlight: String? = nil
    var matchedIngredient: String? = nil

    var body: some View {
        HStack(spacing: 15) {
            Group {
                if locked {
                    RoundedRectangle(cornerRadius: Layout.thumbRadius, style: .continuous)
                        .fill(Tone.text.opacity(0.05))
                        .overlay {
                            Image(systemName: "lock.fill")
                                .scaledFont(Type.body, weight: .medium)
                                .foregroundStyle(Tone.text3)
                        }
                } else {
                    RecipeVisual(recipe: recipe, result: result, compact: true)
                        .clipShape(RoundedRectangle(cornerRadius: Layout.thumbRadius,
                                                    style: .continuous))
                }
            }
            /* One size for every row; a snack is told apart by its warm field
             * and its subtitle. */
            .frame(width: Layout.thumb, height: Layout.thumb)
            .zoomSource(recipe.id, enabled: zoomable && !locked)
            .background(recipe.isSnack ? Tone.swap.opacity(0.10) : .clear,
                        in: RoundedRectangle(cornerRadius: Layout.thumbRadius, style: .continuous))
                .shadow(color: .black.opacity(recipe.isSnack ? 0.12 : 0.2), radius: 7, y: 4)
                .saturation(result.status == .notAdaptable ? 0.3 : 1)

            VStack(alignment: .leading, spacing: 4) {
                Text(nameText)
                    .scaledFont(Type.heading)
                    .foregroundStyle(Tone.text)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                /* The verdict mark leads the line when there is something to
                 * know. The word stays in ink for contrast. */
                HStack(spacing: 6) {
                    if result.status != .asIs {
                        VerdictMark(status: result.status, size: 8)
                    }
                    subtitleLine
                        .scaledFont(Type.body)
                        .foregroundStyle(Tone.text2)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 8)

            /* Set by "Done" in cooking mode. Ink, so it is not read as a
             * verdict. */
            if cooked {
                Image(systemName: "checkmark")
                    .scaledFont(Type.micro, weight: .semibold)
                    .foregroundStyle(Tone.text3)
                    .accessibilityLabel(Text("Cooked"))
            }
        }
        .padding(.horizontal, Layout.gutter)
        .padding(.vertical, 13)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityValue(Text(locked ? String(localized: "Locked, with Premium") : ""))
        .accessibilityHint(Text(spoken))
    }

    private var nameText: AttributedString {
        var name = AttributedString(recipe.name)
        if let highlight { SearchText.mark(highlight, in: &name) }
        return name
    }

    private var subtitleLine: Text {
        guard result.status != .asIs else { return detailLine }
        return Text(Verdict.token(result)).fontWeight(.semibold).foregroundColor(Tone.text)
            + Text(verbatim: " \u{00B7} ") + detailLine
    }

    /// The category, time and yield; in search, the yield gives way to the
    /// ingredient that matched.
    private var detailLine: Text {
        guard let ingredient = matchedIngredient?.lowercased() else { return Text(recipe.subtitle) }
        var has = AttributedString(String(format: String(localized: "has %@"), ingredient))
        SearchText.mark(ingredient, in: &has)
        let brief = [Format.translated(recipe.category)] + (recipe.timeMinutes.map { ["\($0) min"] } ?? [])
        return Text(brief.joined(separator: " \u{00B7} ") + " \u{00B7} ") + Text(has)
    }

    /// What VoiceOver adds: the mark carries no word, and "Ready" is not shown.
    private var spoken: String {
        switch result.status {
        case .asIs: return String(localized: "Ready as is")
        case .adapted: return String(format: String(localized: "Adapted, %lld swaps"), result.swapCount)
        case .notAdaptable: return String(localized: "Not adaptable")
        case .unknown: return String(localized: "Unknown ingredient")
        }
    }
}
