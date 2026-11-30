//
//  Entitlement.swift
//  Bouncer
//

import Foundation

/// What the customer is entitled to. The raw values are persisted.
enum Entitlement: String, Equatable {
    case free
    /// An active Bouncer Unlimited subscription.
    case subscriber
    /// Bought the app while it was paid; unlimited forever.
    case lifetime

    var hasUnlimitedRules: Bool { self != .free }
}

/// How many more rules a customer may add.
///
/// The limit only ever stops new rules. A customer already over it — a lapsed
/// subscriber, say — keeps every rule they have.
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
