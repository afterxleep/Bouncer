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
final class StoreKitEntitlementProviderTests: XCTestCase {

    private let productID = PurchaseConfiguration.monthlyProductID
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
        StoreKitEntitlementProvider(productID: productID, notificationCenter: notifications)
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
        provider.entitlements()
            .sink { if $0 == expected { reached.fulfill() } }
            .store(in: &cancellables)
        await fulfillment(of: [reached], timeout: 15)
    }

    private func monthlyProduct() async throws -> Product {
        let products = try await Product.products(for: [productID])
        return try XCTUnwrap(products.first)
    }

    func testTheConfiguredProductIsAMonthlySubscriptionAtNinetyNineCents() async throws {
        let product = try await monthlyProduct()
        XCTAssertEqual(product.type, .autoRenewable)
        XCTAssertEqual(product.price, Decimal(string: "0.99"))
        XCTAssertEqual(product.subscription?.subscriptionPeriod.unit, .month)
        XCTAssertEqual(product.subscription?.subscriptionPeriod.value, 1)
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

    func testRestoreReportsAnActiveSubscription() async throws {
        try await session.buyProduct(identifier: productID)
        let restored = expectation(description: "restore finishes")
        var outcome: Entitlement?

        provider.restore()
            .sink(receiveCompletion: { _ in restored.fulfill() },
                  receiveValue: { outcome = $0 })
            .store(in: &cancellables)

        await fulfillment(of: [restored], timeout: 15)
        XCTAssertEqual(outcome, .subscriber)
    }
}
