// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import Foundation

public enum DebounceCommand: Equatable, Sendable {
    /// Schedule (or reschedule) a timer to call `fire` at this absolute time.
    case arm(at: TimeInterval)
}

public enum DebounceOutcome: Equatable, Sendable {
    /// The quiet period elapsed with no newer poke — the burst has settled.
    case settled
    /// A newer poke arrived after the timer was scheduled — keep waiting.
    case waiting
}

/// Collapses a burst of rapid events into a single "settled" signal once a
/// quiet period passes with no new events. Pure and synchronous: the caller
/// supplies the current time and owns the actual timer.
public struct Debouncer {
    public let quietPeriod: TimeInterval
    private var lastPokeAt: TimeInterval?

    public init(quietPeriod: TimeInterval) {
        self.quietPeriod = quietPeriod
    }

    public mutating func poke(at time: TimeInterval) -> DebounceCommand {
        lastPokeAt = time
        return .arm(at: time + quietPeriod)
    }

    public mutating func fire(at time: TimeInterval) -> DebounceOutcome {
        guard let last = lastPokeAt else { return .waiting }
        if time + 1e-9 >= last + quietPeriod {
            lastPokeAt = nil
            return .settled
        }
        return .waiting
    }
}
