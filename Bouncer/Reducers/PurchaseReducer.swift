//
//  PurchaseReducer.swift
//  Bouncer
//

import Foundation

func purchaseReducer(state: inout PurchaseState, action: PurchaseAction) -> Void {
    switch action {

    case .observe:
        break

    case .storeRecordChanged(let record):
        apply(record, to: &state)

    case .showPaywall(let trigger):
        // Not before the App Store has answered: the customer may already
        // own the app.
        guard !state.effectiveEntitlement.hasUnlimitedRules else { break }
        state.paywall = trigger

    case .dismissPaywall:
        state.paywall = nil

    case .restore(let source):
        state.restore = .inProgress
        state.restoreSource = source

    case .restoreFinished(.success(let record)):
        apply(record, to: &state)
        // Nobody is waiting on a restore that was abandoned.
        guard state.restore == .inProgress else { break }
        state.restore = state.entitlement.hasUnlimitedRules ? .restored : .nothingToRestore

    case .restoreFinished(.failure(.cancelled)):
        state.restore = .idle
        state.restoreSource = nil

    case .restoreFinished(.failure(.storeUnavailable)):
        guard state.restore == .inProgress else { break }
        state.restore = .failed

    case .clearRestoreStatus:
        state.restore = .idle
        state.restoreSource = nil
    }
}

private func apply(_ record: StoreRecord, to state: inout PurchaseState) {
    // An unreadable download record says nothing about a paid purchase, so
    // only a readable one, or an active subscription, counts as an answer.
    if record.paidForApp != nil || record.subscribed {
        state.planConfirmed = true
    }
    // The original download can't always be read back (offline, for one), and
    // a missing answer must not take away what was paid for.
    if record.paidForApp == true || state.entitlement == .lifetime {
        state.entitlement = .lifetime
    } else {
        state.entitlement = record.subscribed ? .subscriber : .free
    }
    state.hasSubscription = record.subscribed
    state.subscriptionEnds = record.subscriptionEnds
    if state.entitlement.hasUnlimitedRules {
        state.paywall = nil
    }
}
