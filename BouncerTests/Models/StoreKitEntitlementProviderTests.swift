//
//  StoreKitEntitlementProviderTests.swift
//  BouncerTests
//

import XCTest
import Combine
import StoreKit
import StoreKitTest
import UIKit
@testable import Bouncer

/// Runs the real StoreKit provider against the local StoreKit configuration.
@MainActor
final class StoreKitEntitlementProviderTests: XCTestCase {


    private let productID = PurchaseConfiguration.monthlyProductID
    private let yearlyID = PurchaseConfiguration.yearlyProductID
    private var session: SKTestSession!
    private var provider: StoreKitEntitlementProvider!
    private var notifications: NotificationCenter!
    private var cancellables: Set<AnyCancellable> = []

    override func setUpWithError() throws {
        try super.setUpWithError()
        session = try SKTestSession(configurationFileNamed: "Bouncer")
        session.resetToDefaultState()
        session.disableDialogs = true
        session.clearTransactions()
        notifications = NotificationCenter()
        provider = makeProvider()
    }

    private func makeProvider() -> StoreKitEntitlementProvider {
        StoreKitEntitlementProvider(productIDs: PurchaseConfiguration.subscriptionProductIDs, notificationCenter: notifications)
    }

    override func tearDown() {
        cancellables.removeAll()
        provider = nil
        session.clearTransactions()
        session = nil
        super.tearDown()
    }

    /// Fulfils once the provider has published `expected`.
    private func expectEntitlement(_ expected: Entitlement) async {
        let reached = expectation(description: "entitlement becomes \(expected)")
        reached.assertForOverFulfill = false
        provider.records()
            .sink { if $0.entitlement == expected { reached.fulfill() } }
            .store(in: &cancellables)
        await fulfillment(of: [reached], timeout: 15)
    }

    private func monthlyProduct() async throws -> Product {
        let products = try await Product.products(for: [productID])
        return try XCTUnwrap(products.first)
    }

    func testTheMonthlyPlanIsAMonthlySubscriptionAtTwoNinetyNine() async throws {
        let product = try await monthlyProduct()
        XCTAssertEqual(product.type, .autoRenewable)
        XCTAssertEqual(product.price, Decimal(string: "2.99"))
        XCTAssertEqual(product.subscription?.subscriptionPeriod.unit, .month)
        XCTAssertEqual(product.subscription?.subscriptionPeriod.value, 1)
    }

    func testTheYearlyPlanIsAYearlySubscriptionAtFourteenNinetyNineInTheSameGroup() async throws {
        let products = try await Product.products(for: [yearlyID])
        let yearly = try XCTUnwrap(products.first)
        let monthly = try await monthlyProduct()
        XCTAssertEqual(yearly.type, .autoRenewable)
        XCTAssertEqual(yearly.price, Decimal(string: "14.99"))
        XCTAssertEqual(yearly.subscription?.subscriptionPeriod.unit, .year)
        XCTAssertEqual(yearly.subscription?.subscriptionGroupID, monthly.subscription?.subscriptionGroupID)
    }

    func testBuyingTheYearlyPlanUnlocksUnlimitedRules() async throws {
        await expectEntitlement(.free)

        try await session.buyProduct(identifier: yearlyID)

        await expectEntitlement(.subscriber)
    }

    func testWithNoPurchaseTheCustomerIsOnTheFreePlan() async {
        await expectEntitlement(.free)
    }

    func testBuyingTheSubscriptionUnlocksUnlimitedRules() async throws {
        await expectEntitlement(.free)

        try await session.buyProduct(identifier: productID)

        await expectEntitlement(.subscriber)
    }

    func testASubscriptionBoughtBeforeLaunchIsRecognisedImmediately() async throws {
        try await session.buyProduct(identifier: productID)
        provider = makeProvider()

        await expectEntitlement(.subscriber)
    }

    /// StoreKit announces nothing when a subscription simply runs out, so the
    /// provider looks again each time the app returns to the foreground.
    func testASubscriptionThatRanOutIsNoticedWhenTheAppComesBack() async throws {
        // The test session only lets a subscription lapse under accelerated
        // time with renewal switched off.
        session.timeRate = .oneRenewalEveryTwoSeconds
        try await session.buyProduct(identifier: productID)
        await expectEntitlement(.subscriber)
        let bought = try XCTUnwrap(session.allTransactions().first)
        try session.disableAutoRenewForTransaction(identifier: bought.identifier)

        let returningToTheApp = Task { [notifications] in
            while !Task.isCancelled {
                notifications?.post(name: UIApplication.willEnterForegroundNotification, object: nil)
                try? await Task.sleep(for: .milliseconds(500))
            }
        }
        defer { returningToTheApp.cancel() }

        await expectEntitlement(.free)
    }

    func testARefundedSubscriptionReturnsToTheFreePlan() async throws {
        try await session.buyProduct(identifier: productID)
        await expectEntitlement(.subscriber)
        let transaction = try XCTUnwrap(session.allTransactions().first)

        try await session.refundTransaction(identifier: transaction.identifier)

        await expectEntitlement(.free)
    }

    func testACancelledSubscriptionReportsWhenItEnds() async throws {
        try await session.buyProduct(identifier: productID)
        await expectEntitlement(.subscriber)
        let bought = try XCTUnwrap(session.allTransactions().first)

        try session.disableAutoRenewForTransaction(identifier: bought.identifier)
        notifications.post(name: UIApplication.willEnterForegroundNotification, object: nil)

        let reported = expectation(description: "end date reported")
        reported.assertForOverFulfill = false
        provider.records()
            .sink { if $0.subscribed, $0.subscriptionEnds != nil { reported.fulfill() } }
            .store(in: &cancellables)
        await fulfillment(of: [reported], timeout: 15)
    }

    func testRestoreReportsAnActiveSubscription() async throws {
        try await session.buyProduct(identifier: productID)
        let restored = expectation(description: "restore finishes")
        var outcome: StoreRecord?

        provider.restore()
            .sink(receiveCompletion: { _ in restored.fulfill() },
                  receiveValue: { outcome = $0 })
            .store(in: &cancellables)

        await fulfillment(of: [restored], timeout: 15)
        XCTAssertEqual(outcome?.subscribed, true)
    }
}

private extension StoreRecord {
    /// The plan this record grants on its own, ignoring anything remembered.
    var entitlement: Entitlement {
        if paidForApp == true { return .lifetime }
        return subscribed ? .subscriber : .free
    }
}
