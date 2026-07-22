// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import Testing
import Foundation
@testable import DejaViewCore

private func mode(_ w: Int, _ h: Int, _ hz: Double, _ scale: Double) -> DisplayMode {
    DisplayMode(width: w, height: h, refreshHz: hz, scale: scale)
}

@Test func picksHiDPIModeOverNonHiDPIAtSamePointSize() {
    // Two candidates share point size and refresh, differ only in backing scale.
    let candidates = [mode(1920, 1080, 60, 1.0), mode(1920, 1080, 60, 2.0)]
    let target = mode(1920, 1080, 60, 2.0)
    #expect(ModeMatcher.bestMatch(for: target, in: candidates) == 1)
}

@Test func picksNonHiDPIWhenThatIsWhatWasSaved() {
    let candidates = [mode(1920, 1080, 60, 1.0), mode(1920, 1080, 60, 2.0)]
    let target = mode(1920, 1080, 60, 1.0)
    #expect(ModeMatcher.bestMatch(for: target, in: candidates) == 0)
}

@Test func noMatchWhenScaleUnavailable() {
    let candidates = [mode(1920, 1080, 60, 1.0)]
    let target = mode(1920, 1080, 60, 2.0)
    #expect(ModeMatcher.bestMatch(for: target, in: candidates) == nil)
}

@Test func exactMatchReturnsItsIndex() {
    let candidates = [mode(2560, 1440, 60, 2.0), mode(1920, 1080, 60, 2.0)]
    let target = mode(1920, 1080, 60, 2.0)
    #expect(ModeMatcher.bestMatch(for: target, in: candidates) == 1)
}

@Test func refreshMismatchBeyondToleranceIsNoMatch() {
    let candidates = [mode(1920, 1080, 30, 2.0)]
    let target = mode(1920, 1080, 60, 2.0)
    #expect(ModeMatcher.bestMatch(for: target, in: candidates) == nil)
}

@Test func zeroRefreshOnCandidateMatchesAsWildcard() {
    // Some panels report refreshRate == 0; a saved 59.97 should still match.
    let candidates = [mode(1920, 1080, 0, 2.0)]
    let target = mode(1920, 1080, 59.97, 2.0)
    #expect(ModeMatcher.bestMatch(for: target, in: candidates) == 0)
}

@Test func zeroRefreshOnTargetMatchesAsWildcard() {
    let candidates = [mode(1920, 1080, 59.97, 2.0)]
    let target = mode(1920, 1080, 0, 2.0)
    #expect(ModeMatcher.bestMatch(for: target, in: candidates) == 0)
}

@Test func prefersExactRefreshOverZeroWildcard() {
    // Wildcard candidate first, exact-refresh candidate second: exact should win.
    let candidates = [mode(1920, 1080, 0, 2.0), mode(1920, 1080, 60, 2.0)]
    let target = mode(1920, 1080, 60, 2.0)
    #expect(ModeMatcher.bestMatch(for: target, in: candidates) == 1)
}
