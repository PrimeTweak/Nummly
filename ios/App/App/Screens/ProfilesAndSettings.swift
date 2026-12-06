// ProfilesAndSettings.swift The Family tab and the child editor. Children's
// profiles never leave the device.

import SwiftUI

// MARK: - Profiles

struct ProfileEditor: View {
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State var profile: ChildProfile
    /// False for a child not saved yet: there is nothing to remove.
    var canRemove = false
    @State private var confirmRemove = false
    /// The picker keeps only a buddy this child may have, so the draft never
    /// holds one the subscription closes.
    @State private var showBuddies = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    preview

                    VStack(alignment: .leading, spacing: 9) {
                        FieldLabel("First name")
                        TextField("First name", text: $profile.name)
                            .textInputAutocapitalization(.words)
                            .autocorrectionDisabled()
                            .scaledFont(Type.title, weight: .semibold)
                            .foregroundStyle(Tone.text)
                            .padding(14)
                            .background(Tone.surface,
                                        in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }

                    buddyRow

                    VStack(alignment: .leading, spacing: 9) {
                        FieldLabel("Age")
                        AgePicker(ageMonths: $profile.ageMonths)
                    }

                    VStack(alignment: .leading, spacing: 9) {
                        FieldLabel("Allergens avoided")
                        /* The onboarding's pad, shared so both screens match. */
                        AllergenPad(selected: $profile.allergens, families: app.knownAllergens)
                    }

                    if canRemove {
                        Button(role: .destructive) { confirmRemove = true } label: {
                            Text("Remove this child")
                                .scaledFont(Type.body, weight: .medium)
                                .frame(maxWidth: .infinity)
                                .frame(height: Layout.tapTarget)
                        }
                        .foregroundStyle(Tone.no)
                        .background(Tone.no.opacity(0.08),
                                    in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .padding(.top, 8)
                    }
                }
                .padding(.horizontal, Layout.gutter)
                .padding(.vertical, 20)
            }
            .background(Tone.canvas.ignoresSafeArea())
            .alert("Remove this profile?", isPresented: $confirmRemove) {
                Button("Remove", role: .destructive) { app.remove(profile); dismiss() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("The week and the shopping list will be rebuilt for the children who remain.")
            }
            .sheet(isPresented: $showBuddies) {
                BuddyPicker(profile: profile) { profile.buddy = $0 }
            }
            .navigationTitle(profile.name.isEmpty ? "New child" : profile.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if profile.name.trimmingCharacters(in: .whitespaces).isEmpty {
                            profile.name = String(localized: "My child")
                        }
                        app.save(profile)
                        dismiss()
                    }
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }

    /// The chosen look, large. A buddy hops when tapped.
    private var preview: some View {
        VStack(spacing: 8) {
            if let buddy = profile.buddy {
                BuddyBadge(buddy: buddy, size: 150, lively: true, pokes: true)
                    .shadow(color: buddy.tint.opacity(0.3), radius: 18, y: 8)
            } else {
                InitialBadge(name: profile.firstName, size: 150)
            }
            Text(profile.buddy?.name ?? String(localized: "Initial"))
                .scaledFont(Type.body, weight: .semibold)
                .foregroundStyle(Tone.text)
            if profile.buddy != nil {
                Text("Tap it to say hi")
                    .scaledFont(Type.caption)
                    .foregroundStyle(Tone.text3)
            }
        }
        .frame(maxWidth: .infinity)
        .animation(.soft(0.22), value: profile.buddyID)
    }

    /// The buddy in one row; the picker opens on its own sheet.
    private var buddyRow: some View {
        VStack(alignment: .leading, spacing: 9) {
            FieldLabel("Buddy")
            Button { showBuddies = true } label: {
                HStack(spacing: 12) {
                    if let buddy = profile.buddy {
                        BuddyBadge(buddy: buddy, size: 40)
                    } else {
                        InitialBadge(name: profile.firstName, size: 40)
                    }
                    Text(profile.buddy?.name ?? String(localized: "Initial"))
                        .scaledFont(Type.body, weight: .semibold)
                        .foregroundStyle(Tone.text)
                    Spacer(minLength: 8)
                    if !app.subscribed {
                        Label("Premium", systemImage: "lock.fill")
                            .scaledFont(Type.caption, weight: .semibold)
                            .foregroundStyle(Tone.brand)
                    }
                    Image(systemName: "chevron.right")
                        .scaledFont(Type.caption, weight: .semibold)
                        .foregroundStyle(Tone.text3)
                }
                .padding(12)
                .background(Tone.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
    }
}

struct FieldLabel: View {
    let text: LocalizedStringKey
    init(_ text: LocalizedStringKey) { self.text = text }

    var body: some View {
        Text(text)
            .eyebrow()
    }
}

// MARK: - Settings

struct SettingsScreen: View {
    @Environment(AppState.self) private var app
    @Environment(\.navigate) private var navigate
    @State private var showSettings = false
    @State private var editing: ChildProfile?
    @State private var buddyFor: ChildProfile?

    /* Split into sections: one large body is too slow to type-check. */
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center) {
                    Text("Family")
                        .scaledFont(Type.display)
                        .foregroundStyle(Tone.text)
                    Spacer(minLength: 8)
                    /* Settings open from the gear; the tab is about the
                     * children. */
                    Button { showSettings = true } label: {
                        Image(systemName: "gearshape")
                            .scaledFont(Type.heading, weight: .semibold)
                            .foregroundStyle(Tone.text)
                            .frame(width: 44, height: 44)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .glass(Circle())
                    .accessibilityLabel(Text("Settings"))
                }
                .padding(.top, 8)

                childrenSection
                tableSection
            }
            .padding(.horizontal, Layout.gutter)
            .padding(.bottom, 130)
        }
        .background(Tone.canvas.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .softTopBar { EmptyView() }
        .sheet(isPresented: $showSettings) { SettingsSheet() }
        .sheet(item: $buddyFor) { p in
            BuddyPicker(profile: p) { buddy in
                var kept = p
                kept.buddy = buddy
                app.save(kept)
            }
        }
    }

    private var childrenSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Your children").eyebrow().padding(.top, 26).padding(.bottom, 9)
            ForEach(Array(app.profiles.enumerated()), id: \.element.id) { i, p in
                ChildCard(profile: p, index: i, figures: app.figures(for: p),
                          allergens: p.allergens.map { (id: $0, name: app.allergenName($0)) },
                          buddyOpen: app.subscribed,
                          edit: { editing = p }, chooseBuddy: { buddyFor = p },
                          history: { navigate(.cooked) }, tastes: { navigate(.tastes(p.id)) })
                    .padding(.bottom, 12)
            }
            /* A new profile and a new id on every tap, so a second child
             * never replaces the first. */
            Button { editing = ChildProfile(name: "", ageMonths: 9, allergens: []) } label: {
                HStack(spacing: 12) {
                    Image(systemName: "plus")
                        .scaledFont(Type.heading, weight: .semibold)
                        .foregroundStyle(Tone.brand)
                        .frame(width: 40, height: 40)
                        .background(Tone.brand.opacity(0.10), in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Add a child")
                            .scaledFont(Type.body, weight: .semibold)
                            .foregroundStyle(Tone.brand)
                        Text("Each child gets their own safe list.")
                            .scaledFont(Type.caption)
                            .foregroundStyle(Tone.text2)
                    }
                    Spacer(minLength: 0)
                }
                .padding(14)
                .background {
                    RoundedRectangle(cornerRadius: Layout.cardRadius, style: .continuous)
                        .strokeBorder(Tone.text.opacity(0.18),
                                      style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
        .sheet(item: $editing) { p in
            ProfileEditor(profile: p, canRemove: app.profiles.contains { $0.id == p.id })
        }
    }

    /// One week that works for everyone: the youngest age, every allergen,
    /// and the real count of recipes that serve all of them.
    @ViewBuilder
    private var tableSection: some View {
        if app.profiles.count > 1 {
            let t = app.tableFigures
            VStack(alignment: .leading, spacing: 0) {
                Text("Everyone at the table").eyebrow().padding(.top, 26).padding(.bottom, 9)
                VStack(alignment: .leading, spacing: 10) {
                    Toggle(isOn: Binding(get: { app.familyMode }, set: { _ in app.toggleFamilyMode() })) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(String(format: String(localized: "Cook for all %lld"), app.profiles.count))
                                .scaledFont(Type.body, weight: .medium).foregroundStyle(Tone.text)
                            Text("One week that works for everyone: the youngest age, every allergen combined.")
                                .scaledFont(Type.caption).foregroundStyle(Tone.text2)
                        }
                    }
                    .tint(Tone.brand)
                    HStack(spacing: 4) {
                        Chip(text: String(format: String(localized: "%lld MONTHS"), t.youngestMonths), tone: Tone.text, tint: Tone.text.opacity(0.08))
                        ForEach(t.allergens, id: \.self) { a in
                            Chip(text: String(localized: "NO ") + app.allergenName(a).uppercased(), tone: Tone.swapInk, tint: Tone.swap.opacity(0.12))
                        }
                    }
                    .lineLimit(1)
                    HStack(spacing: 6) {
                        Figure(value: t.safeForAll, label: String(localized: "SAFE FOR ALL"), tone: Tone.text)
                        Figure(value: t.needASwap, label: String(localized: "NEED A SWAP"), tone: Tone.swap)
                    }
                }
                .padding(13)
                .card()
            }
        }
    }
}

// MARK: - Family cards

/// One child: what they avoid, this week's split and what has been cooked.
/// The card opens the editor; the avatar and the strip open the buddies.
private struct ChildCard: View {
    let profile: ChildProfile
    let index: Int
    let figures: AppState.ChildFigures
    let allergens: [(id: String, name: String)]
    let buddyOpen: Bool
    let edit: () -> Void
    let chooseBuddy: () -> Void
    let history: () -> Void
    let tastes: () -> Void

    /* Brand, amber, green, in order of adding. Fills, so the white initial
     * keeps its contrast. */
    private var avatar: Color { [Tone.brandFill, Tone.swapFill, Tone.yesFill][index % 3] }

    /// Monday first, in the phone's language.
    private static let initials: [String] = {
        let s = Calendar.current.veryShortStandaloneWeekdaySymbols
        return (0..<7).map { s[($0 + 1) % 7] }
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            identity
            if !allergens.isEmpty {
                allergenChips
            }
            if profile.buddy == nil {
                BuddyStrip(firstName: profile.firstName, open: buddyOpen, action: chooseBuddy)
            }
            tastesLink
            if figures.asIsThisWeek + figures.adaptedThisWeek > 0 {
                weekSplit
            }
            if figures.plannedThisWeek > 0 {
                Divider().overlay(Tone.hairline).padding(.horizontal, -16)
                cookedTracker
            }
        }
        .padding(16)
        .card()
        .shadow(color: .black.opacity(0.06), radius: 14, y: 6)
        /* The buttons inside take their own taps first. */
        .contentShape(.rect)
        .onTapGesture(perform: edit)
        .accessibilityElement(children: .contain)
    }

    private var identity: some View {
        HStack(spacing: 12) {
            Button(action: chooseBuddy) {
                badge
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: "pencil")
                            .scaledFont(Type.micro, weight: .heavy)
                            .foregroundStyle(Tone.canvas)
                            .frame(width: 22, height: 22)
                            .background(Tone.text, in: Circle())
                            .overlay { Circle().strokeBorder(Tone.surface, lineWidth: 2.5) }
                            .offset(x: 3, y: 3)
                    }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(String(format: String(localized: "%@’s buddy"), profile.firstName)))
            Button(action: edit) {
                HStack(spacing: 6) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(profile.firstName)
                            .scaledFont(Type.title)
                            .foregroundStyle(Tone.text)
                        Text(Format.age(profile.ageMonths))
                            .scaledFont(Type.body)
                            .foregroundStyle(Tone.text2)
                    }
                    Spacer(minLength: 6)
                    Image(systemName: "chevron.right")
                        .scaledFont(Type.caption, weight: .semibold)
                        .foregroundStyle(Tone.text3)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
    }

    /// The way into the child's first-tastes log.
    private var tastesLink: some View {
        Button(action: tastes) {
            HStack(spacing: 8) {
                Image(systemName: "list.bullet.clipboard")
                    .scaledFont(Type.caption, weight: .semibold)
                Text("First tastes")
                    .scaledFont(Type.secondary, weight: .semibold)
                Spacer(minLength: 6)
                Image(systemName: "chevron.right")
                    .scaledFont(Type.caption, weight: .bold)
            }
            .foregroundStyle(Tone.text2)
            .padding(.horizontal, 12)
            .frame(height: 36)
            .background(Tone.text.opacity(0.045), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    /// Their buddy, or their initial on the colour of their place.
    @ViewBuilder private var badge: some View {
        if let buddy = profile.buddy {
            BuddyBadge(buddy: buddy, size: 52)
                .shadow(color: buddy.tint.opacity(0.35), radius: 8, y: 4)
        } else {
            Text(String(profile.firstName.prefix(1)).uppercased())
                .scaledFont(Type.title, design: .rounded)
                .foregroundStyle(Tone.onFill)
                .frame(width: 52, height: 52)
                .background(avatar.gradient, in: Circle())
                .shadow(color: avatar.opacity(0.35), radius: 8, y: 4)
        }
    }

    /// What this child avoids, with the glyphs the onboarding uses.
    private var allergenChips: some View {
        WrappingRow(spacing: 6, lineSpacing: 6) {
            ForEach(allergens, id: \.id) { a in
                HStack(spacing: 5) {
                    AllergenGlyph(identifier: a.id, size: 14)
                    Text(a.name)
                        .scaledFont(Type.caption, weight: .semibold)
                        .lineLimit(1)
                }
                .foregroundStyle(Tone.no)
                .padding(.horizontal, 10)
                .frame(height: 28)
                .background(Tone.no.opacity(0.09), in: Capsule())
            }
        }
    }

    /// This week in two colours: served as is, and adapted.
    private var weekSplit: some View {
        let asIs = figures.asIsThisWeek
        let adapted = figures.adaptedThisWeek
        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Text("This week")
                    .scaledFont(Type.caption, weight: .semibold)
                    .foregroundStyle(Tone.text)
                Text(String(format: String(localized: "%lld recipes"), asIs + adapted))
                    .scaledFont(Type.caption)
                    .foregroundStyle(Tone.text3)
            }
            GeometryReader { geo in
                let gap: CGFloat = asIs > 0 && adapted > 0 ? 3 : 0
                let unit = (geo.size.width - gap) / CGFloat(asIs + adapted)
                HStack(spacing: gap) {
                    Capsule().fill(Tone.yes).frame(width: unit * CGFloat(asIs))
                    Capsule().fill(Tone.swap).frame(width: unit * CGFloat(adapted))
                }
            }
            .frame(height: 10)
            HStack(spacing: 14) {
                legend(asIs, "as is", Tone.yes)
                legend(adapted, "adapted", Tone.swapInk)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func legend(_ n: Int, _ label: LocalizedStringKey, _ tone: Color) -> some View {
        (Text(verbatim: "\(n) ").fontWeight(.bold).foregroundStyle(tone)
            + Text(label).foregroundStyle(Tone.text2))
            .scaledFont(Type.caption)
    }

    /// Seven days, a dot per dish, filled once it is cooked; today stands out.
    private var cookedTracker: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Cooked this week")
                    .scaledFont(Type.body, weight: .semibold)
                    .foregroundStyle(Tone.text)
                Spacer(minLength: 6)
                /* The count opens everything cooked, week by week. */
                Button(action: history) {
                    HStack(spacing: 4) {
                        Text(String(format: String(localized: "%lld of %lld"),
                                    figures.cookedThisWeek, figures.plannedThisWeek))
                            .scaledFont(Type.body, weight: .bold, design: .rounded)
                        Image(systemName: "chevron.right")
                            .scaledFont(Type.caption, weight: .bold)
                    }
                    .foregroundStyle(Tone.brand)
                    .tapArea(18, .vertical)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Everything cooked"))
            }
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { d in
                    dayColumn(d).frame(maxWidth: .infinity)
                }
            }
            .accessibilityHidden(true)
        }
    }

    private func dayColumn(_ d: Int) -> some View {
        let today = d == WeekDay.today
        let dishes = d < figures.cookedByDay.count ? figures.cookedByDay[d] : []
        return VStack(spacing: 4) {
            Text(Self.initials[d])
                .scaledFont(Type.label, weight: today ? .bold : .regular)
                .foregroundStyle(today ? Tone.text : Tone.text3)
            ForEach(Array(dishes.enumerated()), id: \.offset) { _, cooked in
                Circle()
                    .fill(cooked ? Tone.brand : Color.clear)
                    .overlay {
                        if !cooked { Circle().strokeBorder(Tone.text.opacity(0.2), lineWidth: 1.5) }
                    }
                    .frame(width: 11, height: 11)
            }
        }
        .padding(.horizontal, 7)
        .padding(.top, 2)
        .padding(.bottom, 5)
        .background(today ? Tone.today : Color.clear, in: Capsule())
    }
}

/// A big number over a small label, the app's tally style.
private struct Figure: View {
    let value: Int
    let label: String
    let tone: Color

    var body: some View {
        VStack(spacing: 2) {
            Text("\(value)").scaledFont(Type.heading, weight: .bold).foregroundStyle(tone).monospacedDigit()
            Text(label).scaledFont(Type.micro, weight: .semibold).foregroundStyle(Tone.text2).kerning(0.4)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(Tone.canvas.opacity(0.6), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

private struct Chip: View {
    let text: String
    let tone: Color
    let tint: Color

    var body: some View {
        Text(text)
            .scaledFont(Type.micro, weight: .bold)
            .foregroundStyle(tone)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(tint, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
    }
}
