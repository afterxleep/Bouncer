//
//  DownloadLookupFailureTests.swift
//  BouncerTests
//

import XCTest
import StoreKit
@testable import Bouncer

/// A customer who cancels the App Store sign-in must not be asked again on
/// every launch; a network failure is worth retrying.
final class DownloadLookupFailureTests: XCTestCase {

    func testCancellingTheSignInIsADecline() {
        XCTAssertEqual(DownloadLookupFailure(StoreKitError.userCancelled), .declined)
    }

    func testANetworkFailureCanBeRetried() {
        XCTAssertEqual(DownloadLookupFailure(StoreKitError.networkError(URLError(.notConnectedToInternet))), .unavailable)
        XCTAssertEqual(DownloadLookupFailure(URLError(.timedOut)), .unavailable)
    }

    func testAnUnknownFailureCanBeRetried() {
        XCTAssertEqual(DownloadLookupFailure(StoreKitError.unknown), .unavailable)
    }
}
