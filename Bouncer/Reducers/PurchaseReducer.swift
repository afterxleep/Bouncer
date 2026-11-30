//
//  PurchaseReducer.swift
//  Bouncer
//

import Foundation

func purchaseReducer(state: inout PurchaseState, action: PurchaseAction) -> Void {
    switch action {

    case .observe:
        break

    case .entitlementChanged(let entitlement):
        apply(entitlement, to: &state)

    case .showPaywall(let trigger):
        guard !state.entitlement.hasUnlimitedRules else { break }
        state.paywall = trigger

    case .dismissPaywall:
        state.paywall = nil

    case .restore:
        state.restore = .inProgress

    case .restoreFinished(.success(let entitlement)):
        apply(entitlement, to: &state)
        state.restore = state.entitlement.hasUnlimitedRules ? .restored : .nothingToRestore

    case .restoreFinished(.failure(.cancelled)):
        state.restore = .idle

    case .restoreFinished(.failure(.storeUnavailable)):
        state.restore = .failed

    case .clearRestoreStatus:
        state.restore = .idle
    }
}

private func apply(_ entitlement: Entitlement, to state: inout PurchaseState) {
    // The original download can't always be read back (offline, for one), and
    // a missing answer must not take away what was paid for.
    if state.entitlement != .lifetime {
        state.entitlement = entitlement
    }
    if state.entitlement.hasUnlimitedRules {
        state.paywall = nil
    }
}
