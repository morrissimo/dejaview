// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import Foundation

/// Reads the current live display configuration. Implemented by a Quartz adapter
/// in production and by a fake in tests.
public protocol DisplayReading: Sendable {
    func currentState() throws -> CurrentState
}

/// Applies a plan to the real displays.
public protocol DisplayApplying: Sendable {
    func apply(_ plan: Plan) throws
}

/// Observes OS display-reconfiguration events (connect/disconnect/rearrange).
public protocol ReconfigurationObserving: AnyObject {
    func start(onChange: @escaping @Sendable () -> Void)
    func stop()
}

/// Monotonic time + scheduling, injected so the daemon's timing is testable.
public protocol DisplayClock: Sendable {
    func now() -> TimeInterval
    func scheduleAfter(_ seconds: TimeInterval, _ action: @escaping @Sendable () -> Void)
}
