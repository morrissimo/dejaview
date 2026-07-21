// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import Testing
@testable import DejaViewCore

@Test func singlePokeArmsTimerAtPokePlusQuiet() {
    var d = Debouncer(quietPeriod: 2.0)
    #expect(d.poke(at: 10.0) == .arm(at: 12.0))
}

@Test func fireAfterQuietPeriodSettles() {
    var d = Debouncer(quietPeriod: 2.0)
    _ = d.poke(at: 10.0)
    #expect(d.fire(at: 12.0) == .settled)
}

@Test func fireBeforeQuietPeriodWaits() {
    var d = Debouncer(quietPeriod: 2.0)
    _ = d.poke(at: 10.0)
    #expect(d.fire(at: 11.0) == .waiting)
}

@Test func burstOfPokesOnlySettlesAfterLastPokeQuiets() {
    var d = Debouncer(quietPeriod: 2.0)
    _ = d.poke(at: 10.0)   // arms 12.0
    _ = d.poke(at: 10.5)   // re-arms 12.5
    _ = d.poke(at: 11.0)   // re-arms 13.0
    // A timer scheduled from the first poke fires at 12.0 — too early now.
    #expect(d.fire(at: 12.0) == .waiting)
    // The timer from the last poke fires at 13.0 — quiet achieved.
    #expect(d.fire(at: 13.0) == .settled)
}

@Test func settlingClearsStateSoNextFireWaits() {
    var d = Debouncer(quietPeriod: 2.0)
    _ = d.poke(at: 10.0)
    #expect(d.fire(at: 12.0) == .settled)
    #expect(d.fire(at: 14.0) == .waiting)  // no new poke → nothing to settle
}
