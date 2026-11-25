import Foundation
import Observation

@MainActor
@Observable
final class Store {
    private(set) var snapshot: Snapshot?
    private(set) var isLoading = false
    private(set) var lastRefreshFailed = false

    func refresh() async {
        guard !isLoading else { return }
        isLoading = true
        let fresh = await SWPC.fetch(previous: snapshot)
        if fresh.isEmpty {
            lastRefreshFailed = true
        } else {
            snapshot = fresh
            lastRefreshFailed = false
        }
        isLoading = false
    }

    func refreshIfStale() async {
        if let snapshot, Date().timeIntervalSince(snapshot.fetched) < 300 { return }
        await refresh()
    }
}
