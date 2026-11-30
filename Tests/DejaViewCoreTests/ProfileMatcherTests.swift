// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import Testing
@testable import DejaViewCore

private let twinModel = DisplayModelID(vendor: 23139, product: 15914)
private let mode = DisplayMode(width: 1920, height: 1080, refreshHz: 60, scale: 1)

private func d(uuid: String, serial: String?, x: Int, main: Bool = false,
               model: DisplayModelID? = twinModel) -> Display {
    Display(uuid: DisplayUUID(uuid), isBuiltin: false, mode: mode,
            origin: Point(x: x, y: 0), mirrorOf: nil, isMain: main,
            model: model, serial: serial)
}

private func panel(_ serial: String) -> PanelID {
    PanelID(vendor: twinModel.vendor, product: twinModel.product, serial: serial)
}

private func state(_ uuid: String, serial: String?, x: Int, main: Bool = false,
                   mirrorOf: String? = nil) -> DisplayState {
    DisplayState(uuid: DisplayUUID(uuid), mode: mode, origin: Point(x: x, y: 0),
                 mirrorOf: mirrorOf.map(DisplayUUID.init), isMain: main,
                 panel: serial.map(panel))
}

private func profile(_ name: String, _ states: [DisplayState]) -> Profile {
    let arrangement = Arrangement(displays: states)
    return Profile(name: name, fingerprint: Fingerprint(Set(arrangement.displays.map(\.uuid))),
                   arrangement: arrangement)
}

@Test func mirrorOfIsTranslatedToLiveUUID() throws {
    let saved = Arrangement(displays: [
        state("U1", serial: "158", x: 0, main: true),
        state("U2", serial: "165", x: 0, mirrorOf: "U1"),
    ])
    let current = CurrentState(displays: [
        d(uuid: "U1", serial: "165", x: 0, main: true),
        d(uuid: "U2", serial: "158", x: 1920),
    ])
    let bound = try #require(ProfileMatcher.bind(saved, to: current))
    let mirrored = try #require(bound.displays.first { $0.panel == panel("165") })
    #expect(mirrored.uuid == DisplayUUID("U1"))
    #expect(mirrored.mirrorOf == DisplayUUID("U2"))
    let master = try #require(bound.displays.first { $0.panel == panel("158") })
    #expect(master.uuid == DisplayUUID("U2"))
    #expect(master.isMain)
}

@Test func mirrorOfUnknownEntryFailsToBind() {
    let saved = Arrangement(displays: [
        state("U1", serial: "158", x: 0, main: true),
        state("U2", serial: "165", x: 0, mirrorOf: "U9"),
    ])
    let current = CurrentState(displays: [
        d(uuid: "U1", serial: "158", x: 0, main: true),
        d(uuid: "U2", serial: "165", x: 1920),
    ])
    #expect(ProfileMatcher.bind(saved, to: current) == nil)
}

@Test func bindAllowsSupersetButMatchesDoesNot() {
    let p = profile("home-desk", [
        state("U1", serial: "158", x: 0, main: true),
        state("U2", serial: "165", x: 1920),
    ])
    let current = CurrentState(displays: [
        d(uuid: "U1", serial: "158", x: 0, main: true),
        d(uuid: "U2", serial: "165", x: 1920),
        d(uuid: "U3", serial: "999", x: 3840),
    ])
    #expect(ProfileMatcher.bind(p.arrangement, to: current) != nil)
    #expect(!ProfileMatcher.matches(p, current))
}

@Test func unboundProfileHasZeroCounts() {
    let p = profile("legacy", [state("U1", serial: nil, x: 0, main: true)])
    let current = CurrentState(displays: [d(uuid: "X1", serial: "158", x: 0, main: true)])
    #expect(!ProfileMatcher.matches(p, current))
    #expect(ProfileMatcher.uuidBoundCount(p, current) == 0)
    #expect(ProfileMatcher.ambiguousCount(p, current) == 0)
}

@Test func unreadablePanelProfileFindsPanelProfileWithSameUUIDs() {
    let p = profile("home-desk", [
        state("U1", serial: "158", x: 0, main: true),
        state("U2", serial: "165", x: 1920),
    ])
    let current = CurrentState(displays: [
        d(uuid: "U1", serial: nil, x: 0, main: true),
        d(uuid: "U2", serial: nil, x: 1920),
    ])
    #expect(ProfileMatcher.unreadablePanelProfile(in: [p], current)?.name == "home-desk")
}

@Test func unreadablePanelProfileIgnoresLegacyAndDifferentUUIDs() {
    let legacy = profile("legacy", [
        state("U1", serial: nil, x: 0, main: true),
        state("U2", serial: nil, x: 1920),
    ])
    let elsewhere = profile("elsewhere", [
        state("A1", serial: "158", x: 0, main: true),
        state("A2", serial: "165", x: 1920),
    ])
    let current = CurrentState(displays: [
        d(uuid: "U1", serial: nil, x: 0, main: true),
        d(uuid: "U2", serial: nil, x: 1920),
    ])
    #expect(ProfileMatcher.unreadablePanelProfile(in: [legacy, elsewhere], current) == nil)
}
