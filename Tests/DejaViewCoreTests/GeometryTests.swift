// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import Testing
import Foundation
@testable import DejaViewCore

@Test func pointCodableRoundTrips() throws {
    let p = Point(x: -10, y: 20)
    let data = try JSONEncoder().encode(p)
    let decoded = try JSONDecoder().decode(Point.self, from: data)
    #expect(decoded == p)
}
