//
//  RuleQuotaTests.swift
//  BouncerTests
//

import XCTest
@testable import Bouncer

final class RuleQuotaTests: XCTestCase {

    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let rules = (1...8).map { Filter(id: UUID(), phrase: "rule \($0)", action: .junk) }

    func testAnUnlimitedQuotaAppliesEveryRule() {
        XCTAssertEqual(RuleQuota.unlimited.activeRules(rules, at: now), rules)
    }

    func testALimitAppliesOnlyTheOldestRules() {
        let quota = RuleQuota(limit: 5, unlimitedUntil: nil)
        XCTAssertEqual(quota.activeRules(rules, at: now), Array(rules.prefix(5)))
    }

    func testALimitAboveTheRuleCountAppliesEveryRule() {
        let quota = RuleQuota(limit: 5, unlimitedUntil: nil)
        XCTAssertEqual(quota.activeRules(Array(rules.prefix(3)), at: now), Array(rules.prefix(3)))
    }

    func testACancelledSubscriptionKeepsEveryRuleUntilItEnds() {
        let quota = RuleQuota(limit: 5, unlimitedUntil: now.addingTimeInterval(60))
        XCTAssertEqual(quota.activeRules(rules, at: now), rules)
    }

    func testACancelledSubscriptionPausesTheNewerRulesOnceItEnds() {
        let quota = RuleQuota(limit: 5, unlimitedUntil: now.addingTimeInterval(-60))
        XCTAssertEqual(quota.activeRules(rules, at: now), Array(rules.prefix(5)))
    }

    func testTheOldestRulesAreKeptWhateverOrderTheyAreStoredIn() {
        let base = Date(timeIntervalSince1970: 1_800_000_000)
        // Stored newest first; the quota must still keep the two oldest.
        let stored = (0..<4).map { age in
            Filter(id: UUID(), phrase: "rule \(age)", action: .junk,
                   createdAt: base.addingTimeInterval(TimeInterval(-age)))
        }
        let quota = RuleQuota(limit: 2, unlimitedUntil: nil)

        XCTAssertEqual(quota.activeRules(stored, at: now).map(\.id), [stored[2].id, stored[3].id])
    }

    func testRulesFromBeforeCreationDatesWereRecordedCountAsOldest() {
        let legacy = Filter(id: UUID(), phrase: "zulu", action: .junk)
        let dated = Filter(id: UUID(), phrase: "alpha", action: .junk, createdAt: now)
        let quota = RuleQuota(limit: 1, unlimitedUntil: nil)

        XCTAssertEqual(quota.activeRules([dated, legacy], at: now), [legacy])
    }

    /// Order decides which rule wins when two match, so pausing must not
    /// reshuffle the rules that keep working.
    func testActiveRulesKeepTheirStoredOrder() {
        let base = Date(timeIntervalSince1970: 1_800_000_000)
        let newer = Filter(id: UUID(), phrase: "alpha", action: .junk, createdAt: base.addingTimeInterval(10))
        let older = Filter(id: UUID(), phrase: "bravo", action: .junk, createdAt: base)
        let newest = Filter(id: UUID(), phrase: "charlie", action: .junk, createdAt: base.addingTimeInterval(20))
        let quota = RuleQuota(limit: 2, unlimitedUntil: nil)

        XCTAssertEqual(quota.activeRules([newer, older, newest], at: now), [newer, older])
    }

    func testAnImpossibleNegativeLimitAppliesEveryRule() {
        let quota = RuleQuota(limit: -1, unlimitedUntil: nil)
        XCTAssertEqual(quota.activeRules(rules, at: now), rules)
    }

    // MARK: - Shared storage

    private func makeStore() -> RuleQuotaStore {
        let suite = "RuleQuotaTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return RuleQuotaStore(userDefaults: defaults)
    }

    func testNothingStoredReadsAsUnlimited() {
        XCTAssertEqual(makeStore().quota, .unlimited)
    }

    func testAStoredQuotaIsReadBack() {
        let store = makeStore()
        let quota = RuleQuota(limit: 5, unlimitedUntil: now)

        store.quota = quota

        XCTAssertEqual(store.quota, quota)
    }

    func testAnUnreadableStoredQuotaReadsAsUnlimited() {
        let store = makeStore()
        store.userDefaults.set(Data("not a quota".utf8), forKey: RuleQuotaStore.key)
        XCTAssertEqual(store.quota, .unlimited)
    }
}
