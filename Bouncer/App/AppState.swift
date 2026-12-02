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
        RuleAllowance(entitlement: purchases.effectiveEntitlement, ruleCount: filters.filters.count)
    }

    /// The rules the filter has paused because the plan doesn't cover them.
    /// The same answer the filter extension reaches from `ruleQuota`, so the
    /// list never shows a rule as working that the filter has paused.
    var pausedRuleIDs: Set<UUID> {
        let active = ruleQuota.activeRules(filters.filters, at: Date())
        guard active.count < filters.filters.count else { return [] }
        return Set(filters.filters.map(\.id)).subtracting(active.map(\.id))
    }

    /// What the filter extension should apply.
    var ruleQuota: RuleQuota {
        let limit = PurchaseConfiguration.freeRuleLimit
        switch purchases.effectiveEntitlement {
        case .lifetime:
            return .unlimited
        case .subscriber:
            // A renewing subscription is never cut off on a date: the app may
            // not run again to hear about the renewal.
            guard let ends = purchases.subscriptionEnds else { return .unlimited }
            return RuleQuota(limit: limit, unlimitedUntil: ends)
        case .free:
            return RuleQuota(limit: limit, unlimitedUntil: nil)
        }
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
    /// Saving from an editor opened before the plan stopped allowing it.
    case editorSave = "editor_save"
    case importLimit = "import_limit"
    case meter
    case settings

    var id: String { rawValue }
}

enum RestoreSource: Equatable {
    case settings
    case paywall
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
    /// An active subscription, whatever else the customer owns. Someone who
    /// paid for the app can still have subscribed while the App Store's record
    /// of that couldn't be read, and must be able to find and cancel it.
    var hasSubscription = false
    /// When a cancelled subscription runs out.
    var subscriptionEnds: Date? = nil
    /// Whether the App Store has ever answered. Until it has, nobody is
    /// limited: a customer who paid for the app must not have rules paused,
    /// or be turned away, because the first check happened offline.
    var planConfirmed = false
    /// Where a restore in progress was started, so only that screen reports it.
    var restoreSource: RestoreSource? = nil

    /// The plan the app acts on. Until the App Store has answered, nobody is
    /// limited; the plan shown in Settings is still `entitlement`.
    var effectiveEntitlement: Entitlement {
        planConfirmed ? entitlement : .lifetime
    }
    var paywall: PaywallTrigger? = nil
    var restore: RestoreStatus = .idle
}

extension PurchaseState {

    /// Seeded from the last entitlement the App Store confirmed, so a paying
    /// customer is never shown the free plan while the store is being asked.
    init(store: AppSettingsStore) {
        self.entitlement = store.entitlement
        self.planConfirmed = store.planConfirmed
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
