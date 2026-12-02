//
//  Entitlement.swift
//  Bouncer
//

import Foundation
import StoreKit

/// What the customer is entitled to. The raw values are persisted.
enum Entitlement: String, Equatable {
    case free
    /// An active Bouncer Unlimited subscription.
    case subscriber
    /// Bought the app while it was paid; unlimited forever.
    case lifetime

    var hasUnlimitedRules: Bool { self != .free }
}

/// What the App Store says the customer owns.
struct StoreRecord: Equatable {
    /// Whether the original download predates the free version; `nil` when
    /// the App Store's record of it couldn't be read.
    var paidForApp: Bool?
    /// An active Bouncer Unlimited subscription.
    var subscribed: Bool
    /// When an active subscription that has been cancelled runs out; `nil`
    /// while it renews, or when there is none.
    var subscriptionEnds: Date? = nil
}

/// How many more rules a customer may add.
///
/// The limit stops new rules. A customer already over it — a lapsed
/// subscriber, say — keeps every rule, though only the oldest filter (see
/// `RuleQuota`).
struct RuleAllowance: Equatable {
    let entitlement: Entitlement
    let ruleCount: Int

    /// `nil` when unlimited.
    var limit: Int? {
        entitlement.hasUnlimitedRules ? nil : PurchaseConfiguration.freeRuleLimit
    }

    /// `nil` when unlimited.
    var remaining: Int? {
        limit.map { max($0 - ruleCount, 0) }
    }

    func canAdd(_ count: Int = 1) -> Bool {
        guard let remaining else { return true }
        return count <= remaining
    }
}

/// Decides whether an App Store download predates the free version.
enum LegacyPurchasePolicy {

    /// - Parameter isProduction: TestFlight and Xcode report "1.0" as
    ///   everyone's original version, so only the production store is trusted.
    static func isPaidPurchase(originalAppVersion: String,
                               isProduction: Bool,
                               firstFreeBuild: String = PurchaseConfiguration.firstFreeBuild) -> Bool {
        guard isProduction else { return false }
        let build = originalAppVersion.trimmingCharacters(in: .whitespacesAndNewlines)
        guard build.first?.isNumber == true else { return false }
        return build.compare(firstFreeBuild, options: .numeric) == .orderedAscending
    }
}

/// Why the App Store's record of the original download couldn't be read.
enum DownloadLookupFailure: Equatable {
    /// The customer was asked to sign in and said no: don't ask again unprompted.
    case declined
    /// Offline or the App Store didn't answer: worth trying again later.
    case unavailable

    init(_ error: Error) {
        if case StoreKitError.userCancelled = error {
            self = .declined
        } else {
            self = .unavailable
        }
    }
}
