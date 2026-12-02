//
//  FilterStoreCorruptRecoveryTests.swift
//  BouncerTests
//
//  An unreadable rules file must be reported without destroying its bytes.
//

import XCTest
import Combine
@testable import Bouncer

final class FilterStoreCorruptRecoveryTests: XCTestCase {

    /// Never the shared file: on a device that is the customer's real rules.
    let rulesURL = FileManager.default.temporaryDirectory
        .appendingPathComponent("BouncerTests-\(UUID().uuidString).json")
    lazy var filterStore = FilterStoreFile(fileURL: rulesURL)
    var cancellables = [AnyCancellable]()

    override func setUp() {
        super.setUp()
        let expectation = self.expectation(description: "Reset Filters")
        _ = filterStore.reset()
            .sink(receiveCompletion: { _ in }, receiveValue: { _ in
                expectation.fulfill()
            })
        waitForExpectations(timeout: 1, handler: nil)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: rulesURL)
        _ = filterStore.reset()
        cancellables.removeAll()
        super.tearDown()
    }

    private func awaitPublisher<T, E: Error>(
        _ publisher: AnyPublisher<T, E>,
        timeout: TimeInterval = 2
    ) -> Result<T, E>? {
        let expectation = self.expectation(description: "Await publisher")
        var captured: Result<T, E>?
        _ = publisher.sink(
            receiveCompletion: { completion in
                if case .failure(let error) = completion {
                    captured = .failure(error)
                    expectation.fulfill()
                }
            },
            receiveValue: { value in
                if captured == nil {
                    captured = .success(value)
                    expectation.fulfill()
                }
            }
        )
        waitForExpectations(timeout: timeout, handler: nil)
        return captured
    }

    /// The caller needs an error so the UI can report the unreadable file.
    func test_CorruptFileFirstLaunchStillReportsError() throws {
        try Data("garbage".utf8).write(to: rulesURL)

        let first = awaitPublisher(filterStore.fetch())
        if case .failure(let error)? = first {
            switch error {
            case .loadError:
                break
            default:
                XCTFail("First launch on corrupt file must surface .loadError so the UI can show the alert; got \(error)")
            }
        } else {
            XCTFail("First launch on a corrupt file returned success; the alert path is supposed to fire on launch #1")
        }
    }

    /// The original bytes may be recoverable, so a failed read cannot reset them.
    func test_UnreadableFileIsNotReplacedByEmptyRules() throws {
        let original = Data("garbage".utf8)
        let url = rulesURL
        try original.write(to: url)

        _ = awaitPublisher(filterStore.fetch())

        XCTAssertEqual(try Data(contentsOf: url), original)
        let second = awaitPublisher(FilterStoreFile(fileURL: rulesURL).fetch())
        if case .failure(.loadError)? = second {
            // Keep reporting the problem until the original data is recovered.
        } else {
            XCTFail("An unreadable store must not be silently replaced")
        }
    }
}
