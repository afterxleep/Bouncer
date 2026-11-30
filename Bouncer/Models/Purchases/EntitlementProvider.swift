//
//  EntitlementProvider.swift
//  Bouncer
//

import Foundation
import Combine

enum PurchaseError: Error, Equatable {
    /// The App Store could not be reached, or refused the request.
    case storeUnavailable
    /// The customer backed out of signing in to the App Store.
    case cancelled
}

/// The app's single seam to the App Store's record of what was bought.
protocol EntitlementProviding {

    /// The current entitlement, then every later change — a renewal lapsing, a
    /// purchase on another device, a refund — for as long as it is observed.
    func entitlements() -> AnyPublisher<Entitlement, Never>

    /// Asks the App Store again, on the customer's request. May prompt them to
    /// sign in, so it is never called automatically.
    func restore() -> AnyPublisher<Entitlement, PurchaseError>
}
