//
//  RuleAllowanceTests.swift
//  BouncerTests
//

import XCTest
@testable import Bouncer

final class RuleAllowanceTests: XCTestCase {

    func testFreePlanHoldsFiveRules() {
        XCTAssertEqual(RuleAllowance(entitlement: .free, ruleCount: 0).limit, 5)
    }

    func testFreePlanWithNoRulesHasFiveSlotsLeft() {
        let allowance = RuleAllowance(entitlement: .free, ruleCount: 0)
        XCTAssertEqual(allowance.remaining, 5)
        XCTAssertTrue(allowance.canAdd())
    }

    func testFreePlanCanAddItsFifthRule() {
        let allowance = RuleAllowance(entitlement: .free, ruleCount: 4)
        XCTAssertEqual(allowance.remaining, 1)
        XCTAssertTrue(allowance.canAdd())
    }

    func testFreePlanCannotAddASixthRule() {
        let allowance = RuleAllowance(entitlement: .free, ruleCount: 5)
        XCTAssertEqual(allowance.remaining, 0)
        XCTAssertFalse(allowance.canAdd())
    }

    func testFreePlanAlreadyOverTheLimitHasNoSlotsRatherThanNegativeOnes() {
        let allowance = RuleAllowance(entitlement: .free, ruleCount: 12)
        XCTAssertEqual(allowance.remaining, 0)
        XCTAssertFalse(allowance.canAdd())
    }

    func testFreePlanAcceptsABatchThatExactlyFillsIt() {
        XCTAssertTrue(RuleAllowance(entitlement: .free, ruleCount: 2).canAdd(3))
    }

    func testFreePlanRejectsABatchThatOverflowsIt() {
        XCTAssertFalse(RuleAllowance(entitlement: .free, ruleCount: 2).canAdd(4))
    }

    func testAddingNothingIsAlwaysAllowed() {
        XCTAssertTrue(RuleAllowance(entitlement: .free, ruleCount: 9).canAdd(0))
    }

    func testSubscriberIsUnlimited() {
        let allowance = RuleAllowance(entitlement: .subscriber, ruleCount: 500)
        XCTAssertNil(allowance.limit)
        XCTAssertNil(allowance.remaining)
        XCTAssertTrue(allowance.canAdd(1_000))
    }

    func testLifetimeCustomerIsUnlimited() {
        let allowance = RuleAllowance(entitlement: .lifetime, ruleCount: 500)
        XCTAssertNil(allowance.limit)
        XCTAssertNil(allowance.remaining)
        XCTAssertTrue(allowance.canAdd(1_000))
    }

    func testOnlyTheFreePlanIsLimited() {
        XCTAssertFalse(Entitlement.free.hasUnlimitedRules)
        XCTAssertTrue(Entitlement.subscriber.hasUnlimitedRules)
        XCTAssertTrue(Entitlement.lifetime.hasUnlimitedRules)
    }
}
