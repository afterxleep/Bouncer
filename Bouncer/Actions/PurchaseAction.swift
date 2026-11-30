//
//  PurchaseAction.swift
//  Bouncer
//

import Foundation

enum PurchaseAction {
    /// Start following the App Store. Dispatched once per launch.
    case observe
    case entitlementChanged(Entitlement)
    case showPaywall(PaywallTrigger)
    case dismissPaywall
    case restore
    case restoreFinished(Result<Entitlement, PurchaseError>)
    case clearRestoreStatus
}
