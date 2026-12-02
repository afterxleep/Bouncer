//
//  LatestOnlyTests.swift
//  BouncerTests
//

import XCTest
@testable import Bouncer

@MainActor
final class LatestOnlyTests: XCTestCase {

    func testALookupThatFinishesInOrderIsDelivered() {
        let gate = LatestOnly()
        let only = gate.ticket()
        XCTAssertTrue(gate.mayDeliver(only))
    }

    func testAnOlderLookupFinishingAfterANewerOneIsDropped() {
        let gate = LatestOnly()
        let older = gate.ticket()
        let newer = gate.ticket()

        XCTAssertTrue(gate.mayDeliver(newer))
        XCTAssertFalse(gate.mayDeliver(older))
    }

    func testAnOlderLookupFinishingFirstIsStillDelivered() {
        let gate = LatestOnly()
        let older = gate.ticket()
        let newer = gate.ticket()

        XCTAssertTrue(gate.mayDeliver(older))
        XCTAssertTrue(gate.mayDeliver(newer))
    }

    func testATicketDeliversOnlyOnce() {
        let gate = LatestOnly()
        let only = gate.ticket()
        XCTAssertTrue(gate.mayDeliver(only))
        XCTAssertFalse(gate.mayDeliver(only))
    }
}
