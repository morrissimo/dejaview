// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import Testing
@testable import DejaViewCore

@Test func pointStoresCoordinates() {
    let p = Point(x: 3, y: 4)
    #expect(p.x == 3)
    #expect(p.y == 4)
}
