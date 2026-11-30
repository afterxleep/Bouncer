//
//  StoreKitEntitlementProvider.swift
//  Bouncer
//

import Foundation
import Combine
import StoreKit
import UIKit

/// Reads what the customer owns from StoreKit 2.
///
/// Two things grant unlimited rules: having downloaded the app while it was
/// paid, and an active subscription. Only verified App Store data counts.
final class StoreKitEntitlementProvider: EntitlementProviding {

    private let productID: String
    /// `nil` until the App Store has answered once.
    private let current = CurrentValueSubject<Entitlement?, Never>(nil)
    private var updates: Task<Void, Never>?

    init(productID: String, notificationCenter: NotificationCenter) {
        self.productID = productID
        updates = Task { [current, productID] in
            current.send(await Self.entitlement(productID: productID))
            await withTaskGroup(of: Void.self) { group in
                // Renewals, refunds, and purchases made on another device.
                group.addTask {
                    for await update in Transaction.updates {
                        if case .verified(let transaction) = update {
                            await transaction.finish()
                        }
                        current.send(await Self.entitlement(productID: productID))
                    }
                }
                // Purchases made in the paywall.
                group.addTask {
                    for await _ in Product.SubscriptionInfo.Status.updates {
                        current.send(await Self.entitlement(productID: productID))
                    }
                }
                // A subscription running out is announced by neither stream,
                // and usually happens while the app is in the background.
                group.addTask {
                    let foreground = notificationCenter
                        .notifications(named: UIApplication.willEnterForegroundNotification)
                        .map { _ in () }
                    for await _ in foreground {
                        current.send(await Self.entitlement(productID: productID))
                    }
                }
            }
        }
    }

    deinit {
        updates?.cancel()
    }

    func entitlements() -> AnyPublisher<Entitlement, Never> {
        current
            .compactMap { $0 }
            .removeDuplicates()
            .eraseToAnyPublisher()
    }

    func restore() -> AnyPublisher<Entitlement, PurchaseError> {
        Deferred { [current, productID] in
            Future { promise in
                Task {
                    do {
                        try await StoreKit.AppStore.sync()
                    } catch StoreKitError.userCancelled {
                        return promise(.failure(.cancelled))
                    } catch {
                        return promise(.failure(.storeUnavailable))
                    }
                    let entitlement = await Self.entitlement(productID: productID, refreshingDownload: true)
                    current.send(entitlement)
                    promise(.success(entitlement))
                }
            }
        }
        .eraseToAnyPublisher()
    }
}

// MARK: - Reading StoreKit

private extension StoreKitEntitlementProvider {

    static func entitlement(productID: String, refreshingDownload: Bool = false) async -> Entitlement {
        if await isPaidDownload(refreshing: refreshingDownload) {
            return .lifetime
        }
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result,
                  transaction.productID == productID,
                  transaction.revocationDate == nil else { continue }
            return .subscriber
        }
        return .free
    }

    /// Whether the App Store's record of the original download predates the
    /// free version. Failing to read it is not evidence either way, so it
    /// reads as "no" and `PurchaseState` keeps any earlier "yes".
    static func isPaidDownload(refreshing: Bool) async -> Bool {
        // The simulator has no App Store account: asking makes iOS prompt for
        // a sign-in on every launch, for an answer that can never be a
        // production download.
        #if targetEnvironment(simulator)
        return false
        #else
        var result = try? await AppTransaction.shared
        if result == nil, refreshing {
            result = try? await AppTransaction.refresh()
        }
        guard case .verified(let download) = result else { return false }
        return LegacyPurchasePolicy.isPaidPurchase(originalAppVersion: download.originalAppVersion,
                                                   isProduction: download.environment == .production)
        #endif
    }
}
