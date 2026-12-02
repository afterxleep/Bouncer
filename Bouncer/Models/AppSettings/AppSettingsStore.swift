//
//  AppSettingsStore.swift
//  Bouncers
//

import Foundation

enum AppSettingsKeys: String {
    case hasLaunchedApp
    case numberOfLaunches
    case lastVersionPromptedForReview
    case databaseVersion
    case analyticsConsent
    case entitlement
    case planConfirmed
}

protocol AppSettingsStore {
    var userDefaults: UserDefaults { get set }
    var hasLaunchedApp: Bool { get set }
    var numberOfLaunches: Int { get set }
    var lastVersionPromptedForReview: String { get set }
    var databaseVersion: Int { get set }
    var analyticsConsent: AnalyticsConsent { get set }
    var entitlement: Entitlement { get set }
    var planConfirmed: Bool { get set }
}
