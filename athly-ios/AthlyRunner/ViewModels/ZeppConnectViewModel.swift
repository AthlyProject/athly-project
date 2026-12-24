import Foundation

struct ZeppStatus: Decodable, Sendable {
    let enabled: Bool
    let connected: Bool
    let lastSyncAt: String?
    let error: String?
    let workoutsEnabled: Bool?
    let historyImportAvailable: Bool?
    let backfillRequestId: String?
    let backfillError: String?
}
struct ZeppBackfillResponse: Decodable, Sendable {
    let requestId: String
    let status: String
}
struct ZeppWorkoutSyncResponse: Decodable, Sendable {
    let status: String
    let workoutCount: Int
    let startDate: String
    let endDate: String
}
struct ZeppAuthorization: Decodable { let url: URL }
struct ZeppActivity: Decodable, Identifiable, Sendable { let id: String }

struct ZeppCandidatePage: Decodable { let items: [ZeppActivity]; let nextCursor: String? }

@MainActor
final class ZeppConnectViewModel: ObservableObject {
    struct API: Sendable {
        var status: @Sendable () async throws -> ZeppStatus
        var authorize: @Sendable () async throws -> URL
        var sync: @Sendable () async throws -> ZeppWorkoutSyncResponse
        var disconnect: @Sendable () async throws -> Void

        static let live = Self(
            status: { try await APIClient.shared.zeppStatus() },
            authorize: { try await APIClient.shared.authorizeZepp().url },
            sync: { try await APIClient.shared.syncZepp() },
            disconnect: { try await APIClient.shared.disconnectZepp() }
        )
    }

    enum Action { case authorize, sync, disconnect }
    @Published private(set) var status: ZeppStatus?
    @Published private(set) var action: Action?
    @Published private(set) var refreshing = false
    @Published private(set) var error: String?
    @Published private(set) var sentCount: Int?

    private let api: API
    init(api: API = .live) { self.api = api }

    var busy: Bool { refreshing || action != nil }
    var canSend: Bool { status?.enabled == true && status?.connected == true && status?.workoutsEnabled == true }

    var connection: ConnectionStatus {
        if let status { return .amazfit(status) }
        return error == nil ? .loading : .failed
    }

    func refresh() async {
        guard !busy else { return }
        refreshing = true
        defer { refreshing = false }
        do {
            status = try await api.status()
            if !canSend { sentCount = nil }
            error = nil
        } catch {
            if !Task.isCancelled { self.error = error.localizedDescription }
        }
    }

    func authorize() async -> URL? {
        guard !busy, connection == .disconnected else { return nil }
        action = .authorize
        defer { action = nil }
        error = nil
        do { return try await api.authorize() }
        catch { self.error = error.localizedDescription; return nil }
    }

    func authorizationFailed() {
        error = String(localized: "Não foi possível abrir o Zepp.")
    }

    func send() async {
        guard !busy, canSend else { return }
        action = .sync
        sentCount = nil
        error = nil
        do {
            sentCount = try await api.sync().workoutCount
            action = nil
            await refresh()
        } catch {
            action = nil
            self.error = error.localizedDescription
        }
    }

    func disconnect() async {
        guard !busy, connection == .connected else { return }
        action = .disconnect
        error = nil
        do {
            try await api.disconnect()
            status = nil
            sentCount = nil
            action = nil
            await refresh()
        } catch {
            action = nil
            self.error = error.localizedDescription
        }
    }
}
