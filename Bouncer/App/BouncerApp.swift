//
//  BouncerApp.swift
//  Bouncer
//

import SwiftUI
import StoreKit

@main
struct BouncerApp: App {
    
    let store: AppStore
    let analytics: AnalyticsTracking

    init() {
        let appSettings = AppSettingsDefaults(userDefaults: UserDefaults.standard)
        PostHogConfiguration.configure(optedIn: appSettings.analyticsConsent.isGranted)

        let launchNumber = appSettings.numberOfLaunches + 1
        let launch = AnalyticsLaunchContext(
            cohort: InstallCohortStore(userDefaults: .standard)
                .resolve(numberOfLaunches: appSettings.numberOfLaunches,
                         hasLaunchedApp: appSettings.hasLaunchedApp,
                         now: Date()),
            launchNumber: launchNumber,
            onboardingCompleted: appSettings.hasLaunchedApp,
            appVersion: Bundle.main.displayVersion,
            plan: appSettings.entitlement
        )
        // Re-read on every call so a change in Help applies to the very next event.
        let analytics = ConsentGatedAnalyticsTracker(
            wrapped: PostHogAnalyticsTracker(),
            isGranted: { AppSettingsDefaults(userDefaults: .standard).analyticsConsent.isGranted }
        )
        self.analytics = analytics

        // Settings are read synchronously here so the first frame already knows
        // whether setup is finished; going through `fetchSettings` alone meant
        // onboarding flashed on every launch for a user who had completed it.
        store = AppStore(
            initialState: .init(settings: SettingsState(store: appSettings),
                                filters: FilterState(),
                                purchases: PurchaseState(store: appSettings)),
            reducer: appReducer,
            middlewares: [
                settingsMiddleware(appSettings: appSettings),
                // After settings, so a new answer is persisted before it is read;
                // before the limit, so a blocked write is reported as a paywall.
                analyticsMiddleware(tracker: analytics, launch: launch, now: Date.init),
                // Ahead of everything that saves, so a rule past the free limit
                // reaches none of it.
                ruleLimitMiddleware(),
                purchaseMiddleware(
                    provider: StoreKitEntitlementProvider(productIDs: PurchaseConfiguration.subscriptionProductIDs,
                                                          notificationCenter: .default),
                    appSettings: appSettings,
                    quotaStore: RuleQuotaStore.shared),
                filterMiddleware(filterStore: FilterStoreFile(fileURL: FilterStoreFile.sharedFileURL),
                                 analyticsService: DefaultAnalyticsService()),
                reviewMiddleware(reviewService: ReviewServiceStoreKit(appSettings: appSettings)),
            ]
        )

        // Fetch existing filters
        store.dispatch(.filter(action: .fetch))

        store.dispatch(.purchases(action: .observe))

        // Increase launch number
        store.dispatch(.settings(action: .setNumberOfLaunches(number: launchNumber)))
        store.dispatch(.settings(action: .appLaunched))
    }
    
    var body: some Scene {
        WindowGroup {
            BaseView()
                .environmentObject(store)
                .environment(\.analytics, analytics)
        }
    }
}
