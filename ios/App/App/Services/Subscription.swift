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
        return String(format: String(localized: "%lld days free, then %@/%@"), days, price, period)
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

    /// The free days this Apple account can still have. Nil hides every
    /// mention of a trial.
    private(set) var trialDays: Int?
    private(set) var activeOnDevice = false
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
        do {
            products = try await Product.products(for: Self.productIDs)
                .sorted { $0.price < $1.price }
            trialDays = await Self.trialDays(of: products.first)
        } catch {
            // StoreKit does not answer a sideloaded build; the screen says so.
            products = []
        }
        await refreshEntitlements()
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
        for await entitlement in PurchaseTransaction.currentEntitlements {
            guard case .verified(let t) = entitlement else { continue }
            guard Self.productIDs.contains(t.productID) else { continue }
            guard t.revocationDate == nil else { continue }
            if (t.expirationDate ?? .distantFuture) > Date() { isOn = true }
        }
        // Local state drives the display; the server decides what content
        // is delivered.
        activeOnDevice = isOn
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
