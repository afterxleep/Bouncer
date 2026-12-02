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

    /// How long to wait before asking again when the App Store's record of the
    /// original download couldn't be read — typically because the first launch
    /// after the update happened offline.
    static let downloadRetryDelays: [Duration] = [.seconds(15), .seconds(60), .seconds(300)]

    /// Every plan that grants unlimited rules.
    private let productIDs: Set<String>
    /// `nil` until the App Store has answered once.
    private let current = CurrentValueSubject<StoreRecord?, Never>(nil)
    private let latest: LatestOnly
    private let signIn: SignInDeclined
    private var updates: Task<Void, Never>?

    @MainActor
    init(productIDs: [String], notificationCenter: NotificationCenter) {
        let productIDs = Set(productIDs)
        self.productIDs = productIDs
        let latest = LatestOnly()
        self.latest = latest
        let signIn = SignInDeclined()
        self.signIn = signIn
        updates = Task { [current, productIDs] in
            let lookup = Lookup(productIDs: productIDs, current: current, latest: latest, signIn: signIn)
            await withTaskGroup(of: Void.self) { group in
                // The first answer, asked again while the download record
                // stays unreadable.
                group.addTask {
                    for delay in [Duration.zero] + Self.downloadRetryDelays {
                        try? await Task.sleep(for: delay)
                        if Task.isCancelled { return }
                        if await lookup.publish().paidForApp != nil { return }
                        // Asking again would only show the same sign-in.
                        if await signIn.declined { return }
                    }
                }
                // Renewals, refunds, and purchases made on another device.
                group.addTask {
                    for await update in Transaction.updates {
                        if case .verified(let transaction) = update {
                            await transaction.finish()
                        }
                        await lookup.publish()
                    }
                }
                // Purchases made in the paywall.
                group.addTask {
                    for await _ in Product.SubscriptionInfo.Status.updates {
                        await lookup.publish()
                    }
                }
                // A subscription running out is announced by neither stream,
                // and usually happens while the app is in the background.
                group.addTask {
                    let foreground = notificationCenter
                        .notifications(named: UIApplication.willEnterForegroundNotification)
                        .map { _ in () }
                    for await _ in foreground {
                        await lookup.publish()
                    }
                }
            }
        }
    }

    deinit {
        updates?.cancel()
    }

    func records() -> AnyPublisher<StoreRecord, Never> {
        current
            .compactMap { $0 }
            .removeDuplicates()
            .eraseToAnyPublisher()
    }

    func restore() -> AnyPublisher<StoreRecord, PurchaseError> {
        let lookup = Lookup(productIDs: productIDs, current: current, latest: latest, signIn: signIn)
        return Deferred {
            Future { promise in
                Task {
                    do {
                        try await StoreKit.AppStore.sync()
                    } catch StoreKitError.userCancelled {
                        return promise(.failure(.cancelled))
                    } catch {
                        return promise(.failure(.storeUnavailable))
                    }
                    promise(.success(await lookup.publish(refreshingDownload: true)))
                }
            }
        }
        .eraseToAnyPublisher()
    }
}

// MARK: - Reading StoreKit

/// One read of the App Store, published only if no newer read has already
/// been: lookups overlap, and a slow one that started before a renewal must
/// not land last and undo it.
private struct Lookup {
    let productIDs: Set<String>
    /// Only sent to on the main actor, which is also where the store
    /// receives it.
    let current: CurrentValueSubject<StoreRecord?, Never>
    let latest: LatestOnly
    let signIn: SignInDeclined

    @discardableResult
    func publish(refreshingDownload: Bool = false) async -> StoreRecord {
        let ticket = await latest.ticket()
        let subscription = await Self.subscription(productIDs: productIDs)
        let record = StoreRecord(paidForApp: await isPaidDownload(userAsked: refreshingDownload),
                                 subscribed: subscription.isActive,
                                 subscriptionEnds: subscription.ends)
        return await MainActor.run {
            guard latest.mayDeliver(ticket) else { return current.value ?? record }
            current.send(record)
            return record
        }
    }

    /// Whether a subscription is active and, if it has been cancelled, when
    /// it runs out.
    static func subscription(productIDs: Set<String>) async -> (isActive: Bool, ends: Date?) {
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result,
                  productIDs.contains(transaction.productID),
                  transaction.revocationDate == nil else { continue }
            guard case .verified(let renewal)? = await transaction.subscriptionStatus?.renewalInfo,
                  !renewal.willAutoRenew else {
                return (true, nil)
            }
            return (true, transaction.expirationDate)
        }
        return (false, nil)
    }

    /// Whether the App Store's record of the original download predates the
    /// free version, or `nil` when it couldn't be read.
    ///
    /// Reading it can ask the customer to sign in. Once they've said no, it
    /// isn't asked for again this session unless they tap Restore Purchases.
    func isPaidDownload(userAsked: Bool) async -> Bool? {
        // The simulator has no App Store account: asking makes iOS prompt for
        // a sign-in on every launch, for an answer that can never be a
        // production download.
        #if targetEnvironment(simulator)
        return false
        #else
        if !userAsked, await signIn.declined { return nil }
        let result: VerificationResult<AppTransaction>
        do {
            if userAsked {
                result = try await AppTransaction.refresh()
            } else {
                result = try await AppTransaction.shared
            }
        } catch {
            if DownloadLookupFailure(error) == .declined { await signIn.decline() }
            return nil
        }
        if userAsked { await signIn.reset() }
        guard case .verified(let download) = result else { return nil }
        return LegacyPurchasePolicy.isPaidPurchase(originalAppVersion: download.originalAppVersion,
                                                   isProduction: download.environment == .production)
        #endif
    }
}

/// Remembers, for this session, that the customer cancelled an App Store
/// sign-in, so background checks stop asking.
@MainActor
final class SignInDeclined {
    private(set) var declined = false
    func decline() { declined = true }
    func reset() { declined = false }
}
