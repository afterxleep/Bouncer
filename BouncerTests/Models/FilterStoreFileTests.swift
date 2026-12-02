//
//  FilterStoreFileTests.swift
//  BouncerTests
//

import XCTest
@testable import Bouncer
import Combine

class FilterStoreFileTests: XCTestCase {

    /// Never the shared file: on a device that is the customer's real rules.
    let rulesURL = FileManager.default.temporaryDirectory
        .appendingPathComponent("BouncerTests-\(UUID().uuidString).json")
    lazy var filterStore = FilterStoreFile(fileURL: rulesURL)

    var filters: [Filter] = [
        Filter(id: UUID(), phrase: "rappi", type: .any, action: .junk),
        Filter(id: UUID(), phrase: "etb", type: .sender, action: .promotion, subAction: .none, useRegex: false),
        Filter(id: UUID(), phrase: "etb2", type: .sender, action: .promotion, subAction: .promotionCoupons, useRegex: false),
        Filter(id: UUID(), phrase: "etb3", type: .sender, action: .promotion, subAction: .promotionOffers, useRegex: false),
        Filter(id: UUID(), phrase: "your code", type: .message, action: .transaction, subAction: .none, useRegex: false),
        Filter(id: UUID(), phrase: "your code2", type: .message, action: .transaction, subAction: .transactionOrder, useRegex: false),
        Filter(id: UUID(), phrase: "your code3", type: .message, action: .transaction, subAction: .transactionFinance, useRegex: false),
        Filter(id: UUID(), phrase: "your code4", type: .message, action: .transaction, subAction: .transactionReminders, useRegex: false),
        Filter(id: UUID(), phrase: "[b-chm-pP]at|ot", type: .message, action: .junk, subAction: .none, useRegex: true),
        Filter(id: UUID(), phrase: "YoUR COdE", type: .message, action: .junk, subAction: .none, useRegex: true)
    ]
    var totalOldStoreFilters = 5

    override func setUp() {
        super.setUp()
        let expectation = self.expectation(description: "Reset Filters")
        _ = filterStore.reset()
            .sink(receiveCompletion: { _ in }, receiveValue: { value in
                expectation.fulfill()
            })
        waitForExpectations(timeout: 1, handler: nil)

        for filter in filters {
            let expectation = self.expectation(description: "Adding Test Filters")
            _ = filterStore.add(filter: filter)
                .sink(receiveCompletion: { _ in }, receiveValue: { value in
                    expectation.fulfill()
                })
            waitForExpectations(timeout: 1, handler: nil)
        }
    }
    
    override func tearDown() {
        try? FileManager.default.removeItem(at: rulesURL)
        _ = filterStore.reset()
    }

    /// Tests run hosted in the real app. On a phone the shared file is the
    /// customer's rule list, and a test that wrote to it wiped it.
    func test05_AStoreNeverTouchesTheSharedRulesFile() throws {
        let shared = try XCTUnwrap(FilterStoreFile.sharedFileURL)
        let before = try? Data(contentsOf: shared)

        _ = fetchFilters()
        let reset = expectation(description: "reset")
        _ = filterStore.reset().sink(receiveCompletion: { _ in reset.fulfill() }, receiveValue: { _ in })
        wait(for: [reset], timeout: 2)

        XCTAssertEqual(try? Data(contentsOf: shared), before)
        XCTAssertTrue(FileManager.default.fileExists(atPath: rulesURL.path))
    }

    func test10_AddFilters() {
        let filters: [Filter] = self.fetchFilters()
        XCTAssertEqual(self.filters.count, filters.count)

        let regexFilter = filters[1]
        XCTAssertEqual(regexFilter.phrase, "[b-chm-pP]at|ot")
        
        let wordFilter = filters[6]
        XCTAssertEqual(wordFilter.phrase, "your code")

    }
    
    func test15_AddManyFilters() {
        var filters: [Filter] = self.fetchFilters()
        XCTAssertEqual(self.filters.count, filters.count)
        
        let newFilter = Filter(id: UUID(), phrase: "some new filter")
        let newFilters = [
            filters.first(where: { $0.phrase == "rappi" })!,
            newFilter,
        ]
        
        let expectation = self.expectation(description: "Add Many Filters")
        _ = filterStore.addMany(filters: newFilters)
            .sink(receiveCompletion: {_ in }, receiveValue: { value in
                expectation.fulfill()
            })
        waitForExpectations(timeout: 1, handler: nil)
        
        filters = self.fetchFilters()
        XCTAssertEqual(self.filters.count + newFilters.count, filters.count)
        
        let rappis = filters.filter { $0.phrase == "rappi" }
        XCTAssertEqual(2, rappis.count)
        XCTAssertEqual(2, Set(rappis.map(\.id)).count, "Expected duplicate filters to have different IDs")
        
        let addedNewFilters = filters.filter { $0.phrase == newFilter.phrase }
        XCTAssertEqual(1, addedNewFilters.count)
        XCTAssertEqual(newFilter.id, addedNewFilters.first!.id)
    }
    
    func test20_DeleteFilter() {
        var expectation = self.expectation(description: "Fetch Filters")

        var filters: [Filter] = []
        _ = filterStore.fetch()
            .sink(receiveCompletion: {_ in }, receiveValue: { value in
                filters = value
                expectation.fulfill()
            })
        waitForExpectations(timeout: 1, handler: nil)
        let index = Int.random(in: 0..<filters.count)
        let id = filters[index].id

        expectation = self.expectation(description: "Delete Filter")
        _ = filterStore.remove(uuid: id)
            .sink(receiveCompletion: {_ in }, receiveValue: { value in
                expectation.fulfill()
            })
        waitForExpectations(timeout: 1, handler: nil)

        expectation = self.expectation(description: "Fetch Filters")
        _ = filterStore.fetch()
            .sink(receiveCompletion: {_ in }, receiveValue: { value in
                filters = value
                expectation.fulfill()
            })
        waitForExpectations(timeout: 1, handler: nil)
        XCTAssertEqual(self.filters.count-1, filters.count)

    }

    func test99_MigrateV1() {
        let oldStoreData = [
            FilterV1(id: UUID(), phrase: "rappi", type: .any, action: .junk),
            FilterV1(id: UUID(), phrase: "etb", type: .sender, action: .promotion),
            FilterV1(id: UUID(), phrase: "your code", type: .message, action: .transaction),
            FilterV1(id: UUID(), phrase: "[b-chm-pP]at|ot", type: .message, action: .junk, useRegex: true),
            FilterV1(id: UUID(), phrase: "YoUR COdE", type: .message, action: .junk, useRegex: false)
        ]
        let url = rulesURL
        guard let data = try? JSONEncoder().encode(oldStoreData) else {
            XCTFail("Could not encode legacy data")
            return
        }
        do {
            try data.write(to: url)
        } catch {
            XCTFail("Could not write sample data")
            return
        }

        let migrator = FilterStoreFileMigrator(store: self.filterStore)
        let expectation = self.expectation(description: "Fetch Filters")
        _ = migrator.migrateV1()
            .sink(receiveCompletion: {_ in }, receiveValue: { value in
                expectation.fulfill()
        })
        waitForExpectations(timeout: 1, handler: nil)
        let filters: [Filter] = self.fetchFilters()
        XCTAssertEqual(filters.count, 5)

        var filter = filters[0]
        XCTAssertEqual(filter.phrase, "YoUR COdE")
        XCTAssertEqual(filter.action, .junk)
        XCTAssertEqual(filter.subAction, .none)
        XCTAssertEqual(filter.useRegex, false)
        XCTAssertEqual(filter.caseSensitive, false)

        filter = filters[1]
        XCTAssertEqual(filter.phrase, "[b-chm-pP]at|ot")
        XCTAssertEqual(filter.action, .junk)
        XCTAssertEqual(filter.subAction, .none)
        XCTAssertEqual(filter.useRegex, true)
        XCTAssertEqual(filter.caseSensitive, false)

        filter = filters[2]
        XCTAssertEqual(filter.phrase, "etb")
        XCTAssertEqual(filter.action, .promotion)
        XCTAssertEqual(filter.subAction, .promotionOther)
        XCTAssertEqual(filter.useRegex, false)
        XCTAssertEqual(filter.caseSensitive, false)

        filter = filters[3]
        XCTAssertEqual(filter.phrase, "rappi")
        XCTAssertEqual(filter.action, .junk)
        XCTAssertEqual(filter.subAction, .none)
        XCTAssertEqual(filter.useRegex, false)

        filter = filters[4]
        print(filter)
        XCTAssertEqual(filter.phrase, "your code")
        XCTAssertEqual(filter.action, .transaction)
        XCTAssertEqual(filter.subAction, .transactionOther)
        XCTAssertEqual(filter.useRegex, false)


    }

    func test_PreviousVersionRulesKeepSubActionsOnUpgrade() throws {
        let id = UUID()
        let previousVersion = """
        [{"id":"\(id.uuidString)","type":"sender","phrase":"discount",\
        "action":"promotion","subAction":"promotionCoupons","useRegex":false}]
        """
        let url = rulesURL
        try Data(previousVersion.utf8).write(to: url)

        let rules = fetchFilters()
        XCTAssertEqual(rules.count, 1)
        XCTAssertEqual(rules.first?.id, id)
        XCTAssertEqual(rules.first?.subAction, .promotionCoupons)
        XCTAssertEqual(rules.first?.caseSensitive, false)
        XCTAssertEqual(try Data(contentsOf: url), Data(previousVersion.utf8))
    }
    
    /// Importing a rule you already have adds a copy under a new id; the copy
    /// must keep every setting, or it matches differently from the original.
    func test16_ACopyOfAnExistingRuleKeepsItsSettings() {
        let original = Filter(id: UUID(), phrase: "Bank", type: .sender, action: .allow, subAction: .allow,
                              useRegex: false, caseSensitive: true,
                              createdAt: Date(timeIntervalSince1970: 1_800_000_000))
        let added = expectation(description: "original saved")
        _ = filterStore.addMany(filters: [original]).sink(receiveCompletion: { _ in }, receiveValue: { added.fulfill() })
        wait(for: [added], timeout: 1)

        let again = expectation(description: "copy saved")
        _ = filterStore.addMany(filters: [original]).sink(receiveCompletion: { _ in }, receiveValue: { again.fulfill() })
        wait(for: [again], timeout: 1)

        let copy = fetchFilters().first { $0.phrase == "Bank" && $0.id != original.id }
        XCTAssertEqual(copy?.caseSensitive, true)
        XCTAssertEqual(copy?.createdAt, original.createdAt)
        XCTAssertEqual(copy?.subAction, .allow)
    }

    /// Importing gives rules a date; a rule already in the list under the same
    /// id must still come back as a separate copy, or deleting one deletes both.
    func test17_ReimportingARuleNeverDuplicatesItsID() {
        let existing = Filter(id: UUID(), phrase: "Casino", action: .junk)
        let added = expectation(description: "original saved")
        _ = filterStore.addMany(filters: [existing]).sink(receiveCompletion: { _ in }, receiveValue: { added.fulfill() })
        wait(for: [added], timeout: 1)

        var reimported = existing
        reimported.createdAt = Date(timeIntervalSince1970: 1_800_000_000)
        let again = expectation(description: "re-import saved")
        _ = filterStore.addMany(filters: [reimported]).sink(receiveCompletion: { _ in }, receiveValue: { again.fulfill() })
        wait(for: [again], timeout: 1)

        let ids = fetchFilters().map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count, "two rules share an id")
    }

    /// A file can repeat an id. Each rule must still get its own, or a group
    /// of rules would count as one against the plan and be deleted together.
    func test18_RulesSharingAnIDInOneImportEachGetTheirOwn() {
        let shared = UUID()
        let batch = (1...3).map { Filter(id: shared, phrase: "dupe \($0)", action: .junk) }
        let added = expectation(description: "batch saved")
        _ = filterStore.addMany(filters: batch).sink(receiveCompletion: { _ in }, receiveValue: { added.fulfill() })
        wait(for: [added], timeout: 1)

        let ids = fetchFilters().filter { $0.phrase.hasPrefix("dupe") }.map(\.id)
        XCTAssertEqual(ids.count, 3)
        XCTAssertEqual(Set(ids).count, 3)
    }

    private func fetchFilters() -> [Filter] {
        let expectation = self.expectation(description: "Fetch Filters")
        var filters: [Filter] = []
        _ = filterStore.fetch()
            .sink(receiveCompletion: {_ in }, receiveValue: { value in
                filters = value
                expectation.fulfill()
            })
        waitForExpectations(timeout: 1, handler: nil)
        return filters
    }
}
