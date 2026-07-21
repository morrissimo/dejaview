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
}
