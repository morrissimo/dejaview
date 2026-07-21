// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import Foundation
import DejaViewCore

/// Monotonic clock + serial scheduling via a dedicated dispatch queue.
public final class RealClock: DisplayClock, @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.emthree.dejaview.clock")
    public init() {}

    public func now() -> TimeInterval {
        // Monotonic: unaffected by wall-clock changes.
        ProcessInfo.processInfo.systemUptime
    }

    public func scheduleAfter(_ seconds: TimeInterval, _ action: @escaping @Sendable () -> Void) {
        queue.asyncAfter(deadline: .now() + seconds, execute: action)
    }
}
