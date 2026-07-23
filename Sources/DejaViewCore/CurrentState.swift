// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import Foundation

/// A live read of all connected displays, plus the values derived from it.
public struct CurrentState: Sendable, Equatable {
    public let displays: [Display]

    public init(displays: [Display]) {
        self.displays = displays
    }

    public var fingerprint: Fingerprint { Fingerprint(displays: displays) }
    public var arrangement: Arrangement { Arrangement(from: displays) }

    /// UUIDs that resolved to more than one connected display, sorted. Non-empty only
    /// in the degenerate case where two panels are indistinguishable by identity (e.g.
    /// byte-identical EDIDs) — which DéjàView cannot handle reliably. See
    /// docs/display-identity.md.
    public var duplicateUUIDs: [DisplayUUID] {
        var counts: [DisplayUUID: Int] = [:]
        for d in displays { counts[d.uuid, default: 0] += 1 }
        return counts.filter { $0.value > 1 }.keys.sorted { $0.rawValue < $1.rawValue }
    }
}
