//
//  LegacyPurchasePolicyTests.swift
//  BouncerTests
//

import XCTest
@testable import Bouncer

final class LegacyPurchasePolicyTests: XCTestCase {

    private func isPaid(_ build: String, production: Bool = true) -> Bool {
        LegacyPurchasePolicy.isPaidPurchase(originalAppVersion: build,
                                            isProduction: production,
                                            firstFreeBuild: "1500")
    }

    func testAShippedPaidBuildIsAPaidPurchase() {
        XCTAssertTrue(isPaid("1341"))
    }

    func testTheLastBuildBeforeTheCutoffIsAPaidPurchase() {
        XCTAssertTrue(isPaid("1499"))
    }

    func testTheFirstFreeBuildIsNotAPaidPurchase() {
        XCTAssertFalse(isPaid("1500"))
    }

    func testALaterFreeBuildIsNotAPaidPurchase() {
        XCTAssertFalse(isPaid("1501"))
    }

    func testBuildsCompareAsNumbersNotText() {
        // As text "999" sorts after "1500"; a customer from build 999 paid.
        XCTAssertTrue(isPaid("999"))
        XCTAssertFalse(isPaid("15000"))
    }

    func testADottedBuildFromTheEarlyVersionsIsAPaidPurchase() {
        XCTAssertTrue(isPaid("1.2.0"))
    }

    func testSurroundingWhitespaceIsIgnored() {
        XCTAssertTrue(isPaid(" 1341\n"))
    }

    func testAMissingOriginalVersionIsNotAPaidPurchase() {
        XCTAssertFalse(isPaid(""))
        XCTAssertFalse(isPaid("   "))
    }

    func testAnOriginalVersionWithoutANumberIsNotAPaidPurchase() {
        XCTAssertFalse(isPaid("beta"))
    }

    /// TestFlight and Xcode report "1.0" for everyone, which would otherwise
    /// unlock the app for every tester.
    func testOutsideTheProductionStoreNothingIsAPaidPurchase() {
        XCTAssertFalse(isPaid("1.0", production: false))
        XCTAssertFalse(isPaid("1341", production: false))
    }

    func testTheShippedCutoffIsBuild1500() {
        XCTAssertTrue(LegacyPurchasePolicy.isPaidPurchase(originalAppVersion: "1499", isProduction: true))
        XCTAssertFalse(LegacyPurchasePolicy.isPaidPurchase(originalAppVersion: "1500", isProduction: true))
    }
}
