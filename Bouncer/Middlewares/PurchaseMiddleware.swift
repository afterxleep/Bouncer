//
//  PurchaseMiddleware.swift
//  Bouncer
//

import Foundation
import Combine

/// Stops a rule from being saved once the free plan is full.
///
/// Returning `nil` ends the middleware chain, so nothing after this one — the
/// rule file included — sees the action. The reducer raises the paywall for
/// the same action.
func ruleLimitMiddleware() -> Middleware<AppState, AppAction> {
    return { state, action in
        state.paywallTrigger(blocking: action) == nil ? Empty().eraseToAnyPublisher() : nil
    }
}

/// Follows the App Store's record of what was bought and remembers the answer.
func purchaseMiddleware(provider: EntitlementProviding,
                        appSettings: AppSettingsStore,
                        quotaStore: RuleQuotaStore?) -> Middleware<AppState, AppAction> {
    var settings = appSettings
    return { state, action in
        switch action {

        case .purchases(action: .observe):
            return provider.records()
                .map { AppAction.purchases(action: .storeRecordChanged($0)) }
                .eraseToAnyPublisher()

        // Persisted from the state, not the action: the reducer may have
        // declined to downgrade a paid customer.
        case .purchases(action: .storeRecordChanged), .purchases(action: .restoreFinished(.success)):
            settings.entitlement = state.purchases.entitlement
            settings.planConfirmed = state.purchases.planConfirmed
            quotaStore?.quota = state.ruleQuota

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
