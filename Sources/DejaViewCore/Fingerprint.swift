// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import Foundation

/// The identity of a display *set* — exactly which monitors are connected,
/// independent of their arrangement. Two setups match iff their fingerprints are equal.
public struct Fingerprint: Hashable, Codable, Sendable {
    public let uuids: Set<DisplayUUID>

    public init(_ uuids: Set<DisplayUUID>) {
        self.uuids = uuids
    }

    public init(displays: [Display]) {
        self.uuids = Set(displays.map(\.uuid))
    }
}
