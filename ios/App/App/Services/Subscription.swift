// Subscription.swift StoreKit products, purchase and restore, and the
// session that counts ratings. The server verifies every purchase; the device
// only drives the display.

import Foundation
import StoreKit
import Observation

/// StoreKit and SwiftUI both define a type named Transaction.
typealias PurchaseTransaction = StoreKit.Transaction

@MainActor
@Observable
final class Subscription {

    private(set) var products: [Product] = []

    /// The price as the App Store gives it, in the user's currency and store.
    var displayPrice: String? { products.first?.displayPrice }

    /// "7 days free, then $4.99/month", for the card under the week; the
    /// trial only when this Apple account can still have it. Nil until
    /// StoreKit answers.
    var priceLine: String? {
        guard let price = displayPrice else { return nil }
        let period = displayPeriod ?? String(localized: "month")
        guard let days = trialDays else { return "\(price)/\(period)" }
        return String(format: String(localized: "%1$@/%2$@ after %3$lld days free"), price, period, days)
    }

    /// The renewal period of the cheapest plan, in words.
    var displayPeriod: String? {
        products.first?.subscription.flatMap { Self.word(for: $0.subscriptionPeriod.unit) }
    }

    /// A renewal period in words, as StoreKit gives it.
    static func word(for unit: Product.SubscriptionPeriod.Unit) -> String? {
        switch unit {
        case .day: return String(localized: "day")
        case .week: return String(localized: "week")
        case .month: return String(localized: "month")
        case .year: return String(localized: "year")
        @unknown default: return nil
        }
    }

    /// The free days this Apple account can still have, on the cheapest plan.
    /// Nil hides every mention of a trial.
    private(set) var trialDays: Int?
    /// The same, plan by plan: the purchase screen names the trial of the plan picked.
    private(set) var trialDaysByPlan: [String: Int] = [:]
    /// True while the App Store is asked for the plans; false once it answered.
    private(set) var isLoading = false
    /// Set once the App Store has answered at least once, plans or not.
    private(set) var hasAnswered = false
    /// Called after a renewal, a refund or an approved purchase arrives outside a purchase.
    @ObservationIgnored var onUpdate: (@MainActor () async -> Void)?
    private(set) var activeOnDevice = false
    /// The plan this Apple account holds, when its period ends, and whether
    /// it renews then.
    private(set) var activePlan: Product?
    private(set) var periodEnd: Date?
    private(set) var willRenew = true
    var message: String?

    /// The session Sign in with Apple opened, kept in the keychain.
    private(set) var serverToken: String?

    @ObservationIgnored private var listener: Task<Void, Never>?
    @ObservationIgnored private let tokenKey = "nummly.token"

    /// Identifiers declared in App Store Connect.
    static let productIDs = ["ca.nummly.sub.monthly", "ca.nummly.sub.yearly"]

    init() {
        serverToken = Keychain.read(tokenKey)
        listener = Task { [weak self] in
            // Renewals and refunds arrive here, outside a purchase.
            for await update in PurchaseTransaction.updates {
                await self?.handle(update)
                await self?.onUpdate?()
            }
        }
    }

    // MARK: - Account

    func setToken(_ token: String) {
        serverToken = token
        Keychain.write(token, for: tokenKey)
    }

    func clearToken() {
        serverToken = nil
        Keychain.delete(tokenKey)
    }

    // MARK: - Catalogue

    func load() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false; hasAnswered = true }
        do {
            products = try await Product.products(for: Self.productIDs)
                .sorted { $0.price < $1.price }
            var byPlan: [String: Int] = [:]
            for p in products {
                if let days = await Self.trialDays(of: p) { byPlan[p.id] = days }
            }
            trialDaysByPlan = byPlan
            trialDays = products.first.flatMap { byPlan[$0.id] }
        } catch {
            // StoreKit does not answer a sideloaded build; the screen says so.
            products = []
        }
        await refreshEntitlements()
    }

    /// The free days of one plan for this Apple account, if any.
    func trialDays(for product: Product?) -> Int? {
        product.flatMap { trialDaysByPlan[$0.id] }
    }

    // MARK: - Purchase

    /// Returns the JWS representation signed by Apple, to be passed to the
    /// server for independent verification.
    func purchase(_ product: Product) async -> String? {
        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                let jws = await handle(verification)
                return jws
            case .userCancelled:
                message = nil
                return nil
            case .pending:
                message = String(localized: "Purchase awaiting approval. Access opens as soon as it’s confirmed.")
                return nil
            @unknown default:
                message = String(localized: "Unexpected purchase result.")
                return nil
            }
        } catch {
            message = String(localized: "The purchase didn’t go through. Nothing was charged.")
            return nil
        }
    }

    /// Apple requires an explicit restore button (rule 3.1.1).
    func restore() async {
        do {
            try await AppStore.sync()
            await refreshEntitlements()
            message = activeOnDevice ? String(localized: "Subscription restored.")
                                     : String(localized: "No active subscription on this Apple account.")
        } catch {
            message = String(localized: "Restore failed. Try again in a moment.")
        }
    }

    // MARK: - Verification

    @discardableResult
    private func handle(_ v: VerificationResult<PurchaseTransaction>) async -> String? {
        guard case .verified(let transaction) = v else {
            message = String(localized: "Transaction can’t be verified on this device.")
            return nil
        }
        await transaction.finish()
        await refreshEntitlements()
        return v.jwsRepresentation
    }

    func refreshEntitlements() async {
        var isOn = false
        var end: Date?
        var plan: String?
        for await entitlement in PurchaseTransaction.currentEntitlements {
            guard case .verified(let t) = entitlement else { continue }
            guard Self.productIDs.contains(t.productID) else { continue }
            guard t.revocationDate == nil else { continue }
            if (t.expirationDate ?? .distantFuture) > Date() {
                isOn = true
                end = t.expirationDate
                plan = t.productID
            }
        }
        // Local state drives the display; the server decides what content
        // is delivered.
        activeOnDevice = isOn
        periodEnd = end
        activePlan = products.first { $0.id == plan }
        willRenew = await Self.renews(activePlan)
    }

    /// "Monthly · renews 6 Jan", for the plan this Apple account holds.
    var renewalLine: String? {
        guard activeOnDevice, let end = periodEnd else { return nil }
        let date = end.formatted(.dateTime.day().month(.abbreviated))
        let name = activePlan?.subscription.flatMap { Self.planName(for: $0.subscriptionPeriod.unit) }
        if let name {
            return String(format: willRenew ? String(localized: "%@ · renews %@") : String(localized: "%@ · ends %@"),
                          name, date)
        }
        return String(format: willRenew ? String(localized: "Renews %@") : String(localized: "Ends %@"), date)
    }

    private static func planName(for unit: Product.SubscriptionPeriod.Unit) -> String? {
        switch unit {
        case .week: return String(localized: "Weekly")
        case .month: return String(localized: "Monthly")
        case .year: return String(localized: "Yearly")
        case .day: return nil
        @unknown default: return nil
        }
    }

    /// Apple's renewal state; a plan that cannot be read is taken as renewing.
    private static func renews(_ product: Product?) async -> Bool {
        guard let info = product?.subscription, let statuses = try? await info.status else { return true }
        for status in statuses {
            if case .verified(let renewal) = status.renewalInfo { return renewal.willAutoRenew }
        }
        return true
    }

    /// The plans share one group, so one plan answers for the trial.
    private static func trialDays(of product: Product?) async -> Int? {
        guard let info = product?.subscription, let offer = info.introductoryOffer,
              offer.paymentMode == .freeTrial, await info.isEligibleForIntroOffer else { return nil }
        let n = offer.period.value
        switch offer.period.unit {
        case .day: return n
        case .week: return n * 7
        case .month: return n * 30
        case .year: return n * 365
        @unknown default: return nil
        }
    }

    /// The signed current transaction: the key for paid recipes when there is
    /// no account.
    func currentTransaction() async -> String? {
        for await entitlement in PurchaseTransaction.currentEntitlements {
            guard case .verified(let t) = entitlement, Self.productIDs.contains(t.productID) else { continue }
            return entitlement.jwsRepresentation
        }
        return nil
    }
}
