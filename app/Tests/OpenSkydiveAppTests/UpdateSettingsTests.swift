import Foundation
import OpenSkydiveCore
import Testing
@testable import OpenSkydiveApp

/// A default install makes no update request: the daily check is off until
/// turned on, and with it off the daily tick never starts a check.
@MainActor
@Test func dailyUpdateCheckIsOffByDefaultAndTickDoesNothing() {
    let suite = "ai.openskydive.app.update-default-tests"
    guard let store = UserDefaults(suiteName: suite) else { return }
    store.removePersistentDomain(forName: suite)
    defer { store.removePersistentDomain(forName: suite) }
    let state = AppState(store: store)
    #expect(!state.updateDaily)
    let u = UpdateController(state: state, appURL: URL(fileURLWithPath: "/nonexistent/OpenSkydive.app"), current: "0.2.0")
    u.dailyTick()
    #expect(u.phase == .idle)
    #expect(store.object(forKey: "updateLastCheck") == nil)  // nothing was asked

    state.updateDaily = true
    #expect(store.bool(forKey: "updateDailyCheck"))
    #expect(AppState(store: store).updateDaily)
    // Checked within the last day: the tick still waits.
    store.set(Date(), forKey: "updateLastCheck")
    u.dailyTick()
    #expect(u.phase == .idle)
}

@MainActor
@Test func updateMenuFollowsThePhase() {
    let suite = "ai.openskydive.app.update-menu-tests"
    guard let store = UserDefaults(suiteName: suite) else { return }
    store.removePersistentDomain(forName: suite)
    defer { store.removePersistentDomain(forName: suite) }
    let u = UpdateController(state: AppState(store: store), appURL: URL(fileURLWithPath: "/nonexistent/OpenSkydive.app"),
                             current: "0.2.0")
    #expect(u.menuTitle == "Check for Updates…" && u.menuEnabled)
}

/// Ring Talk: off by default; start ignored when off; stop and toggle-off only end ring-started listening.
@MainActor
@Test func ringTalkIsOffByDefaultAndGuarded() {
    let suite = "ai.openskydive.app.ringtalk-tests"
    guard let store = UserDefaults(suiteName: suite) else { return }
    store.removePersistentDomain(forName: suite)
    defer { store.removePersistentDomain(forName: suite) }
    let state = AppState(store: store)
    #expect(!state.allowRingTalk)
    state.ringTalk(start: true)  // disabled: ignored
    #expect(!state.listening && !state.ringStarted)
    state.allowRingTalk = true
    #expect(AppState(store: store).allowRingTalk)
    state.ringTalk(start: false)  // idle stop: no-op
    #expect(!state.listening)

    // Hotkey-started listening: a ring stop must not end it.
    state.listening = true
    state.ringTalk(start: false)
    #expect(state.listening)
    state.ringTalk(start: true)  // already listening: no-op, not claimed by the ring
    #expect(state.listening && !state.ringStarted)
    state.listening = false

    // Ring-started listening: stop ends it, even with the setting off.
    state.listening = true
    state.ringStarted = true
    state.overlay.model.set(state: .listening)
    state.mic.onChunk = { _ in }
    state.allowRingTalk = false  // toggled off mid-ring: mic closes, audio dropped
    #expect(!state.listening && !state.ringStarted)
    #expect(state.mic.onChunk != nil)  // handler untouched (no cross-thread write); the tail is dropped by stop(flushTail: false)
    #expect(state.overlay.model.state == .idle)  // stopListening would leave .thinking (endAudio sent)
    state.allowRingTalk = true
    state.listening = true
    state.ringStarted = true
    state.stop()  // popover Stop / stop hotkey
    #expect(!state.listening && !state.ringStarted)
    #expect(state.mic.onChunk != nil)
    #expect(state.overlay.model.state == .idle)
}

/// A lost ring stop: the 60 s cap drops the audio (no endAudio), it never runs it as a command.
@MainActor
@Test func ringMaxHoldAbortsWithoutSendingAudio() async {
    let suite = "ai.openskydive.app.ringtalk-cap-tests"
    guard let store = UserDefaults(suiteName: suite) else { return }
    store.removePersistentDomain(forName: suite)
    defer { store.removePersistentDomain(forName: suite) }
    let saved = AppState.ringMaxHold
    AppState.ringMaxHold = 0.05
    defer { AppState.ringMaxHold = saved }
    let state = AppState(store: store)
    state.allowRingTalk = true
    state.listening = true
    state.ringStarted = true
    state.overlay.model.set(state: .listening)
    state.mic.onChunk = { _ in }
    state.armRingTimer()
    try? await Task.sleep(nanoseconds: 300_000_000)
    #expect(!state.listening && !state.ringStarted)
    #expect(state.mic.onChunk != nil)
    #expect(state.overlay.model.state == .idle)
}

/// Ring abort: drops a ring-started take (no endAudio), leaves hotkey dictation and idle alone.
@MainActor
@Test func ringAbortDropsOnlyRingStartedListening() {
    let suite = "ai.openskydive.app.ringtalk-abort-tests"
    guard let store = UserDefaults(suiteName: suite) else { return }
    store.removePersistentDomain(forName: suite)
    defer { store.removePersistentDomain(forName: suite) }
    let state = AppState(store: store)
    state.ringAbort()  // idle: no-op
    #expect(!state.listening && !state.ringStarted)

    state.listening = true  // hotkey dictation: untouched
    state.ringAbort()
    #expect(state.listening)
    state.listening = false

    // Ring-started, setting off: still aborts; overlay .idle means endAudio (.thinking) never ran.
    state.listening = true
    state.ringStarted = true
    state.overlay.model.set(state: .listening)
    state.ringAbort()
    #expect(!state.listening && !state.ringStarted)
    #expect(state.overlay.model.state == .idle)
}
