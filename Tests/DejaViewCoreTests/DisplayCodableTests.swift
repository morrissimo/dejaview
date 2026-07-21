// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import Testing
import Foundation
@testable import DejaViewCore

@Test func displayUUIDIsValueEquatable() {
    #expect(DisplayUUID("ABC") == DisplayUUID("ABC"))
    #expect(DisplayUUID("ABC") != DisplayUUID("XYZ"))
}

@Test func displayCodableRoundTrips() throws {
    let d = Display(
        uuid: DisplayUUID("UUID-1"),
        isBuiltin: true,
        mode: DisplayMode(width: 1920, height: 1080, refreshHz: 60, scale: 2),
        origin: Point(x: 0, y: 0),
        mirrorOf: nil,
        isMain: true
    )
    let data = try JSONEncoder().encode(d)
    let decoded = try JSONDecoder().decode(Display.self, from: data)
    #expect(decoded == d)
}

@Test func displayModeCodableRoundTrips() throws {
    let m = DisplayMode(width: 2560, height: 1440, refreshHz: 59.95, scale: 1)
    let data = try JSONEncoder().encode(m)
    let decoded = try JSONDecoder().decode(DisplayMode.self, from: data)
    #expect(decoded == m)
}
