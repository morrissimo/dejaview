// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import Foundation

/// A named, saved display arrangement, keyed by the set of displays it applies to.
public struct Profile: Hashable, Codable, Sendable {
    public let name: String
    public let fingerprint: Fingerprint
    public let arrangement: Arrangement

    public init(name: String, fingerprint: Fingerprint, arrangement: Arrangement) {
        self.name = name
        self.fingerprint = fingerprint
        self.arrangement = arrangement
    }
}
