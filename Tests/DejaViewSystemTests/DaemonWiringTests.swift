// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import Testing
import Foundation
import DejaViewCore
import DejaViewTestSupport
@testable import DejaViewSystem

/// Fake watcher we can trigger manually.
final class FakeWatcher: ReconfigurationObserving, @unchecked Sendable {
    private var onChange: (@Sendable () -> Void)?
    func start(onChange: @escaping @Sendable () -> Void) { self.onChange = onChange }
    func stop() { onChange = nil }
    func fire() { onChange?() }
}

/// Fake clock that runs scheduled actions immediately and lets us control `now()`.
final class FakeClock: DisplayClock, @unchecked Sendable {
    var current: TimeInterval = 0
    private(set) var pending: [(TimeInterval, @Sendable () -> Void)] = []
    func now() -> TimeInterval { current }
    func scheduleAfter(_ seconds: TimeInterval, _ action: @escaping @Sendable () -> Void) {
        pending.append((current + seconds, action))
    }
    /// Advance time and run any actions whose deadline has passed.
    func advance(to t: TimeInterval) {
        current = t
        let due = pending.filter { $0.0 <= t }
        pending.removeAll { $0.0 <= t }
        for (_, action) in due { action() }
    }
}

private func reader(_ displays: [Display]) -> FakeReader {
    FakeReader([CurrentState(displays: displays)])
}

private func display(_ id: String, x: Int) -> Display {
    Display(uuid: DisplayUUID(id), isBuiltin: false,
            mode: DisplayMode(width: 100, height: 100, refreshHz: 60, scale: 1),
            origin: Point(x: x, y: 0), mirrorOf: nil, isMain: false)
}

@Test func startupRestoresProfileWithoutWatcherEvent() {
    // Arrange: a stored profile whose fingerprint matches the current displays
    // but whose arrangement differs (B should be at x:500, is at x:0).
    let target = [display("A", x: 0), display("B", x: 500)]
    let profile = Profile(name: "desk", fingerprint: Fingerprint(displays: target),
                          arrangement: Arrangement(from: target))
    let applier = RecordingApplier()
    let daemon = Daemon(reader: reader([display("A", x: 0), display("B", x: 0)]),
                        applier: applier, store: FakeStore([profile]))
    let watcher = FakeWatcher()
    let clock = FakeClock()
    let runner = DaemonRunner(daemon: daemon, watcher: watcher, clock: clock, quietPeriod: 2.0)

    // Act: call run() only; no watcher.fire(). The startup scheduleAfter(0)
    // enqueues at deadline 0; advance(to: clock.current) makes it due.
    runner.run()
    clock.advance(to: clock.current)   // deadline 0 <= current(0) → fires

    // Assert: profile was applied without any watcher event.
    #expect(applier.applied.count == 1)
}

@Test func burstOfChangesAppliesExactlyOnceAfterQuietPeriod() {
    let target = [display("A", x: 0), display("B", x: 500)]
    let profile = Profile(name: "desk", fingerprint: Fingerprint(displays: target),
                          arrangement: Arrangement(from: target))
    let applier = RecordingApplier()
    // Start with an empty store so the startup evaluation (scheduleAfter(0))
    // produces no apply. The profile is injected before the burst begins.
    let store = FakeStore([])
    let daemon = Daemon(reader: reader([display("A", x: 0), display("B", x: 0)]),
                        applier: applier, store: store)
    let watcher = FakeWatcher()
    let clock = FakeClock()
    let runner = DaemonRunner(daemon: daemon, watcher: watcher, clock: clock, quietPeriod: 2.0)
    runner.run()
    // Flush the startup scheduleAfter(0) action (no-op: store is empty).
    clock.advance(to: clock.current)
    store.profiles = [profile]

    // Burst of three changes within the quiet window.
    clock.current = 10.0; watcher.fire()
    clock.current = 10.5; watcher.fire()
    clock.current = 11.0; watcher.fire()

    // Not yet settled.
    clock.advance(to: 12.0)
    #expect(applier.applied.isEmpty)

    // Quiet achieved after the last poke (11.0 + 2.0 = 13.0).
    clock.advance(to: 13.0)
    #expect(applier.applied.count == 1)
}
