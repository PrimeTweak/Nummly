// ProfilesAndSettings.swift The Family tab, the child editor, settings, the
// paywall and About. Children's profiles never leave the device.

import SwiftUI
import StoreKit
import UIKit

// MARK: - Profiles

struct ProfileEditor: View {
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State var profile: ChildProfile
    /// False for a child not saved yet: there is nothing to remove.
    var canRemove = false
    @State private var confirmRemove = false
    @State private var showPaywall = false

    /// The character as saved: it stays the child's even once the
    /// subscription has ended.
    private var saved: Buddy? {
        app.profiles.first { $0.id == profile.id }?.buddy
    }

    private func isOpen(_ buddy: Buddy) -> Bool {
        app.subscribed || buddy == saved
    }

    /// A character tried on without the subscription: shown, not kept.
    private var tryingLocked: Bool {
        guard let buddy = profile.buddy else { return false }
        return !isOpen(buddy)
    }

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

                    characters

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
            .sheet(isPresented: $showPaywall) { PaywallScreen() }
            .navigationTitle(profile.name.isEmpty ? "New child" : profile.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        /* Saving a character the subscription holds opens
                         * the subscription instead. */
                        guard !tryingLocked else {
                            showPaywall = true
                            return
                        }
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

    /// The chosen look, large. A character hops when tapped.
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
            if tryingLocked {
                Button { showPaywall = true } label: {
                    Label("See what the subscription adds", systemImage: "lock.fill")
                        .scaledFont(Type.caption, weight: .semibold)
                        .foregroundStyle(Tone.brand)
                        .padding(.horizontal, 14)
                        .frame(height: 36)
                        .background(Tone.brand.opacity(0.1), in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            } else if profile.buddy != nil {
                Text("Tap it to say hi")
                    .scaledFont(Type.caption)
                    .foregroundStyle(Tone.text3)
            }
        }
        .frame(maxWidth: .infinity)
        .animation(.soft(0.22), value: profile.buddyID)
    }

    /// The initial and the characters open to this child, then the ones the
    /// subscription adds: those can be tried on, not kept.
    private var characters: some View {
        let closed = Buddy.allCases.filter { !isOpen($0) }
        return VStack(alignment: .leading, spacing: 12) {
            FieldLabel("Character")
            grid(Buddy.allCases.filter(isOpen), initial: true, locked: false)
            if !closed.isEmpty {
                HStack {
                    Text("With the subscription")
                        .scaledFont(Type.caption, weight: .semibold)
                        .foregroundStyle(Tone.text2)
                    Spacer(minLength: 8)
                    Button { showPaywall = true } label: {
                        Text("Subscribe")
                            .scaledFont(Type.caption, weight: .semibold)
                            .foregroundStyle(Tone.brand)
                            .padding(.horizontal, 12)
                            .frame(height: 30)
                            .background(Tone.brand.opacity(0.1), in: Capsule())
                            .contentShape(Capsule())
                            .tapArea(30, .vertical)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 10)
                grid(closed, initial: false, locked: true)
            }
        }
        .sensoryFeedback(.selection, trigger: profile.buddyID)
    }

    private func grid(_ buddies: [Buddy], initial: Bool, locked: Bool) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 4), spacing: 14) {
            if initial {
                tile(nil, locked: false)
            }
            ForEach(buddies) { buddy in
                tile(buddy, locked: locked)
            }
        }
    }

    /// One look to pick. The ring marks the one chosen; a padlock, one the
    /// subscription holds.
    private func tile(_ buddy: Buddy?, locked: Bool) -> some View {
        let isOn = profile.buddy == buddy
        let name = buddy?.name ?? String(localized: "Initial")
        return Button { profile.buddy = buddy } label: {
            Group {
                if let buddy {
                    BuddyBadge(buddy: buddy, size: 64)
                } else {
                    InitialBadge(name: profile.firstName, size: 64)
                }
            }
            .overlay {
                Circle()
                    .strokeBorder(isOn ? Tone.text : Color.clear, lineWidth: 3)
                    .padding(-6)
            }
            .overlay(alignment: .bottomTrailing) {
                if locked {
                    Image(systemName: "lock.fill")
                        .scaledFont(Type.label, weight: .bold)
                        .foregroundStyle(Tone.onFill)
                        .frame(width: 22, height: 22)
                        .background(Tone.brandFill, in: Circle())
                        .overlay { Circle().strokeBorder(Tone.canvas, lineWidth: 2.5) }
                        .offset(x: 3, y: 3)
                }
            }
            .scaleEffect(isOn ? 1.06 : 1)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .animation(.soft(0.2), value: isOn)
        .accessibilityLabel(locked ? String(format: String(localized: "%@, with the subscription"), name) : name)
        .accessibilityAddTraits(isOn ? [.isSelected] : [])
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
    @State private var showPaywall = false
    @State private var showManage = false
    @State private var confirmDelete = false
    @State private var showSettings = false
    @State private var showDemo = false
    @State private var editing: ChildProfile?
    @State private var settingsHeight: CGFloat = 0
    @State private var reminderOn = WeeklyReminder.enabled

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
        .sheet(isPresented: $showSettings) { settingsSheet }
    }

    /// Appearance, subscription, account, content, the demo, about — one
    /// sheet, sized to its content like About. The paywall and Apple's
    /// subscription sheet open from it: a sheet presents only from the top.
    private var settingsSheet: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    /* Same title, same distance from the handle, as About. */
                    Text("Settings").scaledFont(Type.display).foregroundStyle(Tone.text)
                    appearanceSection
                    subscriptionSection
                    accountSection
                    contentSection
                    #if NUMMLY_SIDELOAD
                    testBuildSection
                    #endif
                    demoSection
                    footnotes
                }
                .padding(.horizontal, Layout.gutter)
                .padding(.top, 26)
                .padding(.bottom, 24)
                .background {
                    GeometryReader { geo in
                        Color.clear.onAppear { settingsHeight = geo.size.height }
                            .onChange(of: geo.size.height) { _, h in settingsHeight = h }
                    }
                }
            }
            .background(Tone.canvas.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
        }
        .sheet(isPresented: $showPaywall) { PaywallScreen() }
        .manageSubscriptionsSheet(isPresented: $showManage)
        /* Sized to its content, like About. */
        .presentationDetents(settingsHeight > 0
            ? [.height(min(max(settingsHeight, 320), UIScreen.main.bounds.height * 0.92)), .large]
            : [.medium, .large])
        .presentationDragIndicator(.visible)
    }

    /// Replay the demo and the week — for a partner, or after skipping it.
    private var demoSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("The demo").eyebrow().padding(.top, 26).padding(.bottom, 9)
            Button { showDemo = true } label: {
                SettingRow(title: "Replay the demo", value: "")
            }
            .buttonStyle(.plain)
            .card()
        }
        .fullScreenCover(isPresented: $showDemo) { ReplayDemo(done: { showDemo = false }) }
    }

    private var appearanceSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Appearance").eyebrow().padding(.top, 26).padding(.bottom, 9)
            HStack {
                Text("Theme")
                    .scaledFont(Type.secondary)
                    .foregroundStyle(Tone.text)
                Spacer(minLength: 10)
                ThemeSegments(theme: Binding(get: { app.theme },
                                             set: { app.theme = $0 }))
            }
            .padding(.horizontal, 15)
            .padding(.vertical, 14)
            .card()

            Text("Auto follows your iPhone, including the switch at sunset.")
                .scaledFont(Type.note)
                .foregroundStyle(Tone.text3)
                .padding(.horizontal, 5)
                .padding(.top, 9)
        }
    }

    private var childrenSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Your children").eyebrow().padding(.top, 26).padding(.bottom, 9)
            ForEach(Array(app.profiles.enumerated()), id: \.element.id) { i, p in
                /* A tap opens this child's editor. */
                Button { editing = p } label: {
                    ChildCard(profile: p, index: i, figures: app.figures(for: p),
                              allergens: p.allergens.map { (id: $0, name: app.allergenName($0)) })
                }
                .buttonStyle(.plain)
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

    /// A purchase this Apple account holds opens Apple's own management
    /// sheet; anything else opens the paywall.
    private var subscriptionSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Subscription").eyebrow().padding(.top, 26).padding(.bottom, 9)
            Button {
                if app.subscription.activeOnDevice { showManage = true } else { showPaywall = true }
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(app.subscribed ? "Active" : "Weeks ahead")
                            .scaledFont(Type.body)
                            .foregroundStyle(Tone.text)
                        Text("Fourteen new recipes every Monday")
                            .scaledFont(Type.caption)
                            .foregroundStyle(Tone.text2)
                    }
                    Spacer(minLength: 10)
                    Text(app.subscribed ? "Manage" : "Subscribe")
                        .scaledFont(Type.secondary, weight: .semibold)
                        .foregroundStyle(Tone.brand)
                }
                .padding(15)
            }
            .buttonStyle(.plain)
            .card()
        }
    }

    /// Sign in with Apple, for ratings only: the account never holds a
    /// child's profile.
    private var accountSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Account").eyebrow().padding(.top, 26).padding(.bottom, 9)
            VStack(alignment: .leading, spacing: 0) {
                if app.signedIn {
                    HStack(alignment: .center) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Signed in with Apple")
                                .scaledFont(Type.body)
                                .foregroundStyle(Tone.text)
                            Text("Your ratings count in the shared ranking.")
                                .scaledFont(Type.caption)
                                .foregroundStyle(Tone.text2)
                        }
                        Spacer(minLength: 10)
                        Button { Task { await app.signOut() } } label: {
                            Text("Sign out")
                                .scaledFont(Type.secondary, weight: .semibold)
                                .foregroundStyle(Tone.brand)
                                .tapArea(18, .vertical)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(15)
                    Divider().overlay(Tone.hairline).padding(.leading, 15)
                    Button { confirmDelete = true } label: {
                        Text("Delete account")
                            .scaledFont(Type.body)
                            .foregroundStyle(Tone.no)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(15)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                } else {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Count your ratings")
                            .scaledFont(Type.body)
                            .foregroundStyle(Tone.text)
                        Text("Sign in and your stars join the shared ranking. Nummly asks Apple for no name and no email.")
                            .scaledFont(Type.caption)
                            .foregroundStyle(Tone.text2)
                            .fixedSize(horizontal: false, vertical: true)
                        AppleSignInButton()
                            .padding(.top, 10)
                    }
                    .padding(15)
                }
            }
            .card()

            if let m = app.accountMessage {
                Text(m)
                    .scaledFont(Type.note)
                    .foregroundStyle(Tone.no)
                    .padding(.horizontal, 5)
                    .padding(.top, 9)
            }
        }
        .confirmationDialog("Delete your account?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete account", role: .destructive) { Task { await app.deleteAccount() } }
        } message: {
            Text("Your ratings leave the shared ranking. Profiles and saved recipes stay on this phone.")
        }
    }

    #if NUMMLY_SIDELOAD
    /// Test builds only: the subscription opened on this phone, to try what
    /// it gives without a purchase, which a sideloaded build cannot make.
    private var testBuildSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Test build").eyebrow().padding(.top, 26).padding(.bottom, 9)
            Toggle(isOn: Binding(get: { app.testPass }, set: { app.setTestPass($0) })) {
                HStack(spacing: 10) {
                    Image(systemName: "hammer.fill")
                        .scaledFont(Type.secondary, weight: .semibold)
                        .foregroundStyle(Tone.brand)
                    Text("Premium (test build)")
                        .scaledFont(Type.body)
                        .foregroundStyle(Tone.text)
                }
            }
            .tint(Tone.brand)
            .padding(15)
            .card()

            Text("Opens what the subscription opens — last week, Top rated, the characters — with the recipes shipped in this build. Absent from the App Store version.")
                .scaledFont(Type.note)
                .foregroundStyle(Tone.text3)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 5)
                .padding(.top, 9)
        }
    }
    #endif

    private var contentSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Content").eyebrow().padding(.top, 26).padding(.bottom, 9)
            VStack(spacing: 0) {
                SettingRow(title: "Recipes available", value: "\(app.recipes.count)")
                Divider().overlay(Tone.hairline).padding(.leading, 15)
                Button { Task { await app.sync() } } label: {
                    SettingRow(title: "Refresh", value: app.lastSyncLabel, accent: true)
                }
                .buttonStyle(.plain)
                Divider().overlay(Tone.hairline).padding(.leading, 15)
                /* One local notification, Monday morning. Off until asked. */
                Toggle(isOn: Binding(
                    get: { reminderOn },
                    set: { on in
                        Task {
                            if on {
                                reminderOn = await WeeklyReminder.enable(firstName: app.activeProfile.firstName)
                            } else {
                                WeeklyReminder.disable(); reminderOn = false
                            }
                        }
                    })) {
                    SettingRow(title: "Monday reminder", value: "")
                }
                .tint(Tone.brand)
                .padding(.trailing, 15)
            }
            .card()
        }
    }

    /// One row into About, which holds the notices.
    private var footnotes: some View {
        VStack(alignment: .leading, spacing: 0) {
            /* Pushed inside the settings sheet rather than stacked as a
             * second sheet. */
            NavigationLink { AboutScreen(pushed: true) } label: {
                SettingRow(title: "About & notices", value: "")
            }
            .buttonStyle(.plain)
            .card()
        }
        .padding(.top, 20)
    }
}

// MARK: - Paywall

struct PaywallScreen: View {
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Subscription").eyebrow(Tone.brand)
                    Text(app.subscribed ? "Your subscription is active" : "Weeks ahead")
                        .scaledFont(Type.display)
                        .foregroundStyle(Tone.text)
                    Text(app.subscribed
                         ? "Every week is open. The next one arrives Monday."
                         : "Fourteen new recipes every Monday, adapted to your children.")
                        .scaledFont(Type.body)
                        .foregroundStyle(Tone.text2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                /* Clear of the close button. */
                .padding(.trailing, 44)

                comparison

                if !app.subscribed {
                    if app.subscription.products.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Subscriptions aren’t available here.")
                                .scaledFont(Type.secondary, weight: .semibold)
                                .foregroundStyle(Tone.text)
                            #if NUMMLY_SIDELOAD
                            /* The same switch as Settings › Test build; closing here
                             * lets the onboarding finish on the week. */
                            Text("This test build can open them on this phone, without a purchase.")
                                .scaledFont(Type.caption)
                                .foregroundStyle(Tone.text2)
                                .fixedSize(horizontal: false, vertical: true)
                            Button {
                                app.setTestPass(true)
                                dismiss()
                            } label: {
                                HStack(spacing: 7) {
                                    Image(systemName: "hammer.fill")
                                    Text("Turn on Premium")
                                }
                            }
                            .buttonStyle(PrimaryButton(height: 44))
                            .padding(.top, 6)
                            #else
                            Text("That’s expected on a build installed outside the App Store: in-app purchase requires a profile signed by Apple.")
                                .scaledFont(Type.caption)
                                .foregroundStyle(Tone.text2)
                                .fixedSize(horizontal: false, vertical: true)
                            #endif
                        }
                        .padding(15)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Tone.swap.opacity(0.08),
                                    in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    } else {
                        VStack(spacing: 10) {
                            ForEach(app.subscription.products, id: \.id) { product in
                                ProductButton(product: product) {
                                    if let jws = await app.subscription.purchase(product) {
                                        await app.linkPurchase(jws)
                                    }
                                }
                            }
                        }
                    }
                }

                Button { Task { await app.restorePurchases() } } label: {
                    Text("Restore purchases")
                        .scaledFont(Type.secondary, weight: .semibold)
                        .foregroundStyle(Tone.brand)
                        .tapArea(18, .vertical)
                }
                .buttonStyle(.plain)

                if let m = app.subscription.message {
                    Text(m)
                        .scaledFont(Type.secondary)
                        .foregroundStyle(Tone.swap)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Text("""
                The subscription renews automatically unless cancelled at least 24 hours before the period ends. \
                Payment is charged to your Apple account on confirmation. Manage or cancel it in your Apple account settings.
                """)
                    .scaledFont(Type.caption)
                    .foregroundStyle(Tone.text2)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 8) {
                    Link(destination: Settings.terms) { legalLink("Terms") }
                    Link(destination: Settings.privacy) { legalLink("Privacy") }
                }
                .scaledFont(Type.caption, weight: .semibold)
                .foregroundStyle(Tone.text2)
                .padding(.leading, -6)
            }
            .padding(.horizontal, Layout.gutter)
            .padding(.top, 26)
            .padding(.bottom, 30)
        }
        .background(Tone.canvas.ignoresSafeArea())
        .overlay(alignment: .topTrailing) {
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .scaledFont(Type.secondary, weight: .semibold)
                    .foregroundStyle(Tone.text)
                    .frame(width: 36, height: 36)
                    .tapArea(36)
            }
            .buttonStyle(.plain)
            .glass(Circle())
            .padding(.trailing, Layout.gutter - 4)
            .padding(.top, 18)
            .accessibilityLabel(Text("Close"))
        }
        .task { await app.subscription.load() }
    }

    private func legalLink(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .padding(.horizontal, 6)
            .tapArea(16, .vertical)
    }

    /// Two columns: what is free, what the subscription adds.
    private var comparison: some View {
        HStack(alignment: .top, spacing: 10) {
            ComparisonBlock(title: "Free", figure: "28", figureLabel: "recipes",
                            accent: Tone.yes, lines: [
                "A meal and a snack every day",
                "Swaps for every allergen",
                "Age and texture guidance",
                "The product scanner",
                "Shopping list"
            ])
            ComparisonBlock(title: "With a subscription", figure: "14", figureLabel: "new every Monday",
                            accent: Tone.brand, lines: [
                "Everything free has",
                "Last week stays open",
                "Everything you save stays yours",
                "The fifteen best for your child's age"
            ])
        }
    }
}

struct ComparisonBlock: View {
    let title: LocalizedStringKey
    let figure: String
    let figureLabel: LocalizedStringKey
    let accent: Color
    let lines: [LocalizedStringKey]

    /* The title in ink for contrast; the accent stays on the ticks and the
     * border. */
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).eyebrow(Tone.text)
            Text(figure)
                .scaledFont(Type.title, weight: .bold)
                .foregroundStyle(Tone.text)
                .padding(.top, 2)
            Text(figureLabel)
                .scaledFont(Type.label)
                .foregroundStyle(Tone.text2)
            VStack(alignment: .leading, spacing: 5) {
                ForEach(lines.indices, id: \.self) { i in
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "checkmark")
                            .scaledFont(Type.micro, weight: .bold)
                            .foregroundStyle(accent)
                            .padding(.top, 3)
                        Text(lines[i])
                            .scaledFont(Type.caption)
                            .foregroundStyle(Tone.text)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(.top, 8)
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(accent.opacity(0.25), lineWidth: 1)
        }
    }
}

struct ProductButton: View {
    let product: Product
    let action: () async -> Void
    @State private var isWorking = false

    var body: some View {
        Button {
            Task {
                isWorking = true
                await action()
                isWorking = false
            }
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(product.displayName)
                        .scaledFont(Type.body, weight: .semibold)
                        .foregroundStyle(Tone.text)
                    Text(product.description)
                        .scaledFont(Type.caption)
                        .foregroundStyle(Tone.text2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                if isWorking {
                    ProgressView()
                } else {
                    Text(product.displayPrice)
                        .scaledFont(Type.heading, weight: .bold)
                        .foregroundStyle(Tone.brand)
                }
            }
            .padding(15)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(isWorking)
    }
}

// MARK: - Settings pieces

/// The theme control: three states, drawn to match the app rather than a
/// segmented Picker.
struct ThemeSegments: View {
    @Binding var theme: AppTheme

    var body: some View {
        HStack(spacing: 5) {
            ForEach(AppTheme.allCases, id: \.self) { t in
                Segment(theme: t, selected: theme == t) {
                    withAnimation(.soft(0.22)) { theme = t }
                }
            }
        }
        .padding(4)
        .background(Tone.text.opacity(0.05),
                    in: RoundedRectangle(cornerRadius: 13, style: .continuous))
    }
}

private struct Segment: View {
    let theme: AppTheme
    let selected: Bool
    let tap: () -> Void

    var body: some View {
        Button(action: tap) {
            Text(theme.label)
                .scaledFont(Type.caption, weight: .semibold)
                .foregroundStyle(selected ? Tone.canvas : Tone.text2)
                .padding(.horizontal, 13)
                .padding(.vertical, 7)
                .background {
                    if selected {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Tone.text)
                            .shadow(color: .black.opacity(0.3), radius: 5, y: 2)
                    }
                }
                .tapArea(30, .vertical)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}

// MARK: - Family cards

/// One child: what they avoid, this week's split and what has been cooked.
private struct ChildCard: View {
    let profile: ChildProfile
    let index: Int
    let figures: AppState.ChildFigures
    let allergens: [(id: String, name: String)]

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
    }

    private var identity: some View {
        HStack(spacing: 12) {
            badge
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
    }

    /// Their character, or their initial on the colour of their place.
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
                Text(String(format: String(localized: "%lld of %lld"),
                            figures.cookedThisWeek, figures.plannedThisWeek))
                    .scaledFont(Type.body, weight: .bold, design: .rounded)
                    .foregroundStyle(Tone.brand)
            }
            .accessibilityElement(children: .combine)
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

struct SettingRow: View {
    let title: LocalizedStringKey
    let value: String
    var accent = false

    var body: some View {
        HStack {
            Text(title)
                .scaledFont(Type.body)
                .foregroundStyle(accent ? Tone.brand : Tone.text)
            Spacer(minLength: 10)
            Text(value)
                .scaledFont(Type.secondary)
                .foregroundStyle(Tone.text2)
        }
        .padding(15)
        .contentShape(Rectangle())
    }
}

/// The notices, in one place: safety, photos, data, licences.
struct AboutScreen: View {
    @Environment(\.dismiss) private var dismiss
    /// True when reached by a push, where the page needs its own way back.
    var pushed = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if pushed {
                    BackButton { dismiss() }
                        .padding(.bottom, 14)
                }
                Text("About").scaledFont(Type.display).foregroundStyle(Tone.text)

                section("Safety", Settings.medicalDisclaimer)
                section("Photos", String(localized: """
                    Recipe photos are illustrations and may be improved by AI. \
                    They can differ from what you make.

                    The ingredients, the quantities and the allergen verdict never \
                    come from a photo — they come from the recipe itself.
                    """))
                section("Your data", String(localized:
                    "Your children's profiles stay on this device. Only the age travels, with a rating or to fetch Top rated, and the server keeps no more than an age band."))
                section("Licences", String(localized: """
                    Product data: Open Food Facts (ODbL) and USDA FoodData Central (CC0).
                    """))

                HStack(spacing: 22) {
                    Link("Terms", destination: Settings.terms)
                    Link("Privacy", destination: Settings.privacy)
                }
                .scaledFont(Type.body, weight: .semibold)
                .foregroundStyle(Tone.brand)
                .padding(.top, 20)
            }
            .padding(.horizontal, Layout.gutter)
            .padding(.top, 26)
            .padding(.bottom, 34)
            .background {
                GeometryReader { geo in
                    Color.clear.onAppear { height = geo.size.height }
                        .onChange(of: geo.size.height) { _, h in height = h }
                }
            }
        }
        .background(Tone.canvas.ignoresSafeArea())
        /* The stack's own back button would double the chevron drawn here. */
        .toolbar(.hidden, for: .navigationBar)
        /* Sized to its content, like the other sheets. */
        .presentationDetents(height > 0
            ? [.height(min(max(height, 320), UIScreen.main.bounds.height * 0.92)), .large]
            : [.medium, .large])
        .presentationDragIndicator(.visible)
    }

    @State private var height: CGFloat = 0

    private func section(_ heading: LocalizedStringKey, _ body: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(heading).eyebrow()
            Text(body)
                .scaledFont(Type.caption)
                .foregroundStyle(Tone.text2)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(15)
        .background(Tone.text.opacity(0.04),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .padding(.top, 18)
    }
}
