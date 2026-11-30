//
//  PurchaseMiddleware.swift
//  Bouncer
//

import Foundation
import Combine

/// Stops a rule from being saved once the free plan is full.
///
/// Must come first: returning `nil` ends the middleware chain, so neither
/// analytics nor the rule file ever sees the action. The reducer raises the
/// paywall for the same action.
func ruleLimitMiddleware() -> Middleware<AppState, AppAction> {
    return { state, action in
        state.paywallTrigger(blocking: action) == nil ? Empty().eraseToAnyPublisher() : nil
    }
}

/// Follows the App Store's record of what was bought and remembers the answer.
func purchaseMiddleware(provider: EntitlementProviding,
                        appSettings: AppSettingsStore) -> Middleware<AppState, AppAction> {
    var settings = appSettings
    return { state, action in
        switch action {

        case .purchases(action: .observe):
            return provider.entitlements()
                .map { AppAction.purchases(action: .entitlementChanged($0)) }
                .eraseToAnyPublisher()

        // Persisted from the state, not the action: the reducer may have
        // declined to downgrade a paid customer.
        case .purchases(action: .entitlementChanged), .purchases(action: .restoreFinished(.success)):
            settings.entitlement = state.purchases.entitlement

        case .purchases(action: .restore):
            return provider.restore()
                .map { AppAction.purchases(action: .restoreFinished(.success($0))) }
                .catch { Just(AppAction.purchases(action: .restoreFinished(.failure($0)))) }
                .eraseToAnyPublisher()

        default:
            break
        }
        return Empty().eraseToAnyPublisher()
    }
}
