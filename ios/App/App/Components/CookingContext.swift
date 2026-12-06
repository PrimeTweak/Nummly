// CookingContext.swift The child pill, the avatars and the week strips:
// pieces that appear on more than one screen.

import SwiftUI
/* UIApplication, for dropping the keyboard. */
import UIKit

// MARK: - Context header

/// The child being cooked for, over the hero photo. In a family with two children
/// on different profiles, cooking for the wrong one is the worst failure this
/// app can have — so it is never more than a glance away.
struct CookingContextHeader: View {
    /// Avatar and first name only: on a screen whose title already occupies
    /// the left of the bar, the full pill would take the whole line and push
    /// the content down.
    var compact: Bool = false

    /// Draws its own glass, or none when a toolbar supplies it.
    var ownGlass: Bool = true

    /// A canvas backing under the glass. Not needed over the system's scroll
    /// edge effect, which already softens what passes beneath.
    var backed: Bool = true

    @Environment(AppState.self) private var app
    /* The app presents the sheet: a flag kept here would be lost when the
     * pill is recreated by the tap. */
    @Environment(\.presentSheet) private var present

    var body: some View {
        Button { present(.childPicker) } label: {
            HStack(spacing: 9) {
                ProfileAvatar(profile: app.activeProfile,
                              familyMode: app.familyMode, size: 30)
                VStack(alignment: .leading, spacing: 0) {
                    Text(title)
                        .scaledFont(compact ? Type.caption : Type.secondary, weight: .semibold)
                        .foregroundStyle(Tone.text)
                    /* The age and the allergies are the point of this pill —
                     * but only where it owns the line. Beside a title they
                     * would wrap it to two rows. */
                    if !compact {
                        Text(subtitle)
                            .scaledFont(Type.label)
                            .foregroundStyle(Tone.text2)
                            .lineLimit(1)
                    }
                }
                Image(systemName: "chevron.down")
                    .scaledFont(Type.label, weight: .semibold)
                    .foregroundStyle(Tone.text3)
            }
            .padding(.horizontal, ownGlass ? 13 : 4)
            .padding(.vertical, ownGlass ? 8 : 2)
            .contentShape(Capsule())
        }
        /* Backed: regular glass refracts what scrolls beneath, and a row title
         * would read through the child's name. */
        .background { if ownGlass && backed { Capsule().fill(Tone.canvas.opacity(0.88)) } }
        .glassIf(ownGlass)
        .buttonStyle(.plain)
        .accessibilityLabel("\(title). \(subtitle). Tap to switch.")
    }

    private var title: String {
        app.familyMode
            ? String(localized: "Everyone")
            : app.activeProfile.firstName
    }

    private var subtitle: String {
        let p = app.activeProfile
        let names = app.allergenNames(p.allergens)
        if names.isEmpty {
            return String(format: String(localized: "%@ — no allergen avoided"),
                          Format.age(p.ageMonths))
        }
        return String(format: String(localized: "%@ — no %@"),
                      Format.age(p.ageMonths), Format.list(names))
    }
}

struct ProfileAvatar: View {
    let profile: ChildProfile
    var familyMode = false
    var size: CGFloat = 44

    var body: some View {
        if familyMode {
            /* "Everyone" in ink, inverted with the appearance, rather than a
             * blue the palette does not hold. */
            ZStack {
                Circle().fill(LinearGradient(colors: [Tone.text2, Tone.text],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                Circle().strokeBorder(.white.opacity(0.35), lineWidth: 0.75)
                Image(systemName: "person.2.fill")
                    .scaledFont(size * 0.38, weight: .semibold)
                    .foregroundStyle(Tone.canvas)
            }
            .frame(width: size, height: size)
            .shadow(color: Tone.text.opacity(0.4), radius: size * 0.14, y: size * 0.09)
        } else if let buddy = profile.buddy {
            BuddyBadge(buddy: buddy, size: size)
                .shadow(color: buddy.tint.opacity(0.35), radius: size * 0.14, y: size * 0.09)
        } else {
            InitialBadge(name: profile.firstName, size: size)
        }
    }
}

/// The child's initial on the brand disc: the default look, always free.
struct InitialBadge: View {
    let name: String
    var size: CGFloat = 44

    var body: some View {
        ZStack {
            Circle().fill(Tone.brandGradient)
            Circle().strokeBorder(.white.opacity(0.35), lineWidth: 0.75)
            if let letter = name.first {
                Text(String(letter).uppercased())
                    .scaledFont(size * 0.40, weight: .bold)
                    .foregroundStyle(Tone.onFill)
            } else {
                Image(systemName: "character")
                    .scaledFont(size * 0.38, weight: .semibold)
                    .foregroundStyle(Tone.onFill)
            }
        }
        .frame(width: size, height: size)
        .shadow(color: Tone.brandFill.opacity(0.4), radius: size * 0.14, y: size * 0.09)
    }
}

// MARK: - Child picker

/// How many recipes a profile opens up, in the child picker.
struct TallyLine: View {
    let tally: AppState.ProfileTally

    var body: some View {
        if tally.total > 0 {
            /* One number: what a parent picking a child wants to know. */
            HStack(spacing: 4) {
                Text("\(tally.total)").scaledFont(Type.label, weight: .bold)
                Text("recipes").scaledFont(Type.label)
            }
            .foregroundStyle(Tone.yes)
            .padding(.top, 3)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(tally.total) recipes")
        }
    }
}

// MARK: - Top bar

/// The child pill at the top of a tab, with a sync chip beside it when the
/// app has news.
struct ChildTopBar: View {
    @Environment(AppState.self) private var app
    @State private var expanded = false
    /// Passed to the pill: false over the system's scroll edge effect.
    var backed: Bool = true
    /// Shares the week; the button shows only where it is passed.
    var share: (() -> Void)? = nil

    /// The pill never yields its place. A sync message is a one-word chip
    /// beside it; a tap unfolds the full text under the row for a moment.
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                if let share {
                    Button(action: share) {
                        Image(systemName: "square.and.arrow.up")
                            .scaledFont(Type.heading, weight: .semibold)
                            .foregroundStyle(Tone.text)
                            .frame(width: 44, height: 44)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .glass(Circle())
                    .accessibilityLabel(Text("Share the week"))
                }
                Spacer(minLength: 0)
                if let message = app.syncMessage {
                    Button {
                        withAnimation(.soft(0.22)) { expanded.toggle() }
                        if expanded {
                            Task {
                                try? await Task.sleep(for: .seconds(5))
                                withAnimation(.soft(0.22)) { expanded = false }
                            }
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Circle().fill(Tone.swap).frame(width: 6, height: 6)
                            /* Ink, not amber: amber on its own wash is 4.1:1.
                             * The dot carries the colour. */
                            Text(app.isOffline ? "Offline" : "Tap to read")
                                .scaledFont(Type.label, weight: .semibold)
                                .foregroundStyle(Tone.text)
                        }
                        .padding(.horizontal, 10)
                        .frame(height: 30)
                        .background(Tone.swap.opacity(0.12), in: Capsule())
                        .overlay { Capsule().strokeBorder(Tone.swap.opacity(0.3), lineWidth: 0.5) }
                        .tapArea(30)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(message))
                }
                CookingContextHeader(compact: true, backed: backed)
            }
            if expanded, let message = app.syncMessage {
                Text(message)
                    .scaledFont(Type.note)
                    .foregroundStyle(Tone.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Tone.swap.opacity(0.12),
                                in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .transition(.opacity)
            }
        }
        .padding(.horizontal, Layout.gutter)
    }
}

/// Seven days, for Shopping, with a dot per recipe planned on each.
struct DayStrip: View {
    @Binding var selected: Int
    /// How many recipes sit on each day, for the dots.
    let counts: [Int]

    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<7, id: \.self) { day in
                Button {
                    withAnimation(.soft(0.26)) {
                        selected = day
                    }
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                } label: {
                    DayTile(day: day, selected: day == selected,
                            count: day < counts.count ? counts[day] : 0)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

private struct DayTile: View {
    let day: Int
    let selected: Bool
    let count: Int

    var body: some View {
        VStack(spacing: 0) {
            Text(WeekDay.short[day])
                .scaledFont(Type.micro, weight: .bold, design: .monospaced)
                .kerning(0.8)
                .foregroundStyle(selected ? Tone.canvas.opacity(0.6) : Tone.text2)

            /* The day of the month, not the index in the plan. */
            Text("\(WeekDay.dayNumber(for: day))")
                .scaledFont(Type.secondary, weight: .bold)
                .kerning(-0.3)
                .foregroundStyle(selected ? Tone.canvas : Tone.text)
                .padding(.top, 2)

            HStack(spacing: 2.5) {
                if count == 0 {
                    Capsule().frame(width: 9, height: 1.5)
                        .foregroundStyle(Tone.text.opacity(0.14))
                } else {
                    ForEach(0..<min(count, 3), id: \.self) { _ in
                        Circle().frame(width: 4, height: 4)
                            .foregroundStyle(selected ? Tone.canvas.opacity(0.85) : Tone.brand)
                    }
                }
            }
            .frame(height: 5)
            .padding(.top, 3)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 7)
        .background {
            RoundedRectangle(cornerRadius: Layout.mediumRadius, style: .continuous)
                .fill(selected ? AnyShapeStyle(Tone.text)
                               : AnyShapeStyle(Tone.text.opacity(0.042)))
        }
        .contentShape(.rect)
    }
}

/// Three weeks: the one before, this one, the one after: a locked week keeps
/// its count and shows a padlock.
struct WeekRail: View {
    @Binding var selected: Int
    let slots: [WeekSlot]

    var body: some View {
        HStack(spacing: 6) {
            ForEach(slots) { slot in
                Button {
                    withAnimation(.soft(0.3)) {
                        selected = slot.offset
                    }
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                } label: {
                    WeekTile(slot: slot, selected: slot.offset == selected)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

private struct WeekTile: View {
    let slot: WeekSlot
    let selected: Bool

    private var title: LocalizedStringKey {
        switch slot.offset {
        case -1: return "Last week"
        case 0:  return "This week"
        default: return "Next week"
        }
    }

    var body: some View {
        VStack(spacing: 2) {
            Text(title)
                .scaledFont(Type.micro, weight: .bold, design: .monospaced)
                .kerning(0.7)
                .textCase(.uppercase)
                .foregroundStyle(selected ? Tone.canvas.opacity(0.6) : Tone.text2)

            Text(slot.span())
                .scaledFont(Type.caption, weight: .bold)
                .kerning(-0.2)
                .foregroundStyle(selected ? Tone.canvas : Tone.text)
                .lineLimit(1)
                .minimumScaleFactor(0.75)

            if slot.unlocked {
                Text(String(format: String(localized: "%lld recipes"), slot.count))
                    .scaledFont(Type.micro)
                    .foregroundStyle(selected ? Tone.canvas.opacity(0.5) : Tone.text3)
                    .lineLimit(1)
            } else {
                /* What the tab offers, not what it forbids: the recipes open
                 * to read there, out of the week's. */
                HStack(spacing: 3) {
                    Image(systemName: "eye").scaledFont(Type.micro)
                    Text(String(format: String(localized: "%lld of %lld"), slot.readable, slot.count))
                        .scaledFont(Type.micro, weight: .semibold)
                }
                .foregroundStyle(selected ? Tone.canvas.opacity(0.62) : Tone.text3)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .padding(.horizontal, 6)
        .background {
            RoundedRectangle(cornerRadius: Layout.mediumRadius, style: .continuous)
                .fill(selected ? AnyShapeStyle(Tone.text)
                               : AnyShapeStyle(Tone.text.opacity(0.045)))
        }
        .overlay {
            RoundedRectangle(cornerRadius: Layout.mediumRadius, style: .continuous)
                .strokeBorder(selected ? .clear : Tone.hairline, lineWidth: 1)
        }
        .contentShape(.rect)
    }
}
