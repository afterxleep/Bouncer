//
//  RuleQuota.swift
//  Bouncer
//
//  Shared with the message filter extension.
//

import Foundation

/// How many rules the message filter applies.
///
/// Rules past the limit are paused, not deleted: they stay in the list and
/// filter again once the plan allows. The oldest rules are the ones kept, so
/// which rules work never depends on their names or how busy they've been.
struct RuleQuota: Codable, Equatable {
    /// `nil` applies every rule.
    var limit: Int?
    /// When set, every rule applies until this moment, and `limit` after it —
    /// a cancelled subscription that hasn't run out yet. Lets the filter pause
    /// rules on time even if the app isn't opened. The app only learns of a
    /// cancellation or re-subscription when it runs, so a change it hasn't
    /// seen yet leaves the last quota in place.
    var unlimitedUntil: Date?

    static let unlimited = RuleQuota(limit: nil, unlimitedUntil: nil)

    /// The rules the filter applies at `date`. They keep their stored order,
    /// because that order decides which rule wins when two match.
    func activeRules(_ rules: [Filter], at date: Date) -> [Filter] {
        // A negative limit can only come from damaged storage; applying
        // every rule is the safe reading.
        guard let limit, limit >= 0, rules.count > limit else { return rules }
        if let unlimitedUntil, date < unlimitedUntil { return rules }
        // Rules without a date predate dates being recorded, so they're the
        // oldest; among equals, stored order breaks the tie.
        let oldest = rules.enumerated()
            .sorted { lhs, rhs in
                let left = lhs.element.createdAt ?? .distantPast
                let right = rhs.element.createdAt ?? .distantPast
                return left == right ? lhs.offset < rhs.offset : left < right
            }
            .prefix(limit)
            .map(\.element.id)
        let kept = Set(oldest)
        return rules.filter { kept.contains($0.id) }
    }
}

/// Where the app leaves the quota for the filter extension.
struct RuleQuotaStore {
    static let key = "ruleQuota"

    let userDefaults: UserDefaults

    /// The app group both processes can read.
    static var shared: RuleQuotaStore? {
        UserDefaults(suiteName: FilterStoreFile.groupContainer).map(RuleQuotaStore.init)
    }

    /// Absent or unreadable reads as unlimited: the filter never pauses rules
    /// on a guess.
    var quota: RuleQuota {
        get {
            guard let data = userDefaults.data(forKey: Self.key),
                  let quota = try? JSONDecoder().decode(RuleQuota.self, from: data) else { return .unlimited }
            return quota
        }
        nonmutating set {
            // An encoding failure leaves the previous quota in place rather
            // than clearing it, which would read as unlimited.
            guard let data = try? JSONEncoder().encode(newValue) else { return }
            userDefaults.set(data, forKey: Self.key)
        }
    }
}
