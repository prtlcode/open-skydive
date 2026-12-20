import Foundation
import Testing
@testable import OpenSkydiveApp

/// The readiness view samples a once-a-second clock, so a frame can arrive
/// after that clock reading. Such a frame is recent, not missing: treating it
/// as missing made the Readiness rows flip between Ready and Needs attention.
@MainActor
@Test func frameNewerThanReadinessClockCountsAsRecent() {
    let suite = "ai.openskydive.app.readiness-frame-tests"
    guard let store = UserDefaults(suiteName: suite) else { return }
    store.removePersistentDomain(forName: suite)
    defer { store.removePersistentDomain(forName: suite) }
    let state = AppState(store: store)
    let clock = Date()
    state.lastScreenFrameAt = clock.addingTimeInterval(0.4)
    #expect(!state.hasRecentScreenFrame(at: clock.addingTimeInterval(-3)))
    #expect(state.hasRecentScreenFrame(at: clock))
    #expect(state.hasRecentScreenFrame(at: clock.addingTimeInterval(5)))
    #expect(!state.hasRecentScreenFrame(at: clock.addingTimeInterval(6)))
    state.lastScreenFrameAt = nil
    #expect(!state.hasRecentScreenFrame(at: clock))
}
