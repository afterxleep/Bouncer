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
    private var spy: SpyAnalyticsTracker!

    override func setUp() {
        super.setUp()
        let suite = "PurchaseFlowTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        settings = AppSettingsDefaults(userDefaults: defaults)
        provider = FakeEntitlementProvider()
        spy = SpyAnalyticsTracker()
    }

    private func makeStore(_ entitlement: Entitlement, ruleCount: Int) -> AppStore {
        let existing = (0..<ruleCount).map { rule("existing \($0)") }
        rules = InMemoryFilterStore(filters: existing)
        let launch = AnalyticsLaunchContext(
            cohort: InstallCohort(installType: .newInstall, firstSeenAt: Date(timeIntervalSince1970: 0)),
            launchNumber: 1, onboardingCompleted: true, appVersion: "3.0.0 (1500)")
        return AppStore(
            initialState: AppState(settings: SettingsState(hasLaunchedApp: true, analyticsConsent: .granted),
                                   filters: FilterState(filters: existing),
                                   purchases: PurchaseState(entitlement: entitlement)),
            reducer: appReducer,
            middlewares: [
                ruleLimitMiddleware(),
                analyticsMiddleware(tracker: spy, launch: launch, now: { Date(timeIntervalSince1970: 0) }),
                purchaseMiddleware(provider: provider, appSettings: settings),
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

        store.dispatch(.purchases(action: .restore))
        settle()

        XCTAssertEqual(store.state.purchases.restore, .inProgress)
    }

    func testRestoreThatFindsASubscriptionUnlocksIt() {
        let store = makeStore(.free, ruleCount: 5)
        store.dispatch(.purchases(action: .restore))

        provider.finishRestore(.success(.subscriber))
        settle()

        XCTAssertEqual(store.state.purchases.restore, .restored)
        XCTAssertEqual(store.state.purchases.entitlement, .subscriber)
        XCTAssertEqual(settings.entitlement, .subscriber)
    }

    func testRestoreThatFindsNothingSaysSo() {
        let store = makeStore(.free, ruleCount: 5)
        store.dispatch(.purchases(action: .restore))

        provider.finishRestore(.success(.free))
        settle()

        XCTAssertEqual(store.state.purchases.restore, .nothingToRestore)
        XCTAssertEqual(store.state.purchases.entitlement, .free)
    }

    func testRestoreThatCannotReachTheAppStoreFailsAndChangesNothing() {
        let store = makeStore(.subscriber, ruleCount: 5)
        store.dispatch(.purchases(action: .restore))

        provider.finishRestore(.failure(.storeUnavailable))
        settle()

        XCTAssertEqual(store.state.purchases.restore, .failed)
        XCTAssertEqual(store.state.purchases.entitlement, .subscriber)
    }

    func testBackingOutOfARestoreIsNotReportedAsAFailure() {
        let store = makeStore(.free, ruleCount: 0)
        store.dispatch(.purchases(action: .restore))

        provider.finishRestore(.failure(.cancelled))
        settle()

        XCTAssertEqual(store.state.purchases.restore, .idle)
    }

    func testTheRestoreResultCanBeAcknowledged() {
        let store = makeStore(.free, ruleCount: 0)
        store.dispatch(.purchases(action: .restore))
        provider.finishRestore(.success(.free))
        settle()

        store.dispatch(.purchases(action: .clearRestoreStatus))

        XCTAssertEqual(store.state.purchases.restore, .idle)
    }
}

// MARK: - Doubles

/// Stands in for the App Store.
private final class FakeEntitlementProvider: EntitlementProviding {
    let current = CurrentValueSubject<Entitlement, Never>(.free)
    private var pendingRestores: [PassthroughSubject<Entitlement, PurchaseError>] = []

    func entitlements() -> AnyPublisher<Entitlement, Never> {
        current.eraseToAnyPublisher()
    }

    func restore() -> AnyPublisher<Entitlement, PurchaseError> {
        let pending = PassthroughSubject<Entitlement, PurchaseError>()
        pendingRestores.append(pending)
        return pending.eraseToAnyPublisher()
    }

    func finishRestore(_ result: Result<Entitlement, PurchaseError>) {
        for pending in pendingRestores {
            switch result {
            case .success(let entitlement):
                pending.send(entitlement)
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
