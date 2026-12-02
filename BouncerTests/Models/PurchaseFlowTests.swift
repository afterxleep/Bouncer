//
//  PurchaseFlowTests.swift
//  BouncerTests
//

import XCTest
import Combine
@testable import Bouncer

/// The free plan's limit, the plans that lift it, and restore — driven through
/// the store with the App Store and the rule file replaced by in-memory doubles.
final class PurchaseFlowTests: XCTestCase {

    private var provider: FakeEntitlementProvider!
    private var rules: InMemoryFilterStore!
    private var settings: AppSettingsDefaults!
    private var quotaStore: RuleQuotaStore!
    private var spy: SpyAnalyticsTracker!

    override func setUp() {
        super.setUp()
        let suite = "PurchaseFlowTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        settings = AppSettingsDefaults(userDefaults: defaults)
        quotaStore = RuleQuotaStore(userDefaults: defaults)
        provider = FakeEntitlementProvider()
        spy = SpyAnalyticsTracker()
    }

    private func makeStore(_ entitlement: Entitlement, ruleCount: Int, confirmed: Bool = true) -> AppStore {
        let existing = (0..<ruleCount).map { rule("existing \($0)") }
        rules = InMemoryFilterStore(filters: existing)
        let launch = AnalyticsLaunchContext(
            cohort: InstallCohort(installType: .newInstall, firstSeenAt: Date(timeIntervalSince1970: 0)),
            launchNumber: 1, onboardingCompleted: true, appVersion: "3.0.0 (1500)")
        return AppStore(
            initialState: AppState(settings: SettingsState(hasLaunchedApp: true, analyticsConsent: .granted),
                                   filters: FilterState(filters: existing),
                                   purchases: PurchaseState(entitlement: entitlement, planConfirmed: confirmed)),
            reducer: appReducer,
            // Same order as `BouncerApp`.
            middlewares: [
                analyticsMiddleware(tracker: spy, launch: launch, now: { Date(timeIntervalSince1970: 0) }),
                ruleLimitMiddleware(),
                purchaseMiddleware(provider: provider, appSettings: settings, quotaStore: quotaStore),
                filterMiddleware(filterStore: rules, analyticsService: SilentAnalyticsService()),
            ])
    }

    private func rule(_ phrase: String) -> Filter {
        Filter(id: UUID(), phrase: phrase, action: .junk)
    }

    /// Middleware results are delivered on the next main-queue turn, and a
    /// save chains into a reload, so let a few turns pass.
    private func settle() {
        for _ in 0..<4 {
            let turn = expectation(description: "main queue turn")
            DispatchQueue.main.async { turn.fulfill() }
            wait(for: [turn], timeout: 1)
        }
    }

    // MARK: - The free limit

    func testFreeUserCanSaveTheirFifthRule() {
        let store = makeStore(.free, ruleCount: 4)

        store.dispatch(.filter(action: .add(filter: rule("fifth"))))
        settle()

        XCTAssertEqual(rules.filters.count, 5)
        XCTAssertEqual(store.state.filters.filters.count, 5)
        XCTAssertNil(store.state.purchases.paywall)
    }

    func testFreeUsersSixthRuleIsNotSavedAndRaisesThePaywall() {
        let store = makeStore(.free, ruleCount: 5)

        store.dispatch(.filter(action: .add(filter: rule("sixth"))))
        settle()

        XCTAssertEqual(rules.filters.count, 5)
        XCTAssertFalse(rules.filters.contains { $0.phrase == "sixth" })
        XCTAssertEqual(store.state.purchases.paywall, .ruleLimit)
    }

    func testABlockedRuleIsReportedAsThePaywallItRaised() {
        let store = makeStore(.free, ruleCount: 5)

        store.dispatch(.filter(action: .add(filter: rule("sixth"))))
        settle()

        XCTAssertEqual(spy.events(named: "paywall_shown"), [.paywallShown(trigger: .ruleLimit, ruleCount: 5)])
    }

    func testABlockedImportIsReportedAsThePaywallItRaised() {
        let store = makeStore(.free, ruleCount: 4)

        store.dispatch(.filter(action: .addMany(filters: [rule("a"), rule("b")])))
        settle()

        XCTAssertEqual(spy.events(named: "paywall_shown"), [.paywallShown(trigger: .importLimit, ruleCount: 4)])
        XCTAssertTrue(spy.events(named: "rules_imported").isEmpty)
    }

    func testARuleThatWasNotSavedIsNotReportedAsCreated() {
        let store = makeStore(.free, ruleCount: 5)

        store.dispatch(.filter(action: .add(filter: rule("sixth"))))
        settle()

        XCTAssertTrue(spy.events(named: "rule_created").isEmpty)
    }

    func testSubscriberCanSaveBeyondFiveRules() {
        let store = makeStore(.subscriber, ruleCount: 5)

        store.dispatch(.filter(action: .add(filter: rule("sixth"))))
        settle()

        XCTAssertEqual(rules.filters.count, 6)
        XCTAssertNil(store.state.purchases.paywall)
    }

    func testCustomerWhoPaidForTheAppCanSaveBeyondFiveRules() {
        let store = makeStore(.lifetime, ruleCount: 40)

        store.dispatch(.filter(action: .add(filter: rule("forty-first"))))
        settle()

        XCTAssertEqual(rules.filters.count, 41)
        XCTAssertNil(store.state.purchases.paywall)
    }

    // MARK: - Import

    func testFreeUserCanImportIntoTheirRemainingSlots() {
        let store = makeStore(.free, ruleCount: 3)

        store.dispatch(.filter(action: .addMany(filters: [rule("a"), rule("b")])))
        settle()

        XCTAssertEqual(rules.filters.count, 5)
        XCTAssertNil(store.state.purchases.paywall)
    }

    func testAnImportThatOverflowsTheFreePlanSavesNothingAndRaisesThePaywall() {
        let store = makeStore(.free, ruleCount: 3)

        store.dispatch(.filter(action: .addMany(filters: [rule("a"), rule("b"), rule("c")])))
        settle()

        XCTAssertEqual(rules.filters.count, 3)
        XCTAssertEqual(store.state.purchases.paywall, .importLimit)
    }

    func testSubscriberCanImportAWholeBlockList() {
        let store = makeStore(.subscriber, ruleCount: 3)

        store.dispatch(.filter(action: .addMany(filters: (0..<200).map { rule("imported \($0)") })))
        settle()

        XCTAssertEqual(rules.filters.count, 203)
    }

    // MARK: - Over the limit

    func testLapsedSubscriberKeepsEveryRuleAndCanStillEditThem() {
        let store = makeStore(.free, ruleCount: 8)
        var edited = rules.filters[0]
        edited.phrase = "edited"

        store.dispatch(.filter(action: .update(filter: edited)))
        settle()

        XCTAssertEqual(rules.filters.count, 8)
        XCTAssertEqual(rules.filters[0].phrase, "edited")
        XCTAssertNil(store.state.purchases.paywall)
    }

    func testLapsedSubscriberCanStillDeleteRules() {
        let store = makeStore(.free, ruleCount: 8)
        let doomed = rules.filters[0].id

        store.dispatch(.filter(action: .delete(uuid: doomed)))
        settle()

        XCTAssertEqual(rules.filters.count, 7)
        XCTAssertNil(store.state.purchases.paywall)
    }

    func testLapsedSubscriberOverTheLimitCannotAddMore() {
        let store = makeStore(.free, ruleCount: 8)

        store.dispatch(.filter(action: .add(filter: rule("ninth"))))
        settle()

        XCTAssertEqual(rules.filters.count, 8)
        XCTAssertEqual(store.state.purchases.paywall, .ruleLimit)
    }

    // MARK: - Following the App Store

    func testThePlanTheAppStoreReportsReachesTheStateAndIsRemembered() {
        let store = makeStore(.free, ruleCount: 0)
        store.dispatch(.purchases(action: .observe))

        provider.current.send(.subscriber)
        settle()

        XCTAssertEqual(store.state.purchases.entitlement, .subscriber)
        XCTAssertEqual(settings.entitlement, .subscriber)
    }

    func testObservingDeliversThePlanTheAppStoreAlreadyHas() {
        provider.current.send(.lifetime)
        let store = makeStore(.free, ruleCount: 0)

        store.dispatch(.purchases(action: .observe))
        settle()

        XCTAssertEqual(store.state.purchases.entitlement, .lifetime)
        XCTAssertEqual(settings.entitlement, .lifetime)
    }

    func testALapsedSubscriptionReturnsToTheFreePlan() {
        let store = makeStore(.subscriber, ruleCount: 9)
        store.dispatch(.purchases(action: .observe))

        provider.current.send(.free)
        settle()

        XCTAssertEqual(store.state.purchases.entitlement, .free)
        XCTAssertEqual(settings.entitlement, .free)
        XCTAssertEqual(store.state.filters.filters.count, 9)
    }

    /// The original download can't always be read back — offline, for one —
    /// and a missing answer must not take away what was paid for.
    func testAPaidCustomerIsNeverMovedBackToTheFreePlan() {
        let store = makeStore(.lifetime, ruleCount: 0)
        store.dispatch(.purchases(action: .observe))

        provider.current.send(.free)
        settle()

        XCTAssertEqual(store.state.purchases.entitlement, .lifetime)
        XCTAssertEqual(settings.entitlement, .lifetime)
    }

    func testCustomerWhoPaidForTheAppAndAlsoSubscribedCanStillFindTheSubscription() {
        let store = makeStore(.free, ruleCount: 5)
        store.dispatch(.purchases(action: .observe))

        provider.current.send(StoreRecord(paidForApp: true, subscribed: true))
        settle()

        XCTAssertEqual(store.state.purchases.entitlement, .lifetime)
        XCTAssertTrue(store.state.purchases.hasSubscription)
    }

    func testCancellingTheSubscriptionIsReflected() {
        let store = makeStore(.lifetime, ruleCount: 5)
        store.dispatch(.purchases(action: .observe))
        provider.current.send(StoreRecord(paidForApp: true, subscribed: true))
        settle()

        provider.current.send(StoreRecord(paidForApp: true, subscribed: false))
        settle()

        XCTAssertFalse(store.state.purchases.hasSubscription)
        XCTAssertEqual(store.state.purchases.entitlement, .lifetime)
    }

    func testAnUnreadableDownloadRecordStillUnlocksASubscriber() {
        let store = makeStore(.free, ruleCount: 5)
        store.dispatch(.purchases(action: .observe))

        provider.current.send(StoreRecord(paidForApp: nil, subscribed: true))
        settle()

        XCTAssertEqual(store.state.purchases.entitlement, .subscriber)
    }

    // MARK: - Pausing rules the plan doesn't cover

    func testALapsedSubscriptionPausesEveryRuleAfterTheOldestFive() {
        let store = makeStore(.subscriber, ruleCount: 7)
        store.dispatch(.purchases(action: .observe))

        provider.current.send(.free)
        settle()

        let newest = Set(store.state.filters.filters.suffix(2).map(\.id))
        XCTAssertEqual(store.state.pausedRuleIDs, newest)
        XCTAssertEqual(quotaStore.quota, RuleQuota(limit: 5, unlimitedUntil: nil))
    }

    func testSubscribingAgainResumesEveryRule() {
        let store = makeStore(.free, ruleCount: 7)
        store.dispatch(.purchases(action: .observe))

        provider.current.send(.subscriber)
        settle()

        XCTAssertTrue(store.state.pausedRuleIDs.isEmpty)
        XCTAssertEqual(quotaStore.quota, .unlimited)
    }

    func testACancelledSubscriptionKeepsEveryRuleUntilItRunsOut() {
        let ends = Date(timeIntervalSince1970: 1_900_000_000)
        let store = makeStore(.free, ruleCount: 7)
        store.dispatch(.purchases(action: .observe))

        provider.current.send(StoreRecord(paidForApp: false, subscribed: true, subscriptionEnds: ends))
        settle()

        XCTAssertTrue(store.state.pausedRuleIDs.isEmpty)
        XCTAssertEqual(quotaStore.quota, RuleQuota(limit: 5, unlimitedUntil: ends))
    }

    func testACustomerWhoPaidForTheAppNeverHasRulesPaused() {
        let store = makeStore(.lifetime, ruleCount: 9)
        store.dispatch(.purchases(action: .observe))

        provider.current.send(StoreRecord(paidForApp: nil, subscribed: false))
        settle()

        XCTAssertTrue(store.state.pausedRuleIDs.isEmpty)
        XCTAssertEqual(quotaStore.quota, .unlimited)
    }

    func testAFreeUserWithinTheLimitHasNothingPaused() {
        let store = makeStore(.free, ruleCount: 5)
        XCTAssertTrue(store.state.pausedRuleIDs.isEmpty)
    }

    func testDeletingAnOldRuleResumesTheNextOne() {
        let store = makeStore(.free, ruleCount: 6)
        let sixth = store.state.filters.filters[5].id
        XCTAssertEqual(store.state.pausedRuleIDs, [sixth])

        store.dispatch(.filter(action: .delete(uuid: store.state.filters.filters[0].id)))
        settle()

        XCTAssertTrue(store.state.pausedRuleIDs.isEmpty)
    }

    // MARK: - Before the App Store has answered

    func testNoRuleIsPausedBeforeTheAppStoreHasAnswered() {
        let store = makeStore(.free, ruleCount: 9, confirmed: false)
        XCTAssertTrue(store.state.pausedRuleIDs.isEmpty)
        XCTAssertEqual(store.state.ruleQuota, .unlimited)
    }

    func testRulesCanBeAddedBeforeTheAppStoreHasAnswered() {
        let store = makeStore(.free, ruleCount: 5, confirmed: false)

        store.dispatch(.filter(action: .add(filter: rule("sixth"))))
        settle()

        XCTAssertEqual(rules.filters.count, 6)
        XCTAssertNil(store.state.purchases.paywall)
    }

    func testAnUnreadableDownloadRecordIsNotAnAnswer() {
        let store = makeStore(.free, ruleCount: 9, confirmed: false)
        // The only answer, not one following the fake's initial "free".
        provider.current.send(StoreRecord(paidForApp: nil, subscribed: false))

        store.dispatch(.purchases(action: .observe))
        settle()

        XCTAssertTrue(store.state.pausedRuleIDs.isEmpty)
        XCTAssertEqual(quotaStore.quota, .unlimited)
    }

    func testTheFirstRealAnswerAppliesTheFreePlanAndIsRemembered() {
        let store = makeStore(.free, ruleCount: 9, confirmed: false)
        store.dispatch(.purchases(action: .observe))

        provider.current.send(.free)
        settle()

        XCTAssertEqual(store.state.pausedRuleIDs.count, 4)
        XCTAssertEqual(quotaStore.quota, RuleQuota(limit: 5, unlimitedUntil: nil))
        XCTAssertTrue(settings.planConfirmed)
        XCTAssertTrue(PurchaseState(store: settings).planConfirmed)
    }

    func testTheOldestRulesKeepFilteringWhateverTheirName() {
        let base = Date(timeIntervalSince1970: 1_800_000_000)
        // Stored alphabetically, as the rules file keeps them.
        let named = ["alpha", "bravo", "charlie", "delta", "echo", "foxtrot"]
        let created = [5, 4, 3, 2, 1, 0]   // "foxtrot" is the oldest
        let filters = zip(named, created).map { name, age in
            Filter(id: UUID(), phrase: name, action: .junk, createdAt: base.addingTimeInterval(TimeInterval(age)))
        }
        let state = AppState(settings: SettingsState(),
                             filters: FilterState(filters: filters),
                             purchases: PurchaseState(entitlement: .free, planConfirmed: true))

        XCTAssertEqual(state.pausedRuleIDs, [filters[0].id])
    }

    func testThePaywallIsNotOfferedBeforeTheAppStoreHasAnswered() {
        let store = makeStore(.free, ruleCount: 2, confirmed: false)

        store.dispatch(.purchases(action: .showPaywall(.settings)))

        XCTAssertNil(store.state.purchases.paywall)
    }

    func testOnceACancelledSubscriptionHasRunOutTheAppShowsWhatTheFilterPaused() {
        let ended = Date(timeIntervalSinceNow: -60)
        let store = makeStore(.free, ruleCount: 7)
        store.dispatch(.purchases(action: .observe))

        provider.current.send(StoreRecord(paidForApp: false, subscribed: true, subscriptionEnds: ended))
        settle()

        let newest = Set(store.state.filters.filters.suffix(2).map(\.id))
        XCTAssertEqual(store.state.pausedRuleIDs, newest)
    }

    // MARK: - Restore reporting

    func testARestoreRemembersWhichScreenStartedIt() {
        let store = makeStore(.free, ruleCount: 0)

        store.dispatch(.purchases(action: .restore(from: .paywall)))

        XCTAssertEqual(store.state.purchases.restoreSource, .paywall)
    }

    func testAnAbandonedRestoreStillAppliesItsAnswerButReportsNothing() {
        let store = makeStore(.free, ruleCount: 5)
        store.dispatch(.purchases(action: .restore(from: .paywall)))
        store.dispatch(.purchases(action: .clearRestoreStatus))

        provider.finishRestore(.success(.subscriber))
        settle()

        XCTAssertEqual(store.state.purchases.entitlement, .subscriber)
        XCTAssertEqual(store.state.purchases.restore, .idle)
        XCTAssertNil(store.state.purchases.restoreSource)
    }

    func testTheRememberedPlanSeedsTheNextLaunch() {
        settings.entitlement = .subscriber
        XCTAssertEqual(PurchaseState(store: settings).entitlement, .subscriber)
    }

    // MARK: - Paywall

    func testThePaywallCanBeRequestedAndDismissed() {
        let store = makeStore(.free, ruleCount: 2)

        store.dispatch(.purchases(action: .showPaywall(.meter)))
        XCTAssertEqual(store.state.purchases.paywall, .meter)

        store.dispatch(.purchases(action: .dismissPaywall))
        XCTAssertNil(store.state.purchases.paywall)
    }

    func testSubscribingClosesThePaywall() {
        let store = makeStore(.free, ruleCount: 5)
        store.dispatch(.purchases(action: .observe))
        store.dispatch(.purchases(action: .showPaywall(.ruleLimit)))

        provider.current.send(.subscriber)
        settle()

        XCTAssertNil(store.state.purchases.paywall)
    }

    func testThePaywallIsNeverShownToSomeoneWithUnlimitedRules() {
        let store = makeStore(.lifetime, ruleCount: 2)

        store.dispatch(.purchases(action: .showPaywall(.settings)))

        XCTAssertNil(store.state.purchases.paywall)
    }

    // MARK: - Restore

    func testRestoreIsInProgressUntilTheAppStoreAnswers() {
        let store = makeStore(.free, ruleCount: 0)

        store.dispatch(.purchases(action: .restore(from: .settings)))
        settle()

        XCTAssertEqual(store.state.purchases.restore, .inProgress)
    }

    func testRestoreThatFindsASubscriptionUnlocksIt() {
        let store = makeStore(.free, ruleCount: 5)
        store.dispatch(.purchases(action: .restore(from: .settings)))

        provider.finishRestore(.success(.subscriber))
        settle()

        XCTAssertEqual(store.state.purchases.restore, .restored)
        XCTAssertEqual(store.state.purchases.entitlement, .subscriber)
        XCTAssertEqual(settings.entitlement, .subscriber)
    }

    func testRestoreThatFindsNothingSaysSo() {
        let store = makeStore(.free, ruleCount: 5)
        store.dispatch(.purchases(action: .restore(from: .settings)))

        provider.finishRestore(.success(.free))
        settle()

        XCTAssertEqual(store.state.purchases.restore, .nothingToRestore)
        XCTAssertEqual(store.state.purchases.entitlement, .free)
    }

    func testRestoreThatCannotReachTheAppStoreFailsAndChangesNothing() {
        let store = makeStore(.subscriber, ruleCount: 5)
        store.dispatch(.purchases(action: .restore(from: .settings)))

        provider.finishRestore(.failure(.storeUnavailable))
        settle()

        XCTAssertEqual(store.state.purchases.restore, .failed)
        XCTAssertEqual(store.state.purchases.entitlement, .subscriber)
    }

    func testBackingOutOfARestoreIsNotReportedAsAFailure() {
        let store = makeStore(.free, ruleCount: 0)
        store.dispatch(.purchases(action: .restore(from: .settings)))

        provider.finishRestore(.failure(.cancelled))
        settle()

        XCTAssertEqual(store.state.purchases.restore, .idle)
    }

    func testTheRestoreResultCanBeAcknowledged() {
        let store = makeStore(.free, ruleCount: 0)
        store.dispatch(.purchases(action: .restore(from: .settings)))
        provider.finishRestore(.success(.free))
        settle()

        store.dispatch(.purchases(action: .clearRestoreStatus))

        XCTAssertEqual(store.state.purchases.restore, .idle)
    }
}

// MARK: - Doubles

/// The answers the App Store can give, by the plan they grant.
extension StoreRecord {
    static let free = StoreRecord(paidForApp: false, subscribed: false)
    static let subscriber = StoreRecord(paidForApp: false, subscribed: true)
    static let lifetime = StoreRecord(paidForApp: true, subscribed: false)
}

/// Stands in for the App Store.
private final class FakeEntitlementProvider: EntitlementProviding {
    let current = CurrentValueSubject<StoreRecord, Never>(.free)
    private var pendingRestores: [PassthroughSubject<StoreRecord, PurchaseError>] = []

    func records() -> AnyPublisher<StoreRecord, Never> {
        current.eraseToAnyPublisher()
    }

    func restore() -> AnyPublisher<StoreRecord, PurchaseError> {
        let pending = PassthroughSubject<StoreRecord, PurchaseError>()
        pendingRestores.append(pending)
        return pending.eraseToAnyPublisher()
    }

    func finishRestore(_ result: Result<StoreRecord, PurchaseError>) {
        for pending in pendingRestores {
            switch result {
            case .success(let record):
                pending.send(record)
                pending.send(completion: .finished)
            case .failure(let error):
                pending.send(completion: .failure(error))
            }
        }
        pendingRestores.removeAll()
    }
}

/// Stands in for the rule file.
private final class InMemoryFilterStore: FilterStore {
    private(set) var filters: [Filter]

    init(filters: [Filter]) { self.filters = filters }

    private func done<Output>(_ value: Output) -> AnyPublisher<Output, FilterStoreError> {
        Just(value).setFailureType(to: FilterStoreError.self).eraseToAnyPublisher()
    }

    func fetch() -> AnyPublisher<[Filter], FilterStoreError> { done(filters) }

    func add(filter: Filter) -> AnyPublisher<Void, FilterStoreError> {
        filters.append(filter)
        return done(())
    }

    func addMany(filters new: [Filter]) -> AnyPublisher<Void, FilterStoreError> {
        filters.append(contentsOf: new)
        return done(())
    }

    func update(filter: Filter) -> AnyPublisher<Void, FilterStoreError> {
        if let index = filters.firstIndex(where: { $0.id == filter.id }) { filters[index] = filter }
        return done(())
    }

    func remove(uuid: UUID) -> AnyPublisher<Void, FilterStoreError> {
        filters.removeAll { $0.id == uuid }
        return done(())
    }

    func reset() -> AnyPublisher<Void, FilterStoreError> {
        filters = []
        return done(())
    }

    func decodeFromURL(url: URL) -> AnyPublisher<[Filter], FilterStoreError> { done([]) }
}

private struct SilentAnalyticsService: AnalyticsService {
    let hasValidClient = false

    func saveEvent(filter: Filter, eventType: AnalyticsEventType) -> AnyPublisher<Void, AnalyticsServiceError> {
        Just(()).setFailureType(to: AnalyticsServiceError.self).eraseToAnyPublisher()
    }
}
