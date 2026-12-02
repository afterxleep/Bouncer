//
//  PurchaseAction.swift
//  Bouncer
//

import Foundation

enum PurchaseAction {
    /// Start following the App Store. Dispatched once per launch.
    case observe
    case storeRecordChanged(StoreRecord)
    case showPaywall(PaywallTrigger)
    case dismissPaywall
    case restore(from: RestoreSource)
    case restoreFinished(Result<StoreRecord, PurchaseError>)
    case clearRestoreStatus
}
