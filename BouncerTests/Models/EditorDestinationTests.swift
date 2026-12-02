//
//  EditorDestinationTests.swift
//  BouncerTests
//

import XCTest
@testable import Bouncer

/// The editor offers one destination per rule. Rules saved by older versions
/// or imported from a file can carry combinations the editor never writes, and
/// opening one must not quietly move it somewhere else.
final class EditorDestinationTests: XCTestCase {

    private func rule(_ action: FilterDestination, _ subAction: FilterDestination) -> Filter {
        Filter(id: UUID(), phrase: "x", action: action, subAction: subAction)
    }

    func testASafeRuleWithoutASubActionOpensAsSafe() {
        XCTAssertEqual(rule(.allow, .none).editorDestination, .allow)
    }

    func testASafeRuleOpensAsSafe() {
        XCTAssertEqual(rule(.allow, .allow).editorDestination, .allow)
    }

    func testAJunkRuleOpensAsJunk() {
        XCTAssertEqual(rule(.junk, .none).editorDestination, .junk)
    }

    func testARuleWithNoActionOpensAsJunkLikeTheListShowsIt() {
        XCTAssertEqual(rule(.none, .none).editorDestination, .junk)
    }

    func testASpecificCategoryIsKept() {
        XCTAssertEqual(rule(.promotion, .promotionOffers).editorDestination, .promotionOffers)
        XCTAssertEqual(rule(.transaction, .transactionHealth).editorDestination, .transactionHealth)
    }

    func testAPromotionWithoutACategoryOpensAsOtherPromotions() {
        XCTAssertEqual(rule(.promotion, .none).editorDestination, .promotionOther)
        XCTAssertEqual(rule(.promotion, .promotion).editorDestination, .promotionOther)
    }

    func testATransactionWithoutACategoryOpensAsOtherTransactions() {
        XCTAssertEqual(rule(.transaction, .none).editorDestination, .transactionOther)
        XCTAssertEqual(rule(.transaction, .transaction).editorDestination, .transactionOther)
    }
}
