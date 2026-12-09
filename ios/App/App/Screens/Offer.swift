// Offer.swift What the subscription adds, and the purchase. The onboarding's
// last step and the paywall show the same pitch, so neither repeats the other.

import SwiftUI
import StoreKit

/// Miette, the title, next Monday's dishes and the three things the
/// subscription adds.
struct OfferPitch: View {
    @Environment(AppState.self) private var app
    let profile: ChildProfile

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("A new week, every Monday.")
                .scaledFont(Type.display)
                .foregroundStyle(Tone.text)

            MietteSays(pose: .star, line: String(localized: "Psst… I’ve already started on next Monday’s."))
                .padding(.top, 12)

            teaser
                .padding(.top, 16)

            VStack(alignment: .leading, spacing: 10) {
                perk("calendar", String(localized: "Last week stays open"))
                perk("bookmark.fill", String(localized: "Everything you save stays yours"))
                perk("star.fill", String(format: String(localized: "The fifteen best for %@"),
                                         String(localized: AgeStage.of(profile.ageMonths).title)))
            }
            .padding(.top, 18)
        }
    }

    /// Next week's dishes as large cards that scroll, photos first, and how
    /// many more there are on the last one.
    private var teaser: some View {
        let week = app.nextWeek(for: profile)
        let ordered = week.filter { $0.image != nil } + week.filter { $0.image == nil }
        let shown = Array(ordered.prefix(3))
        return VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .firstTextBaseline) {
                Text("Next Monday").eyebrow()
                Spacer(minLength: 8)
                Text(String(format: String(localized: "%lld new recipes"), week.count))
                    .scaledFont(Type.caption, weight: .bold)
                    .foregroundStyle(Tone.brand)
            }
            ScrollView(.horizontal) {
                HStack(spacing: 10) {
                    ForEach(shown, id: \.id) { r in
                        tile(r) {
                            LinearGradient(colors: [.clear, .black.opacity(0.62)],
                                           startPoint: .center, endPoint: .bottom)
                            Text(r.name)
                                .scaledFont(Type.secondary, weight: .bold)
                                .foregroundStyle(.white)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                                .padding(10)
                        }
                    }
                    if week.count > shown.count, let more = ordered.dropFirst(shown.count).first {
                        tile(more, blurred: true) {
                            VStack(spacing: 2) {
                                Text(verbatim: "+\(week.count - shown.count)")
                                    .scaledFont(Type.title, weight: .heavy)
                                Text("more on Monday")
                                    .scaledFont(Type.caption, weight: .semibold)
                            }
                            .foregroundStyle(.white)
                        }
                    }
                }
                .padding(.horizontal, Layout.gutter)
            }
            .scrollIndicators(.hidden)
            /* The tiles' shadows reach past the row. */
            .scrollClipDisabled()
            .padding(.horizontal, -Layout.gutter)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(String(format: String(localized: "%lld new recipes next Monday"), week.count)))
    }

    /// One of next week's dishes, large, with what sits over its photo. The
    /// photo is a background: filling the tile, it never widens what sits on it.
    private func tile<Over: View>(_ r: Recipe, blurred: Bool = false, @ViewBuilder over: () -> Over) -> some View {
        Color.clear
            .frame(width: 124, height: 150)
            .background {
                if let res = app.liteResult(for: r, profile: profile) {
                    RecipeVisual(recipe: r, result: res, compact: true)
                        .blur(radius: blurred ? 6 : 0)
                        .scaleEffect(blurred ? 1.15 : 1)
                        .brightness(blurred ? -0.15 : 0)
                } else {
                    Tone.text.opacity(0.06)
                }
            }
            .overlay { over() }
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .shadow(color: .black.opacity(0.12), radius: 9, y: 5)
    }

    private func perk(_ symbol: String, _ title: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .scaledFont(Type.secondary, weight: .semibold)
                .foregroundStyle(Tone.brand)
                .frame(width: 32, height: 32)
                .background(Tone.brand.opacity(0.1), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            Text(title)
                .scaledFont(Type.body, weight: .semibold)
                .foregroundStyle(Tone.text)
        }
    }
}

/// The plans, the button that buys, the terms Apple asks for on a screen that
/// sells, and the three links. Pinned at the bottom of the screen.
struct PurchasePanel: View {
    @Environment(AppState.self) private var app
    /// The way on without buying, in the onboarding; the paywall has its
    /// close button instead.
    var notNow: (() -> Void)? = nil
    @State private var choice: String?
    @State private var isWorking = false

    private var products: [Product] { app.subscription.products }

    private var chosen: Product? {
        products.first { $0.id == choice } ?? bestValue ?? products.first
    }

    /// The plan that costs least per month, when it is the only one that does.
    private var bestValue: Product? {
        guard products.count > 1 else { return nil }
        let costs = products.map { ($0, Self.perMonth($0)) }
        guard let best = costs.min(by: { $0.1 < $1.1 }),
              costs.filter({ $0.1 == best.1 }).count == 1 else { return nil }
        return best.0
    }

    private static func perMonth(_ p: Product) -> Decimal {
        guard let period = p.subscription?.subscriptionPeriod else { return p.price }
        let months: Decimal
        switch period.unit {
        case .day: months = Decimal(period.value) / 30
        case .week: months = Decimal(period.value) * 7 / 30
        case .month: months = Decimal(period.value)
        case .year: months = Decimal(period.value) * 12
        @unknown default: months = 1
        }
        return p.price / months
    }

    /// Price, period, who charges and how it renews, for the plan picked. The
    /// trial, when this Apple account can have it, is said here and only here.
    private var terms: String? {
        guard let p = chosen, let unit = p.subscription?.subscriptionPeriod.unit,
              let period = Subscription.word(for: unit) else { return nil }
        let price = "\(p.displayPrice)/\(period)"
        guard let days = app.subscription.trialDays(for: p) else {
            return String(format: String(localized: "%@, charged to your Apple account. Renews automatically unless cancelled at least 24 hours before the period ends."), price)
        }
        return String(format: String(localized: "%1$lld days free, then %2$@, charged to your Apple account. Renews automatically unless cancelled at least 24 hours before the period ends."), days, price)
    }

    var body: some View {
        VStack(spacing: 0) {
            if products.isEmpty {
                /* Asking is not failing: the App Store can take seconds to answer. */
                if app.subscription.isLoading || !app.subscription.hasAnswered {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .frame(height: Layout.tapTarget + 6)
                        .accessibilityLabel(Text("Loading the plans"))
                } else {
                    unavailable
                }
            } else {
                HStack(spacing: 10) {
                    ForEach(products, id: \.id) { p in
                        PlanTile(product: p, selected: p.id == chosen?.id, best: p.id == bestValue?.id) {
                            choice = p.id
                        }
                    }
                }
                /* Room for the badge that sits on the tile's edge. */
                .padding(.top, 9)

                Button { Task { await buy() } } label: {
                    ZStack {
                        if isWorking { ProgressView().tint(Tone.onFill) } else { Text("Subscribe") }
                    }
                    .scaledFont(Type.heading, weight: .semibold)
                    .frame(maxWidth: .infinity)
                    .frame(height: Layout.tapTarget + 6)
                }
                .buttonStyle(PrimaryButton())
                .allowsHitTesting(!isWorking)
                .padding(.top, 14)

                if let terms {
                    Text(terms)
                        .scaledFont(Type.caption)
                        .foregroundStyle(Tone.text2)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 8)
                }
            }

            if let m = app.subscription.message {
                Text(m)
                    .scaledFont(Type.caption, weight: .semibold)
                    .foregroundStyle(Tone.swap)
                    .multilineTextAlignment(.center)
                    .padding(.top, 8)
            }

            if let notNow {
                Button(action: notNow) {
                    Text("Not now — keep the free week")
                        .scaledFont(Type.body, weight: .semibold)
                        .foregroundStyle(Tone.text2)
                        .frame(maxWidth: .infinity)
                        .frame(height: Layout.tapTarget)
                }
                .buttonStyle(.plain)
                .padding(.top, 4)
            }

            HStack(spacing: 4) {
                Button { Task { await app.restorePurchases() } } label: { link("Restore") }
                    .buttonStyle(.plain)
                Link(destination: Settings.terms) { link("Terms") }
                Link(destination: Settings.privacy) { link("Privacy") }
            }
            .scaledFont(Type.caption)
            .foregroundStyle(Tone.text3)
            .padding(.top, notNow == nil ? 10 : 0)
        }
        .padding(.horizontal, Layout.gutter)
        .padding(.top, 12)
        .padding(.bottom, 10)
        .softFooter()
        .task { await app.subscription.load() }
    }

    /// Where the App Store sells nothing: a sideloaded test build opens the
    /// subscription on the phone; elsewhere the App Store did not answer.
    private var unavailable: some View {
        VStack(alignment: .leading, spacing: 6) {
            #if NUMMLY_SIDELOAD
            Text(verbatim: "Subscriptions aren’t available here.")
                .scaledFont(Type.secondary, weight: .semibold)
                .foregroundStyle(Tone.text)
            Text(verbatim: "This test build can open them on this phone, without a purchase.")
                .scaledFont(Type.caption)
                .foregroundStyle(Tone.text2)
                .fixedSize(horizontal: false, vertical: true)
            Button { app.setTestPass(true) } label: {
                HStack(spacing: 7) {
                    Image(systemName: "hammer.fill")
                    Text(verbatim: "Turn on Premium")
                }
            }
            .buttonStyle(PrimaryButton(height: 44))
            .padding(.top, 6)
            #else
            Text("Subscriptions aren’t available right now.")
                .scaledFont(Type.secondary, weight: .semibold)
                .foregroundStyle(Tone.text)
            Text("The App Store didn’t answer. Check your connection, then try again.")
                .scaledFont(Type.caption)
                .foregroundStyle(Tone.text2)
                .fixedSize(horizontal: false, vertical: true)
            Button { Task { await app.subscription.load() } } label: {
                Text("Try again")
                    .scaledFont(Type.secondary, weight: .semibold)
                    .foregroundStyle(Tone.brand)
                    .tapArea(18, .vertical)
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
            #endif
        }
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Tone.swap.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func buy() async {
        guard !isWorking, let p = chosen else { return }
        isWorking = true
        if let jws = await app.subscription.purchase(p) {
            await app.linkPurchase(jws)
        }
        isWorking = false
    }

    private func link(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .padding(.horizontal, 6)
            .tapArea(16, .vertical)
    }
}

/// One plan: its period, its price, and a badge on the one worth most. The
/// amount billed is the largest price on the screen.
private struct PlanTile: View {
    let product: Product
    let selected: Bool
    let best: Bool
    let pick: () -> Void

    var body: some View {
        Button(action: pick) {
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .scaledFont(Type.secondary, weight: .semibold)
                    .foregroundStyle(Tone.text2)
                Text(product.displayPrice)
                    .scaledFont(Type.title)
                    .foregroundStyle(Tone.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if let per {
                    Text(per)
                        .scaledFont(Type.caption)
                        .foregroundStyle(Tone.text2)
                }
            }
            .accessibilityElement(children: .combine)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(13)
            .background(selected ? Tone.brand.opacity(0.07) : Tone.surface,
                        in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(selected ? Tone.brand : Tone.hairline, lineWidth: selected ? 2 : 1)
            }
            .overlay(alignment: .topTrailing) {
                if best {
                    Text("Best value")
                        .scaledFont(Type.micro, weight: .bold)
                        .textCase(.uppercase)
                        .kerning(0.6)
                        .foregroundStyle(Tone.onFill)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Tone.brandFill, in: Capsule())
                        .offset(x: -12, y: -9)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    private var unit: Product.SubscriptionPeriod.Unit? { product.subscription?.subscriptionPeriod.unit }

    private var name: String {
        guard let unit else { return product.displayName }
        switch unit {
        case .year: return String(localized: "Yearly")
        case .month: return String(localized: "Monthly")
        case .week: return String(localized: "Weekly")
        default: return product.displayName
        }
    }

    private var per: String? {
        guard let unit else { return nil }
        switch unit {
        case .year: return String(localized: "per year")
        case .month: return String(localized: "per month")
        case .week: return String(localized: "per week")
        default: return nil
        }
    }
}

// MARK: - Paywall

/// The paywall, from Settings or the card under the week: the onboarding's
/// pitch and purchase in a sheet, which closes once the subscription opens.
struct PaywallScreen: View {
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if app.subscribed {
                    Text("Your subscription is active")
                        .scaledFont(Type.display)
                        .foregroundStyle(Tone.text)
                    Text("Every week is open. The next one arrives Monday.")
                        .scaledFont(Type.body)
                        .foregroundStyle(Tone.text2)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 8)
                } else {
                    OfferPitch(profile: app.activeProfile)
                }
            }
            .padding(.horizontal, Layout.gutter)
            /* Clear of the close button. */
            .padding(.top, 58)
            .padding(.bottom, 16)
        }
        .background(Tone.canvas.ignoresSafeArea())
        .safeAreaInset(edge: .bottom) {
            if !app.subscribed { PurchasePanel() }
        }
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
        .onChange(of: app.subscribed) { _, on in
            if on { dismiss() }
        }
    }
}

/// A feature the subscription holds, where it would be: what it is, and the
/// way to the plans.
struct PremiumNudge: View {
    let title: String
    let line: String
    let open: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                Miette(pose: .star, size: 54)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Premium").eyebrow(Tone.brand)
                    Text(title)
                        .scaledFont(Type.heading, weight: .bold)
                        .foregroundStyle(Tone.upsellText)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(line)
                        .scaledFont(Type.caption)
                        .foregroundStyle(Tone.upsellText2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Button(action: open) {
                Text("See plans")
                    .scaledFont(Type.body, weight: .semibold)
                    .frame(maxWidth: .infinity)
                    .frame(height: Layout.tapTarget)
            }
            .buttonStyle(PrimaryButton())
        }
        .padding(16)
        .background(Tone.upsellField, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .shadow(color: .black.opacity(0.08), radius: 14, y: 6)
    }
}
