// SettingsSheet.swift The settings, opened from the Family tab's gear:
// Premium first, then the account, the reminder, the theme, the recipes and
// help. About is pushed inside the sheet.

import SwiftUI
import StoreKit
import UIKit

struct SettingsSheet: View {
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Environment(\.navigate) private var navigate

    @State private var showPaywall = false
    @State private var showManage = false
    @State private var confirmDelete = false
    @State private var buddyFor: ChildProfile?
    @State private var showIcons = false
    @State private var reminderOn = WeeklyReminder.enabled
    /// The system refused the reminder: say where it is turned back on.
    @State private var notificationsOff = false
    @State private var syncing = false
    @State private var height: CGFloat = 0

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Settings").scaledFont(Type.display).foregroundStyle(Tone.text)
                    premium.padding(.top, 16)
                    accountSection
                    reminderSection
                    appearanceSection
                    recipesSection
                    helpSection
                    #if NUMMLY_SIDELOAD
                    testBuildSection
                    #endif
                    VersionFooter().padding(.top, 30)
                }
                .padding(.horizontal, Layout.gutter)
                .padding(.top, 26)
                .padding(.bottom, 24)
                .background {
                    GeometryReader { geo in
                        Color.clear.onAppear { height = geo.size.height }
                            .onChange(of: geo.size.height) { _, h in height = h }
                    }
                }
            }
            .background(Tone.canvas.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
        }
        .sheet(isPresented: $showPaywall) { PaywallScreen() }
        .sheet(item: $buddyFor) { p in
            BuddyPicker(profile: p) { buddy in
                var kept = p
                kept.buddy = buddy
                app.save(kept)
            }
        }
        .sheet(isPresented: $showIcons) { AppIconPicker() }
        .manageSubscriptionsSheet(isPresented: $showManage)
        .task { await app.subscription.load() }
        /* Sized to its content, like About. */
        .presentationDetents(height > 0
            ? [.height(min(max(height, 320), UIScreen.main.bounds.height * 0.92)), .large]
            : [.medium, .large])
        .presentationDragIndicator(.visible)
    }

    // MARK: - Premium

    @ViewBuilder private var premium: some View {
        if app.subscribed {
            PremiumHub(lastWeek: openLastWeek, topRated: openTopRated,
                       buddies: { buddyFor = app.buddyChild }, manage: { showManage = true })
        } else {
            PremiumCard { showPaywall = true }
        }
    }

    /// The Recipes tab, on last week.
    private func openLastWeek() {
        app.selectedWeek = -1
        app.tab = 0
        dismiss()
    }

    /// Top rated, pushed on the Family tab once the sheet is down.
    private func openTopRated() {
        dismiss()
        navigate(.topRated)
    }

    // MARK: - Sections

    /// Sign in with Apple, for ratings only: the account never holds a
    /// child's profile.
    private var accountSection: some View {
        group("Account") {
            if app.signedIn {
                IconRow(symbol: "person.fill", tint: Tone.yesFill, title: "Signed in with Apple",
                        detail: String(localized: "Your ratings count. No name, no email.")) {
                    Button { Task { await app.signOut() } } label: {
                        Text("Sign out")
                            .scaledFont(Type.secondary, weight: .semibold)
                            .foregroundStyle(Tone.brand)
                            .tapArea(18, .vertical)
                    }
                    .buttonStyle(.plain)
                }
                RowDivider()
                Button { confirmDelete = true } label: {
                    Text("Delete account")
                        .scaledFont(Type.body)
                        .foregroundStyle(Tone.no)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.leading, RowMetrics.textInset)
                        .padding(.vertical, 15)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    IconRow(symbol: "person.fill", tint: Tone.greyFill, title: "Count your ratings",
                            detail: String(localized: "One person, one vote. No name, no email."), inset: false) {
                        EmptyView()
                    }
                    AppleSignInButton()
                }
                .padding(15)
            }
        } note: {
            if let m = app.accountMessage {
                Text(m).scaledFont(Type.note).foregroundStyle(Tone.no)
            }
        }
        .confirmationDialog("Delete your account?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete account", role: .destructive) { Task { await app.deleteAccount() } }
            if app.subscription.activeOnDevice {
                Button("Manage subscription") { showManage = true }
            }
        } message: {
            /* Apple bills the subscription, not the account: deleting one leaves the other. */
            if app.subscription.activeOnDevice {
                Text("Your ratings leave the shared ranking. Profiles and saved recipes stay on this phone.")
                    + Text(verbatim: " ")
                    + Text("Deleting the account does not cancel the subscription: Apple bills it until you cancel it.")
            } else {
                Text("Your ratings leave the shared ranking. Profiles and saved recipes stay on this phone.")
            }
        }
    }

    /// One local notification, Monday at eight. Off until asked.
    private var reminderSection: some View {
        group("Notifications") {
            IconRow(symbol: "bell.fill", tint: Tone.brandFill, title: "Monday reminder",
                    detail: String(format: String(localized: "%@ — the new week is ready"), WeeklyReminder.timeLabel)) {
                Toggle("Monday reminder", isOn: Binding(
                    get: { reminderOn },
                    set: { on in
                        Task {
                            if on {
                                reminderOn = await WeeklyReminder.enable()
                                notificationsOff = !reminderOn
                            } else {
                                WeeklyReminder.disable()
                                reminderOn = false
                            }
                        }
                    }))
                .labelsHidden()
                .tint(Tone.brand)
            }
        } note: {
            if notificationsOff {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Notifications are off for Nummly in the iPhone’s Settings.")
                        .scaledFont(Type.note)
                        .foregroundStyle(Tone.text2)
                    Button {
                        if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
                    } label: {
                        Text("Open Settings")
                            .scaledFont(Type.note, weight: .semibold)
                            .foregroundStyle(Tone.brand)
                            .tapArea(18, .vertical)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var appearanceSection: some View {
        group("Appearance") {
            IconRow(symbol: "circle.lefthalf.filled", tint: Tone.swapFill, title: "Theme") {
                ThemeSegments(theme: Binding(get: { app.theme }, set: { app.theme = $0 }))
            }
            RowDivider()
            Button { showIcons = true } label: {
                IconRow(symbol: "apps.iphone", tint: Tone.brandFill, title: "App icon") { Chevron() }
            }
            .buttonStyle(.plain)
        }
    }

    /// When the recipes last came down, and the way to fetch them now.
    private var recipesSection: some View {
        group("Recipes") {
            IconRow(symbol: "arrow.clockwise", tint: Tone.yesFill,
                    title: app.isOffline ? "Offline" : "Up to date",
                    detail: String(format: String(localized: "Last check: %@"), app.lastSyncLabel)) {
                if syncing {
                    ProgressView()
                } else {
                    Button {
                        Task {
                            syncing = true
                            await app.sync()
                            syncing = false
                        }
                    } label: {
                        Text("Refresh")
                            .scaledFont(Type.secondary, weight: .semibold)
                            .foregroundStyle(Tone.brand)
                            .tapArea(18, .vertical)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var helpSection: some View {
        group("Help") {
            /* Pushed inside the sheet rather than stacked as a second one. */
            NavigationLink { AboutScreen(pushed: true) } label: {
                IconRow(symbol: "info", tint: Tone.greyFill, title: "About") { Chevron() }
            }
            .buttonStyle(.plain)
            /* The address the server's legal pages show, kept from the last sync. */
            if let address = app.contactAddress, let mail = URL(string: "mailto:" + address) {
                RowDivider()
                Link(destination: mail) {
                    IconRow(symbol: "envelope.fill", tint: Tone.brandFill, title: "Write to us", detail: address) { Chevron() }
                }
                .buttonStyle(.plain)
            }
        }
    }

    #if NUMMLY_SIDELOAD
    /// Test builds only: the subscription opened on this phone, which a
    /// sideloaded build cannot buy.
    private var testBuildSection: some View {
        group("Test build") {
            IconRow(symbol: "hammer.fill", tint: Tone.inkFill, title: "Premium",
                    detail: "Sideloaded builds only") {
                Toggle("Premium", isOn: Binding(get: { app.testPass }, set: { app.setTestPass($0) }))
                    .labelsHidden()
                    .tint(Tone.brand)
            }
        }
    }
    #endif

    private func group<Rows: View>(_ title: LocalizedStringKey, @ViewBuilder _ rows: () -> Rows) -> some View {
        group(title, rows) { EmptyView() }
    }

    /// An eyebrow over one card of rows, and a line under it.
    private func group<Rows: View, Note: View>(_ title: LocalizedStringKey,
                                               @ViewBuilder _ rows: () -> Rows,
                                               @ViewBuilder note: () -> Note) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).eyebrow().padding(.top, 26).padding(.bottom, 9)
            VStack(spacing: 0) { rows() }.card()
            note().padding(.horizontal, 5).padding(.top, 9)
        }
    }
}

// MARK: - Premium cards

/// Before the subscription: Miette, what it adds, and the way to it.
private struct PremiumCard: View {
    @Environment(AppState.self) private var app
    let open: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Premium").eyebrow(Tone.brand)
            Text("A new week\nevery Monday")
                .scaledFont(Type.title)
                .foregroundStyle(Tone.upsellText)
                .padding(.top, 6)
            VStack(alignment: .leading, spacing: 8) {
                perk("calendar", String(localized: "Last week stays open"))
                perk("star.fill", String(format: String(localized: "The fifteen best for %@"),
                                         String(localized: AgeStage.of(app.activeProfile.ageMonths).title)))
                perk("face.smiling.inverse", String(localized: "A buddy for each child"))
            }
            .padding(.top, 12)
            /* The App Store's price, with the trial only when this account can have it. */
            if let priceLine = app.subscription.priceLine {
                Text(priceLine)
                    .scaledFont(Type.caption)
                    .foregroundStyle(Tone.upsellText2)
                    .padding(.top, 12)
            }
            Button(action: open) {
                Text("See plans")
                    .scaledFont(Type.body, weight: .semibold)
                    .frame(maxWidth: .infinity)
                    .frame(height: Layout.tapTarget)
            }
            .buttonStyle(PrimaryButton())
            .padding(.top, 14)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(alignment: .topTrailing) {
            Miette(pose: .star, size: 84).padding(.top, 6).padding(.trailing, 4)
        }
        .background(Tone.upsellField, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func perk(_ symbol: String, _ title: String) -> some View {
        HStack(spacing: 9) {
            Image(systemName: symbol)
                .scaledFont(Type.secondary, weight: .semibold)
                .foregroundStyle(Tone.brand)
                .frame(width: 18)
            Text(title)
                .scaledFont(Type.secondary, weight: .semibold)
                .foregroundStyle(Tone.upsellText)
        }
    }
}

/// With the subscription: what it opened, each a way in.
private struct PremiumHub: View {
    @Environment(AppState.self) private var app
    let lastWeek: () -> Void
    let topRated: () -> Void
    let buddies: () -> Void
    let manage: () -> Void

    var body: some View {
        let child = app.activeProfile
        VStack(alignment: .leading, spacing: 0) {
            Label("Premium", systemImage: "checkmark")
                .scaledFont(Type.label)
                .textCase(.uppercase)
                .kerning(1.2)
                .foregroundStyle(Tone.onFill)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Tone.brandGradient, in: Capsule())
            Text("Everything’s\nunlocked")
                .scaledFont(Type.title)
                .foregroundStyle(Tone.upsellText)
                .padding(.top, 9)
            if let line = app.subscription.renewalLine {
                Text(line)
                    .scaledFont(Type.caption)
                    .foregroundStyle(Tone.upsellText2)
                    .padding(.top, 3)
            }
            VStack(spacing: 0) {
                row("calendar", "Last week", String(localized: "Its fourteen recipes, still open"), action: lastWeek)
                row("star.fill", "Top rated",
                    String(format: String(localized: "The fifteen best for %@"),
                           String(localized: AgeStage.of(child.ageMonths).title)), action: topRated)
                if let kid = app.buddyChild {
                    row("face.smiling.inverse", "Buddies", buddyLine(kid), action: buddies) {
                        HStack(spacing: -8) {
                            ForEach([Buddy.strawberry, .pea, .lemon], id: \.self) { b in BuddyBadge(buddy: b, size: 26) }
                        }
                    }
                }
                if app.subscription.activeOnDevice {
                    row("creditcard.fill", "Manage subscription",
                        String(localized: "Change plan or cancel in your Apple account"), action: manage)
                }
            }
            .padding(.top, 10)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 4)
        .background(alignment: .topTrailing) {
            Miette(pose: .delighted, size: 78).padding(.top, 4).padding(.trailing, 2)
        }
        .background(Tone.upsellField, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func buddyLine(_ child: ChildProfile) -> String {
        guard let buddy = child.buddy else {
            return String(format: String(localized: "Pick one for %@"), child.firstName)
        }
        return String(format: String(localized: "%@ for %@"), buddy.name, child.firstName)
    }

    private func row(_ symbol: String, _ title: LocalizedStringKey, _ detail: String,
                     action: @escaping () -> Void) -> some View {
        row(symbol, title, detail, action: action) { Chevron() }
    }

    private func row<End: View>(_ symbol: String, _ title: LocalizedStringKey, _ detail: String,
                                action: @escaping () -> Void, @ViewBuilder end: () -> End) -> some View {
        Button(action: action) {
            HStack(spacing: 11) {
                Image(systemName: symbol)
                    .scaledFont(Type.secondary, weight: .semibold)
                    .foregroundStyle(Tone.brand)
                    .frame(width: 30, height: 30)
                    .background(Tone.surface.opacity(0.7), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .scaledFont(Type.body, weight: .semibold)
                        .foregroundStyle(Tone.upsellText)
                    Text(detail)
                        .scaledFont(Type.caption)
                        .foregroundStyle(Tone.upsellText2)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                Spacer(minLength: 6)
                end()
            }
            .padding(.vertical, 11)
            .overlay(alignment: .top) { Rectangle().fill(Tone.upsellText.opacity(0.08)).frame(height: 1) }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Rows

/// Where a row's text starts: the padding, the tile, then the gap.
private enum RowMetrics {
    static let textInset: CGFloat = 15 + 30 + 12
}

/// A settings row: a coloured tile with its symbol, the title, an optional
/// line under it, and what sits at the end.
struct IconRow<End: View>: View {
    let symbol: String
    let tint: Color
    let title: LocalizedStringKey
    var detail: String?
    /// False when the row sits in a card that already pads it.
    var inset = true
    @ViewBuilder var end: () -> End

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .scaledFont(Type.secondary, weight: .semibold)
                .foregroundStyle(Tone.onFill)
                .frame(width: 30, height: 30)
                .background(tint.gradient, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .scaledFont(Type.body)
                    .foregroundStyle(Tone.text)
                if let detail {
                    Text(detail)
                        .scaledFont(Type.caption)
                        .foregroundStyle(Tone.text2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 10)
            end()
        }
        .padding(.horizontal, inset ? 15 : 0)
        .padding(.vertical, inset ? 12 : 0)
        .frame(minHeight: inset ? 56 : 0)
        .contentShape(.rect)
    }
}

private struct RowDivider: View {
    var body: some View {
        Divider().overlay(Tone.hairline).padding(.leading, RowMetrics.textInset)
    }
}

private struct Chevron: View {
    var body: some View {
        Image(systemName: "chevron.right")
            .scaledFont(Type.caption, weight: .semibold)
            .foregroundStyle(Tone.text3)
    }
}

/// The version and build, as the App Store and TestFlight show them.
struct VersionFooter: View {
    private var line: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "–"
        let build = info?["CFBundleVersion"] as? String ?? "–"
        return "Nummly \(version) (\(build))"
    }

    var body: some View {
        VStack(spacing: 4) {
            Miette(pose: .happy, size: 54)
            Text(verbatim: line)
                .scaledFont(Type.caption)
                .foregroundStyle(Tone.text3)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Theme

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
                .padding(.horizontal, 11)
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

// MARK: - About

/// The notices, in one place: safety, photos, data, licences.
struct AboutScreen: View {
    @Environment(\.dismiss) private var dismiss
    /// True when reached by a push, where the page needs its own way back.
    var pushed = false
    @State private var height: CGFloat = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if pushed {
                    BackButton { dismiss() }
                        .padding(.bottom, 14)
                }
                Text("About").scaledFont(Type.display).foregroundStyle(Tone.text)
                MietteSays(pose: .hello, line: String(localized: "Here’s how I work, and what I don’t do."), size: 60)
                    .padding(.top, 12)

                notice("shield.lefthalf.filled", Tone.brandFill, "Safety",
                       Settings.medicalDisclaimer + "\n\n" + String(localized: "Signs of a severe reaction: call 911."))
                notice("photo.fill", Tone.swapFill, "Photos", String(localized:
                    "Illustrations, sometimes made with AI. The ingredients, the quantities and the verdict come from the recipe, never from a photo."))
                notice("lock.fill", Tone.yesFill, "Your data", String(localized:
                    "Profiles stay on this phone. An age band travels with a rating or Top rated; a scanned barcode, only to find the product."))
                notice("doc.text.fill", Tone.greyFill, "Licences", String(localized:
                    "Product data from Open Food Facts (ODbL)."))

                VStack(spacing: 0) {
                    link("Terms of Use", Settings.terms)
                    Divider().overlay(Tone.hairline).padding(.leading, 15)
                    link("Privacy Policy", Settings.privacy)
                }
                .card()
                .padding(.top, 18)

                VersionFooter().padding(.top, 26)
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

    private func notice(_ symbol: String, _ tint: Color, _ heading: LocalizedStringKey, _ body: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .scaledFont(Type.secondary, weight: .semibold)
                .foregroundStyle(Tone.onFill)
                .frame(width: 30, height: 30)
                .background(tint.gradient, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 4) {
                Text(heading)
                    .scaledFont(Type.body, weight: .bold)
                    .foregroundStyle(Tone.text)
                Text(body)
                    .scaledFont(Type.secondary)
                    .foregroundStyle(Tone.text2)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(15)
        .card()
        .padding(.top, 10)
    }

    private func link(_ title: LocalizedStringKey, _ url: URL) -> some View {
        Link(destination: url) {
            HStack {
                Text(title)
                    .scaledFont(Type.body)
                    .foregroundStyle(Tone.text)
                Spacer(minLength: 10)
                Chevron()
            }
            .padding(15)
            .contentShape(.rect)
        }
    }
}
