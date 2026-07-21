// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import Foundation
import DejaViewCore

/// Returns a scripted sequence of states; each call advances to the next.
public final class FakeReader: DisplayReading, @unchecked Sendable {
    private var states: [CurrentState]
    public private(set) var callCount = 0
    public init(_ states: [CurrentState]) { self.states = states }
    public func currentState() throws -> CurrentState {
        defer { callCount += 1 }
        return states[min(callCount, states.count - 1)]
    }
}

/// Records every plan it is asked to apply.
public final class RecordingApplier: DisplayApplying, @unchecked Sendable {
    public private(set) var applied: [Plan] = []
    public var onApply: (() -> Void)?
    public init() {}
    public func apply(_ plan: Plan) throws {
        applied.append(plan)
        onApply?()
    }
}

/// In-memory profile store for tests.
public final class FakeStore: ProfileStoring, @unchecked Sendable {
    public var profiles: [Profile]
    public init(_ profiles: [Profile] = []) { self.profiles = profiles }
    public func load() throws -> [Profile] { profiles }
    public func save(_ profiles: [Profile]) throws { self.profiles = profiles }
}
