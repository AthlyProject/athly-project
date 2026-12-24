import XCTest
import UIKit
@testable import AthlyRunner

@MainActor
final class IntegrationTests: XCTestCase {
    func testLogosAreBundled() {
        for brand in WatchBrand.allCases {
            XCTAssertNotNil(UIImage(named: brand.rawValue + "Logo"))
        }
    }

    func testGarminSummaryIncludesPendingAndMultipleDevices() {
        func device(_ state: String) -> ConnectIqDevice {
            ConnectIqDevice(id: state, kind: "watch_app", status: state, partNumber: nil,
                            appVersion: nil, pairedAt: "", lastSeenAt: nil, lastSyncAt: nil,
                            lastSync: nil, uploadsRuns: nil)
        }
        XCTAssertEqual(ConnectionStatus.garmin([]), .disconnected)
        XCTAssertEqual(ConnectionStatus.garmin([device("pending")]), .pending)
        XCTAssertEqual(ConnectionStatus.garmin([device("pending"), device("active")]), .connected)
    }

    func testZeppUnavailableOrWorkoutsDisabled() async {
        for enabled in [false, true] {
            let model = ZeppConnectViewModel(api: .stub(status: { zepp(enabled: enabled, workouts: false) }))
            XCTAssertEqual(model.connection, .loading)
            await model.refresh()
            XCTAssertEqual(model.connection, enabled ? .connected : .unavailable)
            XCTAssertFalse(model.canSend)
            await model.send()
            XCTAssertNil(model.sentCount)
            XCTAssertNil(model.error)
        }
    }

    func testZeppReturnFromAuthorizationAndDisconnect() async {
        let session = ZeppSession()
        let model = ZeppConnectViewModel(api: .stub(
            status: { await session.status() },
            disconnect: { await session.setConnected(false) }
        ))
        await model.refresh()
        XCTAssertEqual(model.connection, .disconnected)
        let url = await model.authorize()
        XCTAssertEqual(url?.host, "example.com")
        await session.setConnected(true)
        await model.refresh()
        XCTAssertEqual(model.connection, .connected)
        await model.send()
        XCTAssertEqual(model.sentCount, 3)
        await model.disconnect()
        XCTAssertEqual(model.connection, .disconnected)
        XCTAssertNil(model.sentCount)
        XCTAssertFalse(model.busy)
    }

    func testZeppEmptyWeekIsConfirmedAndDistinctFromFailure() async {
        let empty = ZeppConnectViewModel(api: .stub(numberOfWorkouts: 0))
        await empty.refresh()
        await empty.send()
        XCTAssertEqual(empty.sentCount, 0)
        XCTAssertNil(empty.error)

        var failing = ZeppConnectViewModel.API.stub()
        failing.sync = { throw URLError(.timedOut) }
        let model = ZeppConnectViewModel(api: failing)
        await model.refresh()
        await model.send()
        XCTAssertNil(model.sentCount)
        XCTAssertNotNil(model.error)
        XCTAssertFalse(model.busy)
    }

    func testFailedLookupIsNotDisconnected() async {
        let model = ZeppConnectViewModel(api: .stub(status: { throw URLError(.notConnectedToInternet) }))
        await model.refresh()
        XCTAssertEqual(model.connection, .failed)
        XCTAssertNotNil(model.error)
        XCTAssertFalse(model.busy)
    }
}

private func zepp(enabled: Bool = true, connected: Bool = true, workouts: Bool = true) -> ZeppStatus {
    ZeppStatus(enabled: enabled, connected: connected, lastSyncAt: nil, error: nil,
               workoutsEnabled: workouts, historyImportAvailable: nil, backfillRequestId: nil, backfillError: nil)
}

private actor ZeppSession {
    private var connected = false
    func setConnected(_ value: Bool) { connected = value }
    func status() -> ZeppStatus { zepp(connected: connected) }
}

private extension ZeppConnectViewModel.API {
    static func stub(status: @escaping @Sendable () async throws -> ZeppStatus = { zepp() },
                     numberOfWorkouts: Int = 3,
                     disconnect: @escaping @Sendable () async throws -> Void = {}) -> Self {
        Self(status: status, authorize: { URL(string: "https://example.com")! },
             sync: { ZeppWorkoutSyncResponse(status: "ACCEPTED", workoutCount: numberOfWorkouts,
                                             startDate: "", endDate: "") },
             disconnect: disconnect)
    }
}
