// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Robert Morris

import Testing
@testable import DejaViewCore

private func display(_ id: String) -> Display {
    Display(uuid: DisplayUUID(id),
            isBuiltin: false,
            mode: DisplayMode(width: 1920, height: 1080, refreshHz: 60, scale: 1),
            origin: Point(x: 0, y: 0),
            mirrorOf: nil,
            isMain: false)
}

@Test func noDuplicatesWhenAllUUIDsDistinct() {
    let state = CurrentState(displays: [display("A"), display("B"), display("C")])
    #expect(state.duplicateUUIDs.isEmpty)
}

@Test func reportsUUIDSharedByMultipleDisplays() {
    // The degenerate case: two panels with byte-identical EDIDs resolve to one UUID.
    let state = CurrentState(displays: [display("A"), display("DUP"), display("DUP")])
    #expect(state.duplicateUUIDs == [DisplayUUID("DUP")])
}

@Test func reportsEachDuplicatedUUIDOnceSorted() {
    let state = CurrentState(displays: [
        display("Z"), display("Z"), display("A"), display("A"), display("B"),
    ])
    #expect(state.duplicateUUIDs == [DisplayUUID("A"), DisplayUUID("Z")])
}
