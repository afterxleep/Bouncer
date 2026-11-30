//
//  AppState.swift
//  Bouncer
//

import Foundation
import Combine

// MARK: App State
struct AppState {
    var settings: SettingsState
    var filters: FilterState
    var purchases = PurchaseState()
}

extension AppState {

    var ruleAllowance: RuleAllowance {
        RuleAllowance(entitlement: purchases.entitlement, ruleCount: filters.filters.count)
    }

    /// The paywall an action must raise instead of running, if it would take
    /// the customer past their allowance. Editing and deleting never do.
    func paywallTrigger(blocking action: AppAction) -> PaywallTrigger? {
        switch action {
        case .filter(action: .add):
            return ruleAllowance.canAdd() ? nil : .ruleLimit
        case .filter(action: .addMany(let filters)):
            return ruleAllowance.canAdd(filters.count) ? nil : .importLimit
        default:
            return nil
        }
    }
}

// MARK: Purchase State

/// What prompted the paywall.
enum PaywallTrigger: String, Identifiable {
    case ruleLimit = "rule_limit"
    case importLimit = "import_limit"
    case meter
    case settings

    var id: String { rawValue }
}

enum RestoreStatus: Equatable {
    case idle
    case inProgress
    case restored
    case nothingToRestore
    case failed
}

struct PurchaseState {
    var entitlement: Entitlement = .free
    var paywall: PaywallTrigger? = nil
    var restore: RestoreStatus = .idle
}

extension PurchaseState {

    /// Seeded from the last entitlement the App Store confirmed, so a paying
    /// customer is never shown the free plan while the store is being asked.
    init(store: AppSettingsStore) {
        self.entitlement = store.entitlement
    }
}

// MARK: Filter State
struct FilterState {
    var filters: [Filter] = []
    var importedFilters: [Filter] = []
    var filterImportInProgress: Bool = false
    var filterError: FilterError? = nil
}

struct SettingsState {
    var hasLaunchedApp: Bool = false
    var numberOfLaunches: Int = 0
    var lastVersionPromptedForReview: String = ""
    var databaseVersion: Int = 0
    var analyticsConsent: AnalyticsConsent = .unknown
}

extension SettingsState {

    /// Seeded straight from disk rather than waiting for `fetchSettings`.
    ///
    /// That action resolves through a middleware publisher delivered on the
    /// main queue, so the first render always saw the defaults — and a returning
    /// user got a frame of onboarding before the real value arrived.
    init(store: AppSettingsStore) {
        self.hasLaunchedApp = store.hasLaunchedApp
        self.numberOfLaunches = store.numberOfLaunches
        self.lastVersionPromptedForReview = store.lastVersionPromptedForReview
        self.databaseVersion = store.databaseVersion
        self.analyticsConsent = store.analyticsConsent
    }
}
